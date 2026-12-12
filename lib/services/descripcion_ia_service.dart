import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Si el usuario aceptó usar la descripción con IA (manda la foto a internet).
/// Desactivada por defecto, por privacidad.
final ValueNotifier<bool> usarDescripcionIa = ValueNotifier<bool>(false);

/// Por qué no se pudo describir con IA (para decirle algo útil al usuario).
enum FalloIa { sinSesion, sinInternet, ocupado, rechazada, otro }

class ErrorIa implements Exception {
  const ErrorIa(this.motivo);
  final FalloIa motivo;

  @override
  String toString() => 'ErrorIa($motivo)';
}

/// Describe una foto con IA. Es una interfaz para poder probar el asistente
/// sin internet.
abstract class DescripcionIa {
  /// Devuelve el texto para decir en voz alta. Lanza [ErrorIa] si falla.
  Future<String> describir(String rutaJpeg, {String? pregunta});
}

/// Manda la foto a la función "describir-escena" de Supabase, que llama a
/// Claude con la clave guardada en el servidor (supabase/functions/).
class DescripcionIaSupabase implements DescripcionIa {
  static const Duration _espera = Duration(seconds: 25);

  @override
  Future<String> describir(String rutaJpeg, {String? pregunta}) async {
    final SupabaseClient cliente;
    try {
      cliente = Supabase.instance.client;
    } catch (_) {
      throw const ErrorIa(FalloIa.otro);
    }
    if (cliente.auth.currentSession == null) {
      throw const ErrorIa(FalloIa.sinSesion);
    }

    final bytes = await File(rutaJpeg).readAsBytes();
    try {
      final r = await cliente.functions.invoke(
        'describir-escena',
        body: {
          'imagen': base64Encode(bytes),
          'pregunta': ?pregunta,
        },
      ).timeout(_espera);
      final datos = r.data;
      final texto = datos is Map ? datos['descripcion'] : null;
      if (texto is String && texto.trim().isNotEmpty) return texto.trim();
      throw const ErrorIa(FalloIa.otro);
    } on FunctionException catch (e) {
      debugPrint('describir-escena ${e.status}: ${e.details}');
      throw ErrorIa(switch (e.status) {
        401 => FalloIa.sinSesion,
        429 => FalloIa.ocupado,
        422 => FalloIa.rechazada,
        _ => FalloIa.otro,
      });
    } on TimeoutException {
      throw const ErrorIa(FalloIa.sinInternet);
    } on ErrorIa {
      rethrow;
    } catch (e) {
      // Sin internet (o conectado a la red propia de Lumina Cam, que no tiene)
      debugPrint('describir-escena: $e');
      throw const ErrorIa(FalloIa.sinInternet);
    }
  }
}

/// Qué decir cuando la IA falla. Después se agrega la descripción local.
String mensajeFalloIa(FalloIa motivo) => switch (motivo) {
      FalloIa.sinSesion =>
        'Para la descripción detallada tienes que iniciar sesión.',
      FalloIa.sinInternet =>
        'No pude conectarme a internet para la descripción detallada.',
      FalloIa.ocupado =>
        'El servicio de descripción está ocupado. Inténtalo en un momento.',
      FalloIa.rechazada => 'No pude describir esta imagen con detalle.',
      FalloIa.otro => 'La descripción detallada falló.',
    };

class PreferenciasIa {
  PreferenciasIa._();

  static const String _clave = 'ia_descripcion';
  static bool _escuchando = false;

  /// Se guarda solo en el teléfono. Llamar antes de runApp.
  static Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      usarDescripcionIa.value = prefs.getBool(_clave) ?? false;
      if (_escuchando) return;
      _escuchando = true;
      usarDescripcionIa.addListener(
        () => prefs.setBool(_clave, usarDescripcionIa.value),
      );
    } catch (e) {
      debugPrint('No se pudo cargar el ajuste de IA: $e');
    }
  }
}
