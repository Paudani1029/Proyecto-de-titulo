import 'dart:async';
import 'dart:io' show File;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState;

import '../models/aviso_historial.dart';
import '../models/deteccion.dart';
import '../services/comandos_voz_service.dart';
import '../services/descripcion_ia_service.dart';
import '../services/detector_objetos.dart';
import '../services/detector_onnx.dart';
import '../services/fuente_imagen.dart';
import '../services/fuente_imagen_esp32.dart';
import '../services/fuente_imagen_telefono.dart';
import '../services/lector_codigos_service.dart';
import '../services/lector_texto_service.dart';
import '../services/muestreo_imagen.dart';
import '../services/palabra_activacion_service.dart';
import '../services/preferencias_camara.dart';
import '../services/preferencias_emergencia.dart';
import '../services/productos_service.dart';
import '../services/pulso_proximidad.dart';
import '../services/recordatorios_service.dart';
import '../services/registro_avisos_service.dart';
import '../services/sensor_caidas.dart';
import '../services/sensor_inclinacion.dart';
import '../services/servicios_telefono.dart';
import '../services/vibrador_avisos.dart';
import '../services/voz_service.dart';
import 'codigo_barras.dart';
import 'colores.dart';
import 'emergencia.dart';
import 'generador_respuestas.dart';
import 'datos_en_texto.dart';
import 'hora_fecha.dart';
import 'guia_busqueda.dart';
import 'guia_lectura.dart';
import 'lector_textos.dart';
import 'interprete_comandos.dart';
import 'medicamentos.dart';
import 'movimiento_usuario.dart';
import 'orientacion_camara.dart';
import 'puertas_y_escaleras.dart';
import 'registro_avisos.dart';
import 'seguimiento_vehiculos.dart';
import 'semaforos.dart';
import 'velocidad_voz.dart';
import 'vibracion_avisos.dart';

/// Lo que la pantalla necesita saber para dibujarse.
enum EstadoAsistente {
  conectando,
  sinCamara,
  atento,
  escuchando,
  pensando,
  buscando,
  leyendo,
  guiando,
}

/// Cerebro de Lumina.
///
/// - Se queda EN SILENCIO por defecto.
/// - Habla cuando el usuario toca el círculo y le pregunta algo.
/// - En segundo plano revisa la cámara y avisa SOLO si hay un peligro cercano
///   (vehículos, bicicletas, perros). En modo guía avisa de más cosas.
class Asistente extends ChangeNotifier {
  Asistente({
    FuenteImagen? fuente,
    DetectorObjetos? detector,
    VozService? voz,
    ComandosVozService? comandos,
    PulsoProximidad? pulso,
    SensorInclinacion? inclinacion,
    VibradorAvisos? vibrador,
    LectorTexto? lector,
    LectorCodigos? codigos,
    BuscadorProductos? productos,
    ServiciosTelefono? telefono,
    DescripcionIa? ia,
    PalabraActivacion? activacion,
  })  : _lector = lector ?? LectorTextoMlKit(),
        _codigos = codigos ?? LectorCodigosMlKit(),
        _productos = productos ?? BuscadorOpenFoodFacts(),
        _ia = ia ?? DescripcionIaSupabase(),
        _activacion = activacion ?? PalabraActivacionVosk(),
        _telefono = telefono ?? ServiciosTelefonoAndroid(),
        _fuente = fuente ?? FuenteImagenTelefono(),
        _fuenteFija = fuente != null,
        _pulso = pulso ?? PulsoProximidad(),
        _inclinacion = inclinacion ?? SensorInclinacionAcelerometro(),
        _vibrador = vibrador ?? VibradorAvisos(),
        _detector = detector ?? DetectorOnnx(),
        _voz = voz ?? VozService(),
        _comandos = comandos ?? ComandosVozService();

  FuenteImagen _fuente; // cambia si el usuario elige otra cámara en Ajustes
  final bool _fuenteFija; // la pasaron al crear el asistente (pruebas)
  final DetectorObjetos _detector;
  final VozService _voz;
  final ComandosVozService _comandos;
  final PulsoProximidad _pulso;
  final SensorInclinacion _inclinacion; // hacia dónde apunta la cámara (modo guía)
  final VibradorAvisos _vibrador; // los avisos de peligro también se sienten
  final LectorTexto _lector;
  final LectorCodigos _codigos;
  final BuscadorProductos _productos;
  final ServiciosTelefono _telefono;
  final DescripcionIa _ia;

  final PalabraActivacion _activacion; // oye "Lumina" o "Lumi"
  bool _permisoMicrofono = false;
  bool _enPantalla = true; // la app está a la vista
  AppLifecycleListener? _cicloDeVida;
  bool _esperandoIa = false; // la descripción con IA tarda unos segundos
  Timer? _relojRemedios;
  final Set<String> _remediosAvisados = {};
  bool _leyendo = false; // lo último que dijo fue la lectura de un texto

  /// Pedir ayuda al contacto de emergencia (la pantalla muestra la cuenta regresiva).
  late final Emergencia emergencia = Emergencia(
    telefono: _telefono,
    decir: _decir,
    nombreContacto: () => nombreContactoEmergencia.value,
    telefonoContacto: () => telefonoContactoEmergencia.value,
  );
  late final SensorCaidas _sensorCaidas = SensorCaidas(alCaer: _alCaer);

  /// La pantalla lo asigna para abrir la lupa cuando el usuario la pide por voz.
  VoidCallback? alPedirLupa;
  bool _lupaAbierta = false;

  // --- Estado visible ---
  bool _camaraLista = false;
  bool _errorCamara = false;
  bool _escuchando = false; // el micrófono está abierto
  bool _pensando = false; // analizando una foto para responder
  bool _modoGuia = false;
  GuiaBusqueda? _busqueda; // no es null mientras guía hacia un objeto
  GuiaLectura? _lectura; // no es null mientras guía para leer un texto
  GuiaCodigo? _escaneo; // no es null mientras busca un código de barras
  String _ultimoMensaje = 'Toca el círculo y pregúntame algo.';
  final List<AvisoHistorial> _historial = [];

