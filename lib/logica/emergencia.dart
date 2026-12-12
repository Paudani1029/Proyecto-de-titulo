import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/servicios_telefono.dart';

enum EstadoEmergencia {
  /// Nada pasa.
  inactiva,

  /// Contando hacia atrás: todavía se puede cancelar.
  cuentaRegresiva,

  /// Mandando el SMS y llamando.
  avisando,
}

/// Pide ayuda al contacto de emergencia: SMS con la ubicación y llamada.
///
/// Siempre hay una cuenta regresiva antes de avisar, para que un toque sin
/// querer o una caída falsa (el teléfono se cayó solo) se puedan cancelar.
class Emergencia extends ChangeNotifier {
  Emergencia({
    required ServiciosTelefono telefono,
    required void Function(String) decir,
    required String Function() nombreContacto,
    required String Function() telefonoContacto,
  })  : _telefono = telefono, // ignore: prefer_initializing_formals
        _decir = decir, // ignore: prefer_initializing_formals
        _nombre = nombreContacto,
        _numero = telefonoContacto;

  final ServiciosTelefono _telefono;
  final void Function(String) _decir;
  final String Function() _nombre;
  final String Function() _numero;

  /// Pausa entre el SMS y la llamada, para que alcance a oírse el mensaje
  /// antes de que la app de llamadas tape la pantalla.
  @visibleForTesting
  static Duration pausaAntesDeLlamar = const Duration(seconds: 4);

  EstadoEmergencia _estado = EstadoEmergencia.inactiva;
  int _segundos = 0;
  String _motivo = '';
  Timer? _reloj;

  EstadoEmergencia get estado => _estado;
  bool get activa => _estado != EstadoEmergencia.inactiva;

  /// Segundos que faltan para avisar (durante la cuenta regresiva).
  int get segundosRestantes => _segundos;

  /// Por qué se activó ("pidió ayuda", "posible caída"); se muestra en pantalla.
  String get motivo => _motivo;

  String get nombreContacto {
    final n = _nombre().trim();
    return n.isEmpty ? 'tu contacto de emergencia' : n;
  }

  /// Empieza la cuenta regresiva. [mensajeInicial] reemplaza el aviso hablado
  /// por defecto (la detección de caídas pregunta "¿estás bien?").
  void pedirAyuda({
    String motivo = 'pidió ayuda',
    int segundos = 10,
    String? mensajeInicial,
  }) {
    if (activa) return;
    if (_numero().trim().isEmpty) {
      _decir('No tienes un contacto de emergencia. Agrégalo en Ajustes. '
          'Si es urgente, llama al 131 para una ambulancia o al 133 para '
          'Carabineros.');
      return;
    }

    _motivo = motivo;
    _segundos = segundos;
    _estado = EstadoEmergencia.cuentaRegresiva;
    notifyListeners();
    _decir(mensajeInicial ??
        'Voy a avisar a $nombreContacto en $segundos segundos. '
            'Si estás bien, toca Cancelar o di: cancelar.');

    _reloj = Timer.periodic(const Duration(seconds: 1), (_) => _tic());
  }

  void _tic() {
    if (_estado != EstadoEmergencia.cuentaRegresiva) return;
    _segundos--;
    if (_segundos <= 0) {
      _reloj?.cancel();
      unawaited(_avisar());
      return;
    }
    // En esperas largas (caídas) se recuerda cuánto falta
    if (_segundos == 10 && _haceFaltaRecordar) {
      _decir('Aviso a $nombreContacto en 10 segundos.');
    }
    notifyListeners();
  }

  bool get _haceFaltaRecordar => _motivo != 'pidió ayuda';

  /// "Cancelar" / "Estoy bien". Devuelve true si había algo que cancelar.
  bool cancelar() {
    if (_estado != EstadoEmergencia.cuentaRegresiva) return false;
    _reloj?.cancel();
    _estado = EstadoEmergencia.inactiva;
    notifyListeners();
    _decir('Cancelado. No avisé a nadie.');
    return true;
  }

  /// Avisa sin esperar (botón "Avisar ahora").
  void avisarYa() {
    if (_estado != EstadoEmergencia.cuentaRegresiva) return;
    _reloj?.cancel();
    unawaited(_avisar());
  }

  Future<void> _avisar() async {
    _estado = EstadoEmergencia.avisando;
    _segundos = 0;
    notifyListeners();
    final nombre = nombreContacto;
    final numero = _numero().trim();
    _decir('Avisando a $nombre.');

    final donde = await _telefono.ubicacion();
    final ubicacion = donde == null
        ? 'No pude obtener mi ubicación.'
        : 'Mi ubicación: https://maps.google.com/?q='
            '${donde.lat.toStringAsFixed(6)},${donde.lon.toStringAsFixed(6)}';
    final texto = 'Lumina: necesito ayuda ($_motivo). $ubicacion';

    final sms = await _telefono.enviarSms(numero, texto);

    final String resultado;
    switch (sms) {
      case ResultadoAviso.hecho:
        resultado = donde == null
            ? 'Le mandé un mensaje a $nombre, pero sin tu ubicación. '
            : 'Le mandé un mensaje a $nombre con tu ubicación. ';
      case ResultadoAviso.abierto:
        resultado = 'Abrí el mensaje para $nombre con tu ubicación. '
            'Toca Enviar, abajo a la derecha.';
      case ResultadoAviso.fallo:
        resultado = 'No pude mandar el mensaje. ';
    }
    // Si se abrió la app de mensajes, primero hay que enviarlo: no se llama
    if (sms == ResultadoAviso.abierto) {
      _decir(resultado.trim());
    } else {
      _decir('${resultado}Ahora llamo a $nombre.');
      await Future<void>.delayed(pausaAntesDeLlamar);
      final llamada = await _telefono.llamar(numero);
      if (llamada == ResultadoAviso.fallo) {
        _decir('No pude llamar a $nombre. Si es urgente, pide a alguien '
            'cerca que llame al 131.');
      }
    }

    _estado = EstadoEmergencia.inactiva;
    notifyListeners();
  }

  @override
  void dispose() {
    _reloj?.cancel();
    super.dispose();
  }
}
