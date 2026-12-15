package com.example.lumina

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import org.vosk.LibVosk
import org.vosk.LogLevel
import org.vosk.Model
import org.vosk.Recognizer
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

/**
 * Escucha "Lumina" o "Lumi" con Vosk, un reconocedor que funciona DENTRO del
 * teléfono: el audio no se guarda ni sale a internet.
 *
 * Al oír el nombre suelta el micrófono (lo necesita el reconocedor de Google) y
 * avisa a Dart con "oida", junto con lo que se dijo después del nombre en la
 * misma frase ("Lumina, ¿qué hora es?" -> "qué hora es"). Para seguir
 * escuchando, Dart llama otra vez a "iniciar".
 *
 * Todo el trabajo va en un solo hilo. Ver lib/services/palabra_activacion_service.dart.
 */
class PalabraActivacion(private val contexto: Context, mensajero: BinaryMessenger) {
    private val canal = MethodChannel(mensajero, "lumina/activacion")
    private val hilo = Executors.newSingleThreadExecutor()
    private val principal = Handler(Looper.getMainLooper())
    private val candado = Any()

    private var modelo: Model? = null // solo se usa en [hilo]

    // Cambia con cada "iniciar" y "detener": una escucha vieja nota que ya no vale
    @Volatile private var turno = 0
    @Volatile private var microfonoAbierto = false

    init {
        canal.setMethodCallHandler { llamada, resultado ->
            when (llamada.method) {
                "iniciar" -> {
                    val mio = nuevoTurno()
                    hilo.execute { escuchar(mio) }
                    resultado.success(null)
                }
                // Responde cuando el micrófono ya está libre
                "detener" -> {
                    nuevoTurno()
                    if (microfonoAbierto) {
                        hilo.execute { principal.post { resultado.success(null) } }
                    } else {
                        resultado.success(null)
                    }
                }
                else -> resultado.notImplemented()
            }
        }
    }

    fun liberar() {
        nuevoTurno()
        canal.setMethodCallHandler(null)
        hilo.execute {
            modelo?.close()
            modelo = null
        }
        hilo.shutdown()
    }

    private fun nuevoTurno(): Int = synchronized(candado) { ++turno }

    private fun avisar(mio: Int, metodo: String, dato: String) {
        principal.post { if (mio == turno) canal.invokeMethod(metodo, dato) }
    }

    private fun escuchar(mio: Int) {
        if (mio != turno) return
        try {
            val m = modelo ?: cargarModelo().also { modelo = it }
            val despues = esperarNombre(m, mio) ?: return
            avisar(mio, "oida", transcribir(m, despues))
        } catch (e: Throwable) { // también errores de la librería nativa
            Log.w(TAG, "No se pudo escuchar el nombre", e)
            avisar(mio, "error", e.message ?: e.javaClass.simpleName)
        }
    }

    /**
     * Bloquea hasta oír el nombre. Devuelve el audio que vino después de él en
     * la misma frase, o null si la escucha se canceló.
     */
    @SuppressLint("MissingPermission") // Dart comprueba el permiso antes de "iniciar"
    private fun esperarNombre(m: Model, mio: Int): ShortArray? {
        val minimo = AudioRecord.getMinBufferSize(
            FRECUENCIA, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT,
        )
        val memoria = AudioReciente(FRECUENCIA * SEGUNDOS_MEMORIA)
        val trozo = ShortArray(FRECUENCIA / 10) // 0,1 segundos

        Recognizer(m, FRECUENCIA.toFloat(), GRAMATICA).use { reconocedor ->
            reconocedor.setWords(true)
            synchronized(candado) {
                if (mio != turno) return null
                microfonoAbierto = true
            }
            var grabador: AudioRecord? = null
            try {
                grabador = AudioRecord(
                    MediaRecorder.AudioSource.VOICE_RECOGNITION,
                    FRECUENCIA,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    maxOf(minimo, FRECUENCIA * 2), // 1 segundo: aguanta un tirón
                )
                check(grabador.state == AudioRecord.STATE_INITIALIZED) { "Micrófono ocupado" }
                grabador.startRecording()

                while (mio == turno) {
                    val n = grabador.read(trozo, 0, trozo.size)
                    check(n >= 0) { "Error del micrófono: $n" }
                    if (n == 0) continue
                    memoria.agregar(trozo, n)
                    // true = terminó una frase (hubo un silencio)
                    if (reconocedor.acceptWaveForm(trozo, n)) {
                        val fin = finDelNombre(reconocedor.result)
                        if (fin != null) return memoria.desde((fin * FRECUENCIA).toLong())
                    }
                }
                return null
            } finally {
                try {
                    grabador?.stop()
                } catch (e: IllegalStateException) {
                    // no alcanzó a empezar
                }
                grabador?.release()
                microfonoAbierto = false
            }
        }
    }