  bool get errorCamara => _errorCamara;
  bool get modoGuia => _modoGuia;
  bool get buscando => _busqueda != null;
  bool get leyendoTexto => _lectura != null || _escaneo != null;

  /// true si la cámara en uso tiene linterna (la del teléfono).
  bool get tieneLinterna => _fuente is ConLinterna;
  bool get linternaEncendida {
    final Object f = _fuente;
    return f is ConLinterna && f.linternaEncendida;
  }

  /// Con la lupa abierta, Lumina Cam manda fotos más seguido.
  set lupaAbierta(bool abierta) => _lupaAbierta = abierta;

  /// Nombre de lo que se está buscando ("la botella"), o null.
  String? get objetoBuscado => _busqueda?.nombre.conArticulo;
  String get ultimoMensaje => _ultimoMensaje;
  List<AvisoHistorial> get historial => List.unmodifiable(_historial);

  /// true si el micrófono se abre diciendo "Lumina" o "Lumi".
  bool get respondeAlNombre => activarConNombre.value && _permisoMicrofono;

  String get _comoHablarme => respondeAlNombre
      ? 'Di Lumina, o toca el círculo, para hablarme.'
      : 'Toca el círculo para hablarme.';

  EstadoAsistente get estado {
    if (_errorCamara) return EstadoAsistente.sinCamara;
    if (!_camaraLista) return EstadoAsistente.conectando;
    if (_escuchando) return EstadoAsistente.escuchando;
    if (_pensando || _esperandoIa) return EstadoAsistente.pensando;
    if (_busqueda != null) return EstadoAsistente.buscando;
    if (_lectura != null || _escaneo != null) return EstadoAsistente.leyendo;
    if (_modoGuia) return EstadoAsistente.guiando;
    return EstadoAsistente.atento;
  }

  /// Lumina Cam (XIAO ESP32S3 Sense), si es la cámara en uso.
  FuenteImagenEsp32? get camaraEsp32 {
    final f = _fuente;
    return f is FuenteImagenEsp32 ? f : null;
  }

  /// true mientras se conecta o cambia de cámara.
  bool get cambiandoCamara => _cambiandoCamara;

  /// Para la vista previa (solo existe con la cámara del teléfono).
  CameraController? get controladorCamara {
    final f = _fuente;
    return f is FuenteImagenTelefono ? f.controller : null;
  }

  // --- Interno ---
  bool _activo = true; // pasa a false al cerrar la pantalla
  bool _cancelado = false;
  Future<void> _cola = Future<void>.value();
  final Map<String, DateTime> _ultimasAlertas = {};
  final _confirmador = ConfirmadorPuertasEscaleras();
  final _semaforo = VigiaSemaforo();
  final _orientacion = VigiaOrientacion();
  final _seguidor = SeguidorVehiculos(); // ¿el vehículo se acerca o está detenido?
  final _movimiento = DetectorMovimiento(); // ¿la persona camina o está quieta?
  RegistroAvisosService get _registro => RegistroAvisosService.instancia;
  bool _huboAlerta = false;
  bool _huboEscalera = false;
  int _libres = 0;
  bool _bucleIniciado = false;
  bool _cambiandoCamara = false;
  int _fotosFallidas = 0; // seguidas; sirve para notar si se cayó la cámara
  bool _avisoSinConexion = false;

  void _notificar() {
    if (_activo) notifyListeners();
  }

  @override
  void dispose() {
    _activo = false;
    _lectura = null; // corta el ciclo de lectura
    _escaneo = null;
    detectarCaidas.removeListener(_configurarCaidas);
    activarConNombre.removeListener(_alCambiarActivacion);
    _cicloDeVida?.dispose();
    _activacion.alOir = null;
    unawaited(_activacion.detener());
    _relojRemedios?.cancel();
    _sensorCaidas.detener();
    _inclinacion.detener();
    emergencia.dispose();
    unawaited(_pulso.liberar());
    _lector.liberar();
    _codigos.liberar();
    _comandos.liberar();
    _fuente.desconectar();
    _detector.liberar();
    _voz.detener();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // Arranque
  // ------------------------------------------------------------------

  Future<void> iniciar() async {
    // Las caídas se vigilan aunque la cámara falle
    _configurarCaidas();
    detectarCaidas.addListener(_configurarCaidas);
    // Con la app abierta, además de la notificación, Lumina lo dice en voz alta
    _relojRemedios = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _revisarRemedios(),
    );

    // Antes que la cámara: Android muestra un permiso a la vez
    await _prepararActivacion();
    if (!_activo) return;

    if (!_fuenteFija && usarCamaraEsp32.value) {
      await usarCamara(esp32: true, alIniciar: true);
      return;
    }

    final ok = await _fuente.conectar();
    if (!_activo) {
      _fuente.desconectar();
      return;
    }
    if (!ok) {
      _errorCamara = true;
      _decir('No pude abrir la cámara. Revisa el permiso de la aplicación.');
      return;
    }
    _camaraLista = true;
    _decir('Lumina lista. $_comoHablarme');
    _iniciarBucle();
  }

  void _iniciarBucle() {
    if (_bucleIniciado) return;
    _bucleIniciado = true;
    unawaited(_bucleVigilancia());
  }

  // ------------------------------------------------------------------
  // Elegir cámara: la del teléfono o Lumina Cam (XIAO ESP32S3 Sense)
  // ------------------------------------------------------------------

