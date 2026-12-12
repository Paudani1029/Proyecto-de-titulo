import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Nombre del contacto de emergencia ("María"). Vacío si no hay.
final ValueNotifier<String> nombreContactoEmergencia = ValueNotifier<String>('');

/// Teléfono del contacto de emergencia ("+56912345678"). Vacío si no hay.
final ValueNotifier<String> telefonoContactoEmergencia =
    ValueNotifier<String>('');

/// Si Lumina vigila caídas con el acelerómetro.
final ValueNotifier<bool> detectarCaidas = ValueNotifier<bool>(true);

bool get hayContactoEmergencia => telefonoContactoEmergencia.value.isNotEmpty;

/// Se guardan solo EN EL TELÉFONO (no en la nube): son datos personales de un
/// tercero y la emergencia tiene que funcionar aunque no haya internet.
class PreferenciasEmergencia {
  PreferenciasEmergencia._();

  static const String _claveNombre = 'emergencia_nombre';
  static const String _claveTelefono = 'emergencia_telefono';
  static const String _claveCaidas = 'emergencia_caidas';
  static bool _escuchando = false;

  /// Lee lo guardado y empieza a guardar los cambios. Llamar antes de runApp.
  static Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      nombreContactoEmergencia.value = prefs.getString(_claveNombre) ?? '';
      telefonoContactoEmergencia.value = prefs.getString(_claveTelefono) ?? '';
      detectarCaidas.value = prefs.getBool(_claveCaidas) ?? true;

      if (_escuchando) return;
      _escuchando = true;
      nombreContactoEmergencia.addListener(
        () => prefs.setString(_claveNombre, nombreContactoEmergencia.value),
      );
      telefonoContactoEmergencia.addListener(
        () => prefs.setString(_claveTelefono, telefonoContactoEmergencia.value),
      );
      detectarCaidas.addListener(
        () => prefs.setBool(_claveCaidas, detectarCaidas.value),
      );
    } catch (e) {
      debugPrint('No se pudieron cargar los ajustes de emergencia: $e');
    }
  }
}

/// Deja el número listo para marcar: quita espacios y guiones, y acepta los
/// formatos chilenos comunes. Devuelve null si no parece un teléfono.
///
/// "9 1234 5678" -> "+56912345678", "+56 9 1234 5678" -> "+56912345678",
/// "221234567" (fijo) -> "+56221234567".
String? normalizarTelefono(String texto) {
  var t = texto.replaceAll(RegExp(r'[\s\-().]'), '');
  if (t.startsWith('00')) t = '+${t.substring(2)}';
  if (!RegExp(r'^\+?\d{8,15}$').hasMatch(t)) return null;
  if (t.startsWith('+')) return t;
  if (t.startsWith('56') && t.length == 11) return '+$t';
  if (t.length == 9) return '+56$t'; // celular (9...) o fijo con código de área
  if (t.length == 8) return '+569$t'; // celular escrito sin el 9 inicial
  return t;
}