    /** Pasa a texto la orden dicha después del nombre, con el vocabulario completo. */
    private fun transcribir(m: Model, audio: ShortArray): String {
        if (audio.size < FRECUENCIA / 2) return ""
        Recognizer(m, FRECUENCIA.toFloat()).use { r ->
            val partes = mutableListOf<String>()
            for (i in audio.indices step FRECUENCIA / 5) {
                val trozo = audio.copyOfRange(i, minOf(i + FRECUENCIA / 5, audio.size))
                if (r.acceptWaveForm(trozo, trozo.size)) {
                    partes += JSONObject(r.result).optString("text")
                }
            }
            partes += JSONObject(r.finalResult).optString("text")
            return partes.joinToString(" ").trim()
        }
    }

    /** El modelo viene comprimido en la app; la primera vez se descomprime. */
    private fun cargarModelo(): Model {
        LibVosk.setLogLevel(LogLevel.WARNINGS)
        val carpeta = File(contexto.noBackupFilesDir, "vosk-es-0.42")
        if (!carpeta.exists()) {
            // En una carpeta temporal: si se corta a la mitad, no queda un modelo roto
            val temporal = File(contexto.noBackupFilesDir, "vosk-temporal")
            temporal.deleteRecursively()
            ZipInputStream(contexto.assets.open("vosk-es.zip")).use { zip ->
                generateSequence { zip.nextEntry }.forEach { entrada ->
                    val destino = File(temporal, entrada.name)
                    if (entrada.isDirectory) {
                        destino.mkdirs()
                    } else {
                        destino.parentFile?.mkdirs()
                        destino.outputStream().use { zip.copyTo(it) }
                    }
                }
            }
            check(temporal.renameTo(carpeta)) { "No se pudo guardar el modelo de voz" }
        }
        return Model(carpeta.path)
    }

    /** Los últimos segundos de audio, para recuperar lo dicho tras el nombre. */
    private class AudioReciente(private val capacidad: Int) {
        private val datos = ShortArray(capacidad)
        private var total = 0L // muestras recibidas desde que empezó la escucha

        fun agregar(trozo: ShortArray, n: Int) {
            for (i in 0 until n) datos[((total + i) % capacidad).toInt()] = trozo[i]
            total += n
        }

        fun desde(muestra: Long): ShortArray {
            val inicio = muestra.coerceIn(maxOf(0L, total - capacidad), total)
            return ShortArray((total - inicio).toInt()) {
                datos[((inicio + it) % capacidad).toInt()]
            }
        }
    }

    companion object {
        private const val TAG = "PalabraActivacion"
        private const val FRECUENCIA = 16000
        private const val SEGUNDOS_MEMORIA = 20
        private const val CONFIANZA_MINIMA = 0.4
        private const val PAUSA_ANTES = 0.35 // segundos

        private val SALUDOS = setOf("oye", "hola", "hey")

        /**
         * "Lumina" y "Lumi" no están en el vocabulario del modelo, así que se
         * buscan por cómo suenan: "lu mina" y "lu mi". Las demás palabras son
         * señuelos: sin ellas, "la lámpara ilumina" o "aluminio" activarían el
         * micrófono. Falta "luna" a propósito: se confundía con "Lumina".
         */
        private val GRAMATICA = (
            "agua ahora al aluminio alumno bien buena buenos calle camina casa columna " +
                "comida como con de del domina el elimina en este esto gracias hay hey " +
                "hola hora hoy humildes ilumina iluminar la las lo los luis lunes luz me " +
                "mi mina minas minuto mismo muy no oye para pero por que ruina se ser " +
                "son su termina tiene todo tu una uno vez vitamina volumen y ya"
            ).split(" ").plus(listOf("lu mina", "lu mi", "[unk]"))
            .joinToString(",", "[", "]") { "\"$it\"" }

        /**
         * En qué segundo termina el nombre, o null si no se dijo. Solo vale al
         * empezar a hablar (o tras "oye", "hola"): así "la luna ilumina" no cuenta.
         */
        private fun finDelNombre(json: String): Double? {
            val palabras = JSONObject(json).optJSONArray("result") ?: return null
            for (i in 0 until palabras.length()) {
                val p = palabras.getJSONObject(i)
                if (i > 0) {
                    val antes = palabras.getJSONObject(i - 1)
                    val pausa = p.getDouble("start") - antes.getDouble("end")
                    if (antes.getString("word") !in SALUDOS && pausa < PAUSA_ANTES) continue
                }
                if (p.getDouble("conf") < CONFIANZA_MINIMA) continue
                // Dicho solo, "Lumina" a veces se oye como "ilumina"
                if (p.getString("word") == "ilumina") return p.getDouble("end")

                if (p.getString("word") != "lu" || i + 1 >= palabras.length()) continue
                val sigue = palabras.getJSONObject(i + 1)
                if (sigue.getString("word") in setOf("mina", "mi") &&
                    sigue.getDouble("conf") >= CONFIANZA_MINIMA &&
                    sigue.getDouble("start") - p.getDouble("end") < 0.15
                ) {
                    return sigue.getDouble("end")
                }
            }
            return null
        }
    }
}