  /// Cambia de cámara. Si Lumina Cam no responde, sigue con la del teléfono
  /// (sin cámara la app no sirve, y el usuario podría no notar el problema).
  /// La preferencia se guarda igual, para volver a intentarlo la próxima vez.
  Future<void> usarCamara({required bool esp32, bool alIniciar = false}) async {
    if (_cambiandoCamara || _fuenteFija) return;
    usarCamaraEsp32.value = esp32;

    _cambiandoCamara = true;
    _camaraLista = false;
    _errorCamara = false;
    _notificar();

    final FuenteImagen nueva = esp32
        ? FuenteImagenEsp32(
            ipConocida: ipCamaraEsp32.value,
            alEncontrar: (ip) => ipCamaraEsp32.value = ip,
          )
        : FuenteImagenTelefono();
    await _reemplazarFuente(nueva);

    var ok = await nueva.conectar();
    if (!_activo) return;

    String mensaje;
    if (ok) {
      mensaje = esp32
          ? 'Cámara Lumina conectada.'
          : 'Usando la cámara del teléfono.';
    } else if (esp32) {
      mensaje = 'No encontré la cámara Lumina. Revisa que esté encendida y '
          'conectada al punto de acceso de tu teléfono. '
          'Mientras tanto uso la cámara del teléfono.';
      final telefono = FuenteImagenTelefono();
      await _reemplazarFuente(telefono);
      ok = await telefono.conectar();
      if (!_activo) return;
    } else {
      mensaje = 'No pude abrir la cámara. Revisa el permiso de la aplicación.';
    }
    if (alIniciar && ok) mensaje += ' Lumina lista. $_comoHablarme';

    _cambiandoCamara = false;
    _camaraLista = ok;
    _errorCamara = !ok;
    _fotosFallidas = 0;
    _avisoSinConexion = false;
    _decir(mensaje);
    if (ok) _iniciarBucle();
  }

  /// Cambia la fuente dentro de la cola, así ninguna foto queda a medio tomar.
  Future<void> _reemplazarFuente(FuenteImagen nueva) async {
    final anterior = await _enCola(() async {
      final a = _fuente;
      _fuente = nueva;
      return a;
    });
    anterior.desconectar();
  }

  // ------------------------------------------------------------------
  // Hablar
  // ------------------------------------------------------------------

  /// Dice algo en voz alta y lo deja guardado como último mensaje.
  void _decir(String texto) {
    _ultimoMensaje = texto;
    _historial.insert(0, AvisoHistorial(texto, DateTime.now()));
    if (_historial.length > 20) _historial.removeLast();
    _notificar();
    unawaited(_voz.hablar(texto));
  }

  /// Más rápida (+1) o más lenta (-1). Lo usan la voz y los botones de Ajustes.
  void cambiarVoz(int paso) => _decir(cambiarVelocidadVoz(paso));

  void repetirUltimo() {
    unawaited(_voz.hablar(_ultimoMensaje));
  }

  // ------------------------------------------------------------------
  // Cámara + detector (una sola foto a la vez)
  // ------------------------------------------------------------------

  Future<T> _enCola<T>(Future<T> Function() tarea) {
    final resultado = Completer<T>();
    _cola = _cola.then((_) async {
      try {
        resultado.complete(await tarea());
      } catch (e, s) {
        resultado.completeError(e, s);
      }
    });
    return resultado.future;
  }

  /// Toma una foto, busca objetos y BORRA la foto (no se guarda nada).
  ///
  /// [conLaFoto] se llama antes de borrarla, por si hay que mirar algo más en
  /// ella (el color de un semáforo).
  Future<List<Deteccion>?> _analizar({
    Future<void> Function(String ruta, List<Deteccion> detecciones)? conLaFoto,
  }) {
    return _enCola<List<Deteccion>?>(() async {
      final ruta = await _fuente.capturarFoto();
      _registrarCaptura(ruta != null);
      if (ruta == null) return null;
      try {
        final detecciones = await _detector.detectar(ruta);
        if (conLaFoto != null) await conLaFoto(ruta, detecciones);
        return detecciones;
      } catch (e) {
        debugPrint('Error al detectar: $e');
        return null;
      } finally {
        try {
          await File(ruta).delete();
        } catch (_) {}
      }
    });
  }

  /// Avisa si la cámara deja de mandar fotos (p. ej. Lumina Cam se apagó o quedó
  /// lejos del teléfono) y también cuando vuelve.
  void _registrarCaptura(bool ok) {
    if (!_camaraLista || _cambiandoCamara) return;
    if (ok) {
      _fotosFallidas = 0;
      if (_avisoSinConexion) {
        _avisoSinConexion = false;
        _decir('La cámara volvió a conectarse.');
      }
      return;
    }
    _fotosFallidas++;
    if (_fotosFallidas == 5 && !_avisoSinConexion) {
      _avisoSinConexion = true;
      _decir(camaraEsp32 != null
          ? 'Perdí la conexión con la cámara Lumina. Revisa que esté encendida '
              'y cerca del teléfono. Te aviso cuando vuelva.'
          : 'No puedo tomar fotos con la cámara. Te aviso cuando vuelva.');
    }
  }

  // ------------------------------------------------------------------
  // Abrir el micrófono diciendo "Lumina" o "Lumi"
  // ------------------------------------------------------------------

  Future<void> _prepararActivacion() async {
    _activacion.alOir = (orden) => unawaited(_alOirNombre(orden));
    activarConNombre.addListener(_alCambiarActivacion);
    // Con la app fuera de la vista no se escucha (privacidad y batería)
    _cicloDeVida = AppLifecycleListener(
      onStateChange: (estado) {
        if (estado == AppLifecycleState.inactive) return; // un aviso encima
        _enPantalla = estado == AppLifecycleState.resumed;
        _actualizarActivacion();
      },
    );
    if (activarConNombre.value) {
      _permisoMicrofono = await _activacion.pedirPermiso();
    }
    _actualizarActivacion();
  }

  Future<void> _alCambiarActivacion() async {
    if (activarConNombre.value && !_permisoMicrofono) {
      _permisoMicrofono = await _activacion.pedirPermiso();
      if (!_activo) return;
      if (!_permisoMicrofono) {
        _decir('No puedo usar el micrófono. Revisa el permiso de la aplicación.');
      }
    }
    _actualizarActivacion();
    _notificar();
  }

  /// Escucha el nombre solo cuando corresponde: nunca mientras el micrófono lo
  /// usa el reconocedor de órdenes.
  void _actualizarActivacion() {
    final escuchar =
        _activo && _enPantalla && !_escuchando && respondeAlNombre;
    unawaited(escuchar ? _activacion.iniciar() : _activacion.detener());
  }

