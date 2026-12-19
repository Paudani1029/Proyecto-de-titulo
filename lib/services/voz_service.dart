import 'package:flutter_tts/flutter_tts.dart';

import '../logica/velocidad_voz.dart';

class VozService {
  final FlutterTts _tts = FlutterTts();
  bool _inicializado = false;
  double? _tasa; // la velocidad que tiene puesta el motor de voz

  bool _hablando = false;
  DateTime? _fin;
  String _texto = '';

  /// Lo que está diciendo, o lo que acaba de decir. Si no, ''.
  ///
  /// Se incluye lo recién dicho porque el micrófono entrega lo que oyó un poco
  /// después: sirve para que Lumina no se responda a sí misma.
  String get sonando {
    final fin = _fin;
    final reciente = fin != null &&
        DateTime.now().difference(fin) < const Duration(milliseconds: 1200);
    return _hablando || reciente ? _texto : '';
  }

  void _terminoDeHablar() {
    if (_hablando) _fin = DateTime.now();
    _hablando = false;
  }

  Future<void> _inicializar() async {
    if (_inicializado) return;

    try {
      final dynamic idiomas = await _tts.getLanguages;
      // ignore: avoid_print
      print('Idiomas disponibles: $idiomas');

      final dynamic motores = await _tts.getEngines;
      // ignore: avoid_print
      print('Motores de voz disponibles: $motores');
    } catch (e) {
      // ignore: avoid_print
      print('Error al consultar idiomas/motores: $e');
    }

    try {
      final resultadoIdioma = await _tts.setLanguage('es-US');
      // ignore: avoid_print
      print('Resultado setLanguage es-CL: $resultadoIdioma');
    } catch (e) {
      // ignore: avoid_print
      print('Error al configurar idioma es-CL: $e');
    }

    await _ponerVelocidad();
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);

    _tts.setStartHandler(() => _hablando = true);
    _tts.setCompletionHandler(_terminoDeHablar);
    _tts.setCancelHandler(_terminoDeHablar);
    _tts.setErrorHandler((_) => _terminoDeHablar());

    _inicializado = true;
  }

  /// Aplica la velocidad elegida en Ajustes (solo si cambió).
  Future<void> _ponerVelocidad() async {
    final tasa = nivelVozActual.tasa;
    if (tasa == _tasa) return;
    await _tts.setSpeechRate(tasa);
    _tasa = tasa;
  }

  Future<void> hablar(String texto) async {
    await _inicializar();
    await _ponerVelocidad();

    try {
      await _tts.stop();
      _texto = texto;
      _hablando = true;
      final resultado = await _tts.speak(texto);
      // ignore: avoid_print
      print('Resultado de speak("$texto"): $resultado');
    } catch (e) {
      // ignore: avoid_print
      print('Error al hablar: $e');
      _terminoDeHablar();
    }
  }

  Future<void> detener() async {
    await _tts.stop();
    _terminoDeHablar();
  }
}