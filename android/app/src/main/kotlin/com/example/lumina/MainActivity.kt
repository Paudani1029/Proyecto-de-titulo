package com.example.lumina

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Uri
import android.net.NetworkCapabilities
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.telephony.SmsManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var activacion: PalabraActivacion? = null

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        activacion?.liberar()
        activacion = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Abrir el micrófono al decir "Lumina" o "Lumi".
        activacion = PalabraActivacion(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

        // Temperatura del teléfono para el banco de pruebas (lib/services/banco_pruebas.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumina/termico")
            .setMethodCallHandler { llamada, resultado ->
                if (llamada.method == "estado") {
                    resultado.success(leerEstadoTermico())
                } else {
                    resultado.notImplemented()
                }
            }

        // Lumina Cam con red propia (lib/services/red_wifi_local.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumina/red")
            .setMethodCallHandler { llamada, resultado ->
                when (llamada.method) {
                    "usarWifi" -> resultado.success(usarWifi())
                    "soltarWifi" -> {
                        soltarWifi()
                        resultado.success(null)
                    }
                    else -> resultado.notImplemented()
                }
            }

        // Emergencia y batería (lib/services/servicios_telefono.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lumina/telefono")
            .setMethodCallHandler { llamada, resultado ->
                when (llamada.method) {
                    "enviarSms" -> resultado.success(
                        enviarSms(
                            llamada.argument<String>("numero") ?: "",
                            llamada.argument<String>("texto") ?: "",
                        )
                    )
                    "llamar" -> resultado.success(
                        llamar(llamada.argument<String>("numero") ?: "")
                    )
                    "bateria" -> resultado.success(leerBateria())
                    else -> resultado.notImplemented()
                }
            }
    }

    private fun tienePermiso(permiso: String) =
        checkSelfPermission(permiso) == PackageManager.PERMISSION_GRANTED

    /**
     * Con permiso, envía el SMS directamente (sin que el usuario toque nada).
     * Sin permiso, abre la app de mensajes con el texto listo.
     * Devuelve "hecho", "abierto" o "fallo".
     */
    private fun enviarSms(numero: String, texto: String): String {
        if (numero.isBlank()) return "fallo"
        if (tienePermiso(Manifest.permission.SEND_SMS)) {
            try {
                @Suppress("DEPRECATION")
                val sms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    getSystemService(SmsManager::class.java)
                } else {
                    SmsManager.getDefault()
                }
                // El enlace de la ubicación puede pasar de 160 caracteres
                sms.sendMultipartTextMessage(numero, null, sms.divideMessage(texto), null, null)
                return "hecho"
            } catch (e: Exception) {
                // Sin SIM o sin señal: se intenta abrir la app de mensajes
            }
        }
        return abrir(Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:$numero")).apply {
            putExtra("sms_body", texto)
        })
    }

    /** Con permiso, llama directamente; sin permiso, abre el marcador con el número. */
    private fun llamar(numero: String): String {
        if (numero.isBlank()) return "fallo"
        if (tienePermiso(Manifest.permission.CALL_PHONE)) {
            try {
                startActivity(Intent(Intent.ACTION_CALL, Uri.parse("tel:$numero")).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                })
                return "hecho"
            } catch (e: Exception) {
                // Se intenta con el marcador
            }
        }
        return abrir(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$numero")))
    }

    private fun abrir(intent: Intent): String = try {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
        "abierto"
    } catch (e: ActivityNotFoundException) {
        "fallo"
    }

    private fun leerBateria(): Map<String, Any> {
        val gestor = getSystemService(Context.BATTERY_SERVICE) as BatteryManager
        val nivel = gestor.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        val cargando = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            gestor.isCharging
        } else {
            val estado = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                ?.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
            estado == BatteryManager.BATTERY_STATUS_CHARGING ||
                estado == BatteryManager.BATTERY_STATUS_FULL
        }
        return mapOf("nivel" to nivel, "cargando" to cargando)
    }

    /**
     * La red "Lumina-Camara" no tiene internet, así que Android sigue usando los
     * datos móviles y la app no llega a la cámara (192.168.4.1). Esto hace que
     * SOLO esta app use el Wi-Fi. El resto del teléfono (y el reconocimiento de
     * voz de Google) sigue con datos móviles.
     */
    @Suppress("DEPRECATION") // allNetworks: simple y funciona en todas las versiones
    private fun usarWifi(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val conectividad = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val wifi = conectividad.allNetworks.firstOrNull { red ->
            conectividad.getNetworkCapabilities(red)
                ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        } ?: return false
        return conectividad.bindProcessToNetwork(wifi)
    }

    private fun soltarWifi() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        val conectividad = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        conectividad.bindProcessToNetwork(null)
    }

    private fun leerEstadoTermico(): Map<String, Any?> {
        val energia = getSystemService(Context.POWER_SERVICE) as PowerManager

        // 0 = normal ... 6 = apagado (Android 10+)
        val estado = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            energia.currentThermalStatus
        } else {
            -1
        }

        // 1.0 = el sistema está por bajar la velocidad del procesador (Android 11+).
        // Devuelve NaN si el teléfono no lo soporta.
        val margen: Double? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            energia.getThermalHeadroom(10).toDouble().takeUnless { it.isNaN() }
        } else {
            null
        }

        // Temperatura de la batería en décimas de °C. Funciona en todos los teléfonos.
        val bateria = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val decimas = bateria?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
        val bateriaC = if (decimas == null || decimas == Int.MIN_VALUE) null else decimas / 10.0

        return mapOf("estado" to estado, "margen" to margen, "bateria" to bateriaC)
    }
}