  Future<void> _alOirNombre(String oido) async {
    if (!_activo || _escuchando) return;
    final sonando = _voz.sonando;
    final ocupada = _pensando || _esperandoIa;
    // Puede ser su propia voz: "Lumina lista"
    if (ocupada || nombraALumina(sonando)) {
      _actualizarActivacion();
      return;
    }

    // Si Lumina estaba hablando, lo oído trae mezclada su voz: mejor preguntar
    final orden = sonando.isEmpty ? ordenDeCorrido(oido) : null;
    if (orden == null) {
      await tocarCirculo();
      return;
    }
    debugPrint('Orden de corrido: "$oido"');
    _actualizarActivacion();
    await _ejecutar(orden);
  }

  // ------------------------------------------------------------------
  // Comandos de voz
  // ------------------------------------------------------------------

  /// El usuario toca el círculo: se abre el micrófono (o se cancela si ya estaba abierto).
  Future<void> tocarCirculo() async {
    // Sin cámara igual se puede hablar: hora, batería, emergencia...
    if (_pensando || _esperandoIa) return;

    if (_escuchando) {
      _cancelado = true;
      await _comandos.cancelar();
      return;
    }

    if (!await _comandos.preparar()) {
      _actualizarActivacion();
      _decir('No puedo usar el micrófono. Revisa el permiso de la aplicación.');
      return;
    }

    await _voz.detener(); // que no se escuche a sí misma
    _pulso.detener(); // ni los pitidos; vuelven con la próxima foto
    _cancelado = false;
    _escuchando = true;
    _notificar();

    await _activacion.detener(); // el micrófono es de uno a la vez
    final frase = _cancelado ? null : await _comandos.escucharUnaVez();

    _escuchando = false;
    _permisoMicrofono = true; // ya se pudo usar
    _actualizarActivacion();
    if (_cancelado) {
      _cancelado = false;
      _notificar();
      return;
    }
    _notificar();

    if (frase == null) {
      _decir(respondeAlNombre
          ? 'No te escuché. Di Lumina y vuelve a intentarlo.'
          : 'No te escuché. Toca el círculo y vuelve a intentarlo.');
      return;
    }
    debugPrint('Comando oído: "$frase"');
    await _ejecutar(interpretarComando(frase));
  }

  Future<void> _ejecutar(Comando c) async {
    final estabaLeyendo = _leyendo;
    _leyendo = false;

    // Un comando nuevo reemplaza a la lectura en curso ("para" y "repite" no)
    final sigueLectura = c.tipo == TipoComando.detenerGuia ||
        c.tipo == TipoComando.cancelar ||
        c.tipo == TipoComando.repetir;
    if (_lectura != null && !sigueLectura) _lectura = null;
    if (_escaneo != null && !sigueLectura) _escaneo = null;

    switch (c.tipo) {
      case TipoComando.leerTexto:
        // Sin await: la guía dura varios segundos y el círculo debe seguir
        // respondiendo (para decir "para", por ejemplo)
        unawaited(leerTexto(que: c.queLeer));
      case TipoComando.falsoAviso:
        marcarAvisoFalso();
      case TipoComando.producto:
        unawaited(reconocerProducto());
      case TipoComando.queHayEnfrente:
        if (_faltaCamara()) return;
        await _responderConFoto(describirEscena);
      case TipoComando.describirIa:
        await describirConIa();
      case TipoComando.recordarMedicamento:
        unawaited(recordarMedicamento(c.texto));
      case TipoComando.cualMedicamento:
        unawaited(leerTexto(
          que: QueLeer.medicamento,
          buscarDato: IdentificadorMedicamento(medicamentos.value).procesar,
        ));
      case TipoComando.listarMedicamentos:
        _decir(describirMisRemedios(medicamentos.value));
      case TipoComando.borrarMedicamento:
        await _borrarRemedio(c.texto);
      case TipoComando.dondeEsta:
        if (c.clase == null || !_detector.conoce(c.clase!)) {
          // Objeto desconocido, no dicho o que el modelo actual no sabe detectar:
          // se responde sin gastar una foto
          _decir(responderBusqueda(
            clase: null,
            objetoPedido: c.objetoPedido,
            detecciones: const [],
          ));
        } else if (!_faltaCamara()) {
          _iniciarBusqueda(c.clase!);
        }
      case TipoComando.guiarCamino:
        _activarGuia();
      case TipoComando.detenerGuia:
      case TipoComando.cancelar:
        // Lo primero que se cancela es una emergencia en cuenta regresiva
        if (emergencia.cancelar()) return;
        _detener(estabaLeyendo);
      case TipoComando.emergencia:
        pedirAyuda();
      case TipoComando.color:
        await _responderConImagen(describirColor);
      case TipoComando.luz:
        await _responderConImagen(responderLuz);
      case TipoComando.linterna:
        await cambiarLinterna(c.encender);
      case TipoComando.lupa:
        final abrir = alPedirLupa;
        if (abrir == null) {
          _decir('No puedo abrir la lupa ahora.');
        } else {
          abrir();
        }
      case TipoComando.hora:
        _decir(decirHora(DateTime.now()));
      case TipoComando.fecha:
        _decir(decirFecha(DateTime.now()));
      case TipoComando.bateria:
        final b = await _telefono.bateria();
        _decir(decirBateria(b?.nivel, cargando: b?.cargando ?? false));
      case TipoComando.repetir:
        repetirUltimo();
      case TipoComando.vozMasRapida:
        cambiarVoz(1);
      case TipoComando.vozMasLenta:
        cambiarVoz(-1);
      case TipoComando.vozNormal:
        _decir(restablecerVelocidadVoz());
      case TipoComando.ayuda:
        _decir(textoAyudaVoz);
      case TipoComando.irADestino:
        _decir('Todavía no puedo llevarte a un lugar. '
            'Si quieres, puedo avisarte de obstáculos: di, guía mi camino.');
      case TipoComando.desconocido:
        _decir('No entendí. Puedes decir: qué tengo enfrente, '
            'dónde está la botella, lee esto, o guía mi camino. '
            'Para más opciones, di: ayuda.');
    }
  }

  /// "Para": corta primero la búsqueda; si no había, la guía de camino.
  /// Si estaba leyendo, la voz ya se cortó al tocar el círculo.
  void _detener(bool estabaLeyendo) {
    if (_lectura != null || _escaneo != null) {
      detenerLectura();
    } else if (estabaLeyendo && _busqueda == null && !_modoGuia) {
      _decir('Listo, dejé de leer.');
    } else if (_busqueda != null) {
      detenerBusqueda();
    } else {
      _desactivarGuia();
    }
  }

