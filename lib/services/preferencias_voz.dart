import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logica/velocidad_voz.dart';

/// La velocidad de la voz se guarda EN EL TELÉFONO: depende del motor de voz
/// de cada teléfono, así que no tiene sentido llevarla a otro.
class PreferenciasVoz {
  PreferenciasVoz._();

  static const String _clave = 'voz_nivel';
  static bool _escuchando = false;

  /// Lee lo guardado y empieza a guardar los cambios. Llamar antes de runApp.
  static Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final guardado = prefs.getInt(_clave) ?? nivelVozNormal;
      nivelVoz.value = guardado.clamp(0, nivelesVoz.length - 1);
      if (_escuchando) return;
      _escuchando = true;
      nivelVoz.addListener(() => prefs.setInt(_clave, nivelVoz.value));
    } catch (e) {
      debugPrint('No se pudo cargar la velocidad de la voz: $e');
    }
  }
}
