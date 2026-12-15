import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Si el micrófono se abre al decir "Lumina" o "Lumi".
final ValueNotifier<bool> activarConNombre = ValueNotifier<bool>(true);

/// Se guarda solo en el teléfono.
class PreferenciasActivacion {
  PreferenciasActivacion._();

  static const String _clave = 'activar_con_nombre';
  static bool _escuchando = false;

  /// Lee lo guardado y empieza a guardar los cambios. Llamar antes de runApp.
  static Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      activarConNombre.value = prefs.getBool(_clave) ?? true;
      if (_escuchando) return;
      _escuchando = true;
      activarConNombre.addListener(
        () => prefs.setBool(_clave, activarConNombre.value),
      );
    } catch (e) {
      debugPrint('No se pudo cargar el ajuste de activación por voz: $e');
    }
  }
}

/// Espera a que el usuario diga el nombre de la app.
abstract class PalabraActivacion {
  /// Se llama al oír el nombre, con lo que se dijo después en la misma frase
  /// ("" si solo dijo el nombre). El micrófono ya quedó libre: para seguir
  /// escuchando hay que llamar a [iniciar] otra vez.
  void Function(String orden)? alOir;

  /// Pide el permiso del micrófono si hace falta.
  Future<bool> pedirPermiso();

  Future<void> iniciar();

  /// Termina cuando el micrófono ya está libre.
  Future<void> detener();
}

/// Usa Vosk dentro del teléfono, sin internet (ver PalabraActivacion.kt).
class PalabraActivacionVosk implements PalabraActivacion {
  PalabraActivacionVosk() {
    _canal.setMethodCallHandler(_recibir);
  }

  static const MethodChannel _canal = MethodChannel('lumina/activacion');
  static const int _maxFallas = 5;

  @override
  void Function(String orden)? alOir;

  bool _activa = false;
  int _fallas = 0; // seguidas
  Timer? _reintento;

  @override
  Future<bool> pedirPermiso() async {
    try {
      return await Permission.microphone.request().isGranted;
    } catch (e) {
      debugPrint('Activación: permiso: $e');
      return false;
    }
  }

  @override
  Future<void> iniciar() async {
    if (_activa) return;
    _activa = true;
    await _llamar('iniciar');
  }

  @override
  Future<void> detener() async {
    _reintento?.cancel();
    if (!_activa) return;
    _activa = false;
    await _llamar('detener');
  }

  Future<void> _llamar(String metodo) async {
    try {
      await _canal.invokeMethod<void>(metodo);
    } catch (e) {
      debugPrint('Activación: $metodo: $e');
    }
  }

  Future<void> _recibir(MethodCall llamada) async {
    if (!_activa) return;
    _activa = false;
    if (llamada.method == 'oida') {
      _fallas = 0;
      alOir?.call(llamada.arguments as String? ?? '');
    } else if (llamada.method == 'error' && ++_fallas < _maxFallas) {
      // Otra app puede estar usando el micrófono (una llamada, por ejemplo)
      debugPrint('Activación: ${llamada.arguments}');
      _reintento = Timer(Duration(seconds: 3 * _fallas), iniciar);
    }
  }
}