  /// Avisa y devuelve true si la cámara no está lista.
  bool _faltaCamara() {
    if (_errorCamara) {
      _decir('Para eso necesito la cámara, y no está disponible. '
          'Revisa el permiso de la aplicación.');
      return true;
    }
    if (!_camaraLista) {
      _decir('La cámara se está preparando. Inténtalo en unos segundos.');
      return true;
    }
    return false;
  }

  // ------------------------------------------------------------------
  // Color, luz, linterna y lupa
  // ------------------------------------------------------------------

  /// Toma una foto, la achica y responde con [armarRespuesta] (color o luz).
  Future<void> _responderConImagen(
    String Function(ImagenPequena) armarRespuesta,
  ) async {
    if (_faltaCamara()) return;
    _pensando = true;
    _notificar();
    final imagen = await _enCola<ImagenPequena?>(() async {
      final ruta = await _fuente.capturarFoto();
      _registrarCaptura(ruta != null);
      if (ruta == null) return null;
      try {
        return await leerImagenPequena(ruta);
      } finally {
        try {
          await File(ruta).delete();
        } catch (_) {}
      }
    });
    _pensando = false;
    if (imagen == null) {
      _decir('No pude tomar la imagen. Inténtalo de nuevo.');
      return;
    }
    _decir(armarRespuesta(imagen));
  }

  /// Prende o apaga la linterna del teléfono.
  Future<void> cambiarLinterna(bool encender, {bool hablar = true}) async {
    if (hablar && _faltaCamara()) return;
    final ok = await _enCola<bool?>(() async {
      final Object f = _fuente;
      if (f is! ConLinterna) return null;
      return f.cambiarLinterna(encender);
    });
    _notificar();
    if (!hablar) return;
    if (ok == null) {
      _decir('La cámara Lumina no tiene linterna. Si necesitas luz, '
          'cambia a la cámara del teléfono en Ajustes.');
    } else if (!ok) {
      _decir('No pude usar la linterna. Puede que este teléfono no tenga.');
    } else {
      _decir(encender ? 'Linterna encendida.' : 'Linterna apagada.');
    }
  }

  /// Foto para la lupa. NO se borra: la lupa la borra al cerrarse.
  Future<String?> fotoParaLupa() {
    return _enCola<String?>(() async {
      final ruta = await _fuente.capturarFoto();
      _registrarCaptura(ruta != null);
      return ruta;
    });
  }

  // ------------------------------------------------------------------
  // Descripción detallada con IA
  // ------------------------------------------------------------------

  /// "Descríbeme con detalle": manda la foto a Claude (vía Supabase). Si no se
  /// puede (sin internet, sin sesión o desactivada), describe con el detector
  /// del teléfono, que funciona siempre.
  ///
  /// No usa _pensando: la respuesta tarda unos segundos y mientras tanto la
  /// vigilancia de peligros tiene que seguir funcionando.
  Future<void> describirConIa() async {
    if (_faltaCamara()) return;
    _esperandoIa = true;
    _notificar();
    final ruta = await _enCola<String?>(() async {
      final r = await _fuente.capturarFoto();
      _registrarCaptura(r != null);
      return r;
    });
    if (ruta == null) {
      _esperandoIa = false;
      _decir('No pude tomar la imagen. Inténtalo de nuevo.');
      return;
    }

    try {
      String? aviso;
      if (usarDescripcionIa.value) {
        _decir('Mirando con detalle…');
        try {
          final descripcion = await _ia.describir(ruta);
          if (!_activo) return;
          _decir(descripcion);
          return;
        } on ErrorIa catch (e) {
          aviso = '${mensajeFalloIa(e.motivo)} Sin internet veo esto:';
        }
      } else {
        aviso = 'La descripción detallada está desactivada, porque envía la '
            'foto a internet. Se activa en Ajustes. Por ahora veo esto:';
      }

      final detecciones = await _enCola<List<Deteccion>?>(() async {
        try {
          return await _detector.detectar(ruta);
        } catch (_) {
          return null;
        }
      });
      if (!_activo) return;
      _decir(detecciones == null
          ? '$aviso nada, no pude analizar la imagen.'
          : '$aviso ${describirEscena(detecciones)}');
    } finally {
      _esperandoIa = false;
      _notificar();
      try {
        await File(ruta).delete();
      } catch (_) {}
    }
  }

  // ------------------------------------------------------------------
  // Remedios
  // ------------------------------------------------------------------

  /// "Recuérdame tomar esto a las 8": lee el nombre en la caja y guarda el
  /// recordatorio diario.
  Future<void> recordarMedicamento(String frase) async {
    final horas = horasEnFrase(frase);
    if (horas.isEmpty) {
      _decir('¿A qué hora lo tomas? Dime, por ejemplo: recuérdame tomar esto '
          'a las 8 de la mañana. O: cada 8 horas.');
      return;
    }
    final lector = LectorNombreMedicamento();
    await leerTexto(
      que: QueLeer.medicamento,
      buscarDato: (bloques) {
        final nombre = lector.procesar(bloques);
        if (nombre == null) return null;
        unawaited(_guardarRemedio(nombre, horas));
        return 'Listo. Te recordaré tomar $nombre ${describirHoras(horas)}, '
            'todos los días. Si el nombre no quedó bien, puedes corregirlo '
            'en Ajustes.';
      },
    );
  }

  Future<void> _guardarRemedio(String nombre, List<HoraToma> horas) async {
    final primero = medicamentos.value.isEmpty;
    await RecordatoriosService.agregar(nombre, horas);
    if (!primero) return;
    final permiso = await RecordatoriosService.pedirPermiso();
    if (!permiso && _activo) {
      await Future<void>.delayed(const Duration(seconds: 8));
      _decir('No tengo permiso para mostrar notificaciones, así que solo te '
          'avisaré con la aplicación abierta. Puedes darlo en los ajustes '
          'del teléfono.');
    }
  }

