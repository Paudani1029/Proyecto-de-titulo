import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vibration/vibration.dart';

import '../logica/vibracion_avisos.dart';

/// Preferencia del usuario (la cambia la hoja de Ajustes). Se guarda en el teléfono.
final ValueNotifier<bool> vibracionAvisos = ValueNotifier<bool>(true);

/// Hace vibrar el teléfono con el ritmo de cada aviso.
class VibradorAvisos {
  bool? _hayVibrador;

  Future<void> vibrar(AvisoVibracion aviso) async {
    if (!vibracionAvisos.value) return;
    try {
      _hayVibrador ??= await Vibration.hasVibrator();
      if (_hayVibrador != true) return;
      await Vibration.cancel(); // un aviso nuevo reemplaza al anterior
      await Vibration.vibrate(pattern: patronesVibracion[aviso]!);
    } catch (e) {
      _hayVibrador = false;
      debugPrint('Vibración no disponible: $e');
    }
  }

  static const String _clave = 'vibracion_avisos';
  static bool _escuchando = false;

  /// Lee lo guardado y empieza a guardar los cambios. Llamar antes de runApp.
  static Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      vibracionAvisos.value = prefs.getBool(_clave) ?? true;
      if (_escuchando) return;
      _escuchando = true;
      vibracionAvisos.addListener(
          () => prefs.setBool(_clave, vibracionAvisos.value));
    } catch (e) {
      debugPrint('No se pudo cargar la vibración de avisos: $e');
    }
  }
}