  Future<void> _borrarRemedio(String frase) async {
    final lista = medicamentos.value;
    if (lista.isEmpty) {
      _decir('No tienes recordatorios de remedios.');
      return;
    }
    final med = reconocerMedicamento([frase], lista) ??
        (lista.length == 1 ? lista.first : null);
    if (med == null) {
      _decir('No supe cuál borrar. Dime el nombre, por ejemplo: borra el '
          'recordatorio de ${lista.first.nombre}.');
      return;
    }
    await RecordatoriosService.borrar(med.id);
    _decir('Borré el recordatorio de ${med.nombre}.');
  }

  /// Si la app está abierta, dice en voz alta qué remedio toca.
  void _revisarRemedios() {
    if (!_activo || emergencia.activa) return;
    final ahora = DateTime.now();
    final toca = remediosDeAhora(medicamentos.value, ahora);
    if (toca.isEmpty) return;
    final clave = '${ahora.year}-${ahora.month}-${ahora.day} '
        '${ahora.hour}:${ahora.minute}';
    final nuevos = [
      for (final m in toca)
        if (_remediosAvisados.add('${m.id} $clave')) m,
    ];
    if (nuevos.isEmpty) return;
    if (_remediosAvisados.length > 200) _remediosAvisados.clear();
    unawaited(_pulso.exito());
    final nombres = nuevos.map((m) => m.nombre).join(' y ');
    _decir('Es hora de tomar $nombres.');
  }

  // ------------------------------------------------------------------
  // Emergencia y caídas
  // ------------------------------------------------------------------

  /// "Auxilio" o el botón SOS: cuenta regresiva y luego avisa al contacto.
  void pedirAyuda() {
    if (emergencia.activa) return;
    _lectura = null;
    if (_busqueda != null) {
      _busqueda = null;
      _pulso.detener();
    }
    emergencia.pedirAyuda();
  }

  void _configurarCaidas() {
    if (detectarCaidas.value) {
      _sensorCaidas.iniciar();
    } else {
      _sensorCaidas.detener();
    }
  }

  void _alCaer() {
    if (!_activo || emergencia.activa) return;
    unawaited(_pulso.exito()); // vibración fuerte para llamar la atención
    if (!hayContactoEmergencia) {
      _decir('Parece que te caíste. ¿Estás bien? Si necesitas ayuda, llama '
          'al 131. Puedes agregar un contacto de emergencia en Ajustes.');
      return;
    }
    _lectura = null;
    if (_busqueda != null) {
      _busqueda = null;
      _pulso.detener();
    }
    emergencia.pedirAyuda(
      motivo: 'posible caída',
      segundos: 30,
      mensajeInicial: 'Parece que te caíste. ¿Estás bien? Si no respondes en '
          '30 segundos, aviso a ${emergencia.nombreContacto}. '
          'Di: estoy bien, o toca Cancelar.',
    );
    // Después de la pregunta, se abre el micrófono para oír "estoy bien"
    unawaited(Future<void>.delayed(const Duration(seconds: 9), () async {
      if (_activo &&
          emergencia.estado == EstadoEmergencia.cuentaRegresiva &&
          !_escuchando) {
        await tocarCirculo();
      }
    }));
  }

  // ------------------------------------------------------------------
  // Leer textos ("lee esto", "¿cuándo vence?", "¿cuánto cuesta?", botón Leer)
  // ------------------------------------------------------------------

  /// Guía para encuadrar el texto y lo lee (o busca solo el dato pedido).
  /// Saca fotos seguidas hasta terminar; los avisos de peligro siguen activos.
  Future<void> leerTexto({
    QueLeer que = QueLeer.todo,
    String? Function(List<BloqueTexto>)? buscarDato,
  }) async {
    if (_faltaCamara()) return;

    // Las instrucciones de la búsqueda cortarían la lectura
    if (_busqueda != null) {
      _busqueda = null;
      _pulso.detener();
    }

    final guia =
        GuiaLectura(que: que, inicio: DateTime.now(), buscarDato: buscarDato);
    _lectura = guia;
    _decir(guia.mensajeInicial);

    // Con poca luz se prende la linterna sola (y se apaga al terminar)
    var revisarLuz = tieneLinterna && !linternaEncendida;
    var prendioLinterna = false;
    try {
      while (_activo && identical(_lectura, guia)) {
        // Mientras el usuario habla, ni fotos ni instrucciones
        if (_escuchando || _pensando) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          continue;
        }

        double? brillo;
        final bloques = await _leerFoto(
          alMedirLuz: revisarLuz ? (b) => brillo = b : null,
        );
        if (!_activo || !identical(_lectura, guia)) break; // la cancelaron
        if (bloques == null) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          continue;
        }
        if (brillo != null) {
          revisarLuz = false;
          if (brillo! < brilloPocaLuz) {
            await cambiarLinterna(true, hablar: false);
            prendioLinterna = linternaEncendida;
            if (prendioLinterna) {
              _decir('Hay poca luz. Prendí la linterna.');
              await Future<void>.delayed(const Duration(milliseconds: 1500));
              continue; // esta foto salió oscura: mejor tomar otra
            }
          }
        }

        final paso = guia.procesar(bloques, DateTime.now());
        if (paso.terminada) _lectura = null;
        if (paso.mensaje != null) {
          _decir(paso.mensaje!);
        } else if (paso.terminada) {
          _notificar();
        }
        if (paso.terminada) {
          if (paso.exito) unawaited(_pulso.exito()); // vibración: "¡listo!"
          _leyendo = paso.exito && que == QueLeer.todo;
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    } finally {
      if (prendioLinterna && _activo) {
        await cambiarLinterna(false, hablar: false);
      }
    }
  }

  // ------------------------------------------------------------------
  // Código de barras ("¿qué producto es?")
  // ------------------------------------------------------------------

  /// Busca el código de barras girando el producto y dice qué es.
  /// Los avisos de peligro siguen activos mientras tanto.
  Future<void> reconocerProducto() async {
    if (_faltaCamara()) return;
    if (_busqueda != null) {
      _busqueda = null;
      _pulso.detener();
    }
    _lectura = null;

    final guia = GuiaCodigo(inicio: DateTime.now());
    _escaneo = guia;
    _decir(GuiaCodigo.mensajeInicial);
    _notificar();

    String? codigo;
    while (_activo && identical(_escaneo, guia)) {
      if (_escuchando || _pensando) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        continue;
      }
      final leidos = await _leerCodigos();
      if (!_activo || !identical(_escaneo, guia)) return; // la cancelaron
      final paso = guia.procesar(leidos ?? const [], DateTime.now());
      if (paso.mensaje != null) _decir(paso.mensaje!);
      if (paso.terminada) {
        codigo = paso.codigo;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    if (codigo == null) {
      if (identical(_escaneo, guia)) _escaneo = null;
      _notificar();
      return;
    }

    unawaited(_pulso.exito()); // vibración: "¡lo encontré!"
    _decir('Encontré el código. Buscando el producto…');
    final r = await _productos.buscar(codigo);
    if (!_activo || !identical(_escaneo, guia)) return;
    _escaneo = null;
    _decir(switch (r.estado) {
      EstadoBusquedaProducto.encontrado => describirProducto(r.producto!),
      EstadoBusquedaProducto.noEncontrado => textoProductoNoEncontrado,
      EstadoBusquedaProducto.sinInternet => textoProductoSinInternet,
    });
  }

  /// Toma una foto y devuelve los códigos de barras que ve (null si falló).
  Future<List<String>?> _leerCodigos() {
    return _enCola<List<String>?>(() async {
      final ruta = await _fuente.capturarFoto();
      _registrarCaptura(ruta != null);
      if (ruta == null) return null;
      try {
        return await _codigos.leer(ruta);
      } catch (e) {
        debugPrint('Error al leer código de barras: $e');
        return null;
      } finally {
        try {
          await File(ruta).delete();
        } catch (_) {}
      }
    });
  }

  /// Termina la guía de lectura (comando "para" o botón Terminar).
  void detenerLectura() {
    if (_lectura == null && _escaneo == null) return;
    final eraCodigo = _escaneo != null;
    _lectura = null;
    _escaneo = null;
    _decir(eraCodigo ? 'Listo, dejé de buscar el código.' : 'Listo, dejé de leer.');
  }

  /// Toma una foto y devuelve el texto que encontró (null si falló la foto).
  /// Con [alMedirLuz], además mide el brillo de la foto.
  Future<List<BloqueTexto>?> _leerFoto({void Function(double)? alMedirLuz}) {
    return _enCola<List<BloqueTexto>?>(() async {
      final ruta = await _fuente.capturarFoto();
      _registrarCaptura(ruta != null);
      if (ruta == null) return null;
      try {
        if (alMedirLuz != null) {
          final img = await leerImagenPequena(ruta, ancho: 48);
          if (img != null) alMedirLuz(brilloPromedio(img));
        }
        return await _lector.leer(ruta);
      } catch (e) {
        debugPrint('Error al leer texto: $e');
        return null;
      } finally {
        try {
          await File(ruta).delete();
        } catch (_) {}
      }
    });
  }

  Future<void> _responderConFoto(
    String Function(List<Deteccion>) armarRespuesta,
  ) async {
    _pensando = true;
    _notificar();
    final detecciones = await _analizar();
    _pensando = false;

    if (detecciones == null) {
      _decir('No pude tomar la imagen. Inténtalo de nuevo.');
      return;
    }
    _decir(armarRespuesta(detecciones));
  }

  // ------------------------------------------------------------------
  // Guía para encontrar un objeto ("¿dónde está la botella?")
  // ------------------------------------------------------------------

  void _iniciarBusqueda(String clase) {
    // Una búsqueda nueva reemplaza a la anterior
    final guia = GuiaBusqueda(clase: clase, inicio: DateTime.now());
    _busqueda = guia;
    _pulso.detener();
    _decir(guia.mensajeInicial);
  }

  /// Termina la búsqueda (comando "para" o botón de la pantalla).
  void detenerBusqueda() {
    if (_busqueda == null) return;
    _busqueda = null;
    _pulso.detener();
    _decir('Búsqueda terminada.');
  }

  void _avanzarBusqueda(List<Deteccion> detecciones) {
    final guia = _busqueda;
    if (guia == null) return;

    final paso = guia.procesar(detecciones, DateTime.now());
    if (paso.terminada) {
      _busqueda = null;
      if (guia.encontrado) {
        unawaited(_pulso.exito());
      } else {
        _pulso.detener();
      }
    } else {
      _pulso.actualizar(guia.senal);
    }
    if (paso.mensaje != null) {
      _decir(paso.mensaje!);
    } else if (paso.terminada) {
      _notificar();
    }
  }

  // ------------------------------------------------------------------
  // Modo guía y vigilancia de peligros
  // ------------------------------------------------------------------

  void alternarGuia() {
    if (_modoGuia) {
      _desactivarGuia();
    } else {
      _activarGuia();
    }
  }

  void _activarGuia() {
    if (_faltaCamara()) return;
    _modoGuia = true;
    _huboAlerta = false;
    _huboEscalera = false;
    _libres = 0;
    _ultimasAlertas.clear();
    _confirmador.reiniciar();
    _semaforo.reiniciar();
    _seguidor.reiniciar();
    _orientacion.reiniciar();
    _movimiento.reiniciar();
    _inclinacion.iniciar((x, y, z) {
      final ahora = DateTime.now();
      _orientacion.procesar(x, y, z, ahora);
      _movimiento.procesar(x, y, z, ahora);
    });
    _decir(textoActivarGuia);
  }

  /// La persona está quieta y no hay vehículos a la vista: se puede mirar
  /// menos seguido y ahorrar batería. Apenas camina o aparece un vehículo,
  /// vuelve al ritmo normal.
  bool get _guiaEnReposo =>
      _modoGuia && _movimiento.quieto && !_seguidor.hayVehiculos && _busqueda == null;

  /// true si conviene avisar hacia dónde apunta la cámara. Con Lumina Cam no:
  /// el sensor es del teléfono, no de la cámara.
  bool get _revisaOrientacion => _modoGuia && _fuente is FuenteImagenTelefono;

  void _desactivarGuia() {
    if (!_modoGuia) {
      _decir('La guía no estaba activa.');
      return;
    }
    _modoGuia = false;
    _inclinacion.detener();
    _decir('Guía terminada. Sigo atento a vehículos cercanos.');
  }

  /// Revisa la cámara una y otra vez. Cada vuelta empieza cuando termina la anterior,
  /// así nunca se acumulan análisis aunque el teléfono sea lento.
  Future<void> _bucleVigilancia() async {
    while (_activo) {
      try {
        if (!_pensando) await _revisarEscena();
      } catch (e) {
        debugPrint('Vigilancia: $e');
      }
      final pausa = _busqueda != null
          ? 250
          : (_lupaAbierta && camaraEsp32 != null)
              ? 300 // la lupa muestra las fotos de Lumina Cam
              : _modoGuia
                  ? (_guiaEnReposo ? 1000 : 400)
                  : 1200;
      await Future<void>.delayed(Duration(milliseconds: pausa));
    }
  }

  /// Una sola foto sirve para los peligros y para la búsqueda.
  Future<void> _revisarEscena() async {
    final guia = _modoGuia;
    final detecciones = await _analizar(conLaFoto: guia ? _mirarSemaforos : null);
    if (detecciones == null || !_activo) return;

    // La seguridad va primero: si hubo aviso de peligro, esta foto no guía
    final avisoPeligro = await _revisarPeligros(detecciones);

    // Mientras el usuario habla no se le dan instrucciones (el micrófono las oiría)
    // El semáforo espera si se acaba de avisar un peligro (queda pendiente)
    final semaforo = guia && _modoGuia ? _semaforo.mensaje : null;
    if (semaforo != null && !avisoPeligro && !_escuchando && !_pensando) {
      _semaforo.dicho();
      final aviso = avisoDeSemaforo(semaforo);
      unawaited(_vibrador.vibrar(aviso));
      _anotarAviso(
          aviso == AvisoVibracion.semaforoRojo ? 'semaforo:rojo' : 'semaforo:verde',
          semaforo, null, DateTime.now());
      _decir(semaforo);
      return;
    }

    // Si la cámara mira el suelo o el cielo, la guía no ve el camino
    if (guia && _revisaOrientacion && !avisoPeligro && !_escuchando && !_pensando) {
      final orientacion = _orientacion.mensaje(DateTime.now());
      if (orientacion != null) {
        _decir(orientacion);
        return;
      }
    }

    if (!avisoPeligro && !_escuchando && !_pensando) {
      _avanzarBusqueda(detecciones);
    } else if (_escuchando) {
      _pulso.detener();
    }
  }

  /// Anota el aviso en el registro de pruebas (Ajustes → Registro de avisos).
  void _anotarAviso(String clave, String mensaje, Deteccion? d, DateTime hora) {
    _registro.anotar(EntradaAviso(
      hora: hora,
      clave: clave,
      mensaje: mensaje,
      alto: d?.alto,
      centroX: d?.centroX,
      confianza: d?.confianza,
    ));
  }

  /// "Falso aviso": marca el último aviso como equivocado.
  void marcarAvisoFalso() {
    final e = _registro.marcarFalso(DateTime.now());
    _decir(e == null
        ? 'No hay un aviso reciente para anotar. Dilo justo después del aviso.'
        : 'Anotado como aviso falso.');
  }

  /// Lee el color de los semáforos que están al frente (solo en el modo guía).
  /// Si no hay ninguno, cuenta como una foto sin color.
  Future<void> _mirarSemaforos(String ruta, List<Deteccion> detecciones) async {
    final candidatos = semaforosCandidatos(detecciones);
    final recortes = await leerRecortes(ruta, candidatos);
    _semaforo.procesar(recortes.map(leerColorSemaforo).toList());
  }

  /// Devuelve true si dijo un aviso de peligro.
  Future<bool> _revisarPeligros(List<Deteccion> detecciones) async {
    final ahora = DateTime.now();
    final paraRevisar = _modoGuia ? _confirmador.filtrar(detecciones) : detecciones;
    _seguidor.procesar(paraRevisar, ahora, vehiculosYAnimales);
    final alertas = evaluarRiesgos(
      paraRevisar,
      modoGuia: _modoGuia,
      movimiento: _seguidor.movimientoDe,
    );

    // No repetir el mismo aviso seguido (8 s; menos si se acerca, más si está detenido)
    final nuevas = alertas.where((a) {
      final ultima = _ultimasAlertas[a.clave];
      return ultima == null || ahora.difference(ultima) > a.repetirCada;
    }).toList();

    if (nuevas.isNotEmpty) {
      for (final a in nuevas) {
        _ultimasAlertas[a.clave] = ahora;
      }
      _huboAlerta = true;
      if (nuevas.any((a) => a.clave == 'stairs')) _huboEscalera = true;
      _libres = 0;

      // La seguridad va primero: si estaba escuchando, se corta para avisar
      if (_escuchando) {
        _cancelado = true;
        await _comandos.cancelar();
      }
      // Vibra al tiro, antes de la voz: se siente aunque la calle esté ruidosa
      final aviso = avisoMasImportante(nuevas);
      if (aviso != null) unawaited(_vibrador.vibrar(aviso));
      final dichas = nuevas.take(2).toList();
      for (final a in dichas) {
        _anotarAviso(a.clave, a.mensaje, a.deteccion, ahora);
      }
      _decir(dichas.map((a) => a.mensaje).join(' '));
      return true;
    } else if (alertas.isNotEmpty) {
      _libres = 0; // el peligro sigue ahí, pero ya se avisó
    } else {
      _libres++;
      // Con la cámara mirando el suelo, "el frente está libre" sería engañoso
      final veElCamino = !_revisaOrientacion || _orientacion.bienOrientada;
      if (_modoGuia && _huboAlerta && _libres >= 2 && veElCamino) {
        _huboAlerta = false;
        // Perder de vista una escalera no significa que ya no esté: puede haber
        // quedado bajo la cámara, justo a los pies.
        _decir(_huboEscalera
            ? 'Ya no veo la escalera, pero puede estar a tus pies. '
                'Compruébalo con el bastón.'
            : 'El frente está libre de obstáculos conocidos.');
        _huboEscalera = false;
        return true;
      }
    }
    return false;
  }
}
