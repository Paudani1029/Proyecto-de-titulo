import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// Cómo terminó un intento de mandar un SMS o llamar.
enum ResultadoAviso {
  /// Se envió el SMS o se inició la llamada sin que el usuario haga nada.
  hecho,

  /// Faltaba el permiso: se abrió la app de mensajes o de llamadas con todo
  /// listo, y falta tocar "Enviar" o "Llamar".
  abierto,

  /// No se pudo (el teléfono no tiene SIM, iPhone, etc.).
  fallo,
}

/// Lo que Lumina necesita del teléfono más allá de la cámara.
/// Es una interfaz para poder probar la emergencia sin mandar SMS de verdad.
abstract class ServiciosTelefono {
  Future<ResultadoAviso> enviarSms(String numero, String texto);
  Future<ResultadoAviso> llamar(String numero);

  /// Ubicación actual, o null si no hay permiso o GPS.
  Future<({double lat, double lon})?> ubicacion();

  /// Nivel de batería (0 a 100) y si se está cargando.
  Future<({int nivel, bool cargando})?> bateria();
}

/// Implementación real. SMS y llamadas van por un canal nativo de Android
/// (MainActivity.kt); la ubicación, con geolocator.
class ServiciosTelefonoAndroid implements ServiciosTelefono {
  static const MethodChannel _canal = MethodChannel('lumina/telefono');

  @override
  Future<ResultadoAviso> enviarSms(String numero, String texto) =>
      _aviso('enviarSms', {'numero': numero, 'texto': texto});

  @override
  Future<ResultadoAviso> llamar(String numero) =>
      _aviso('llamar', {'numero': numero});

  Future<ResultadoAviso> _aviso(String metodo, Map<String, String> datos) async {
    try {
      final r = await _canal.invokeMethod<String>(metodo, datos);
      return switch (r) {
        'hecho' => ResultadoAviso.hecho,
        'abierto' => ResultadoAviso.abierto,
        _ => ResultadoAviso.fallo,
      };
    } catch (e) {
      // MissingPluginException en iPhone: ahí no está el canal nativo
      debugPrint('$metodo falló: $e');
      return ResultadoAviso.fallo;
    }
  }

  @override
  Future<({double lat, double lon})?> ubicacion() async {
    try {
      final permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied ||
          permiso == LocationPermission.deniedForever) {
        return null; // se pide al guardar el contacto, no en plena emergencia
      }
      Position? p;
      try {
        p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
      } catch (_) {
        // Sin señal de GPS a tiempo: la última conocida sirve igual
        p = await Geolocator.getLastKnownPosition();
      }
      return p == null ? null : (lat: p.latitude, lon: p.longitude);
    } catch (e) {
      debugPrint('Ubicación: $e');
      return null;
    }
  }

  @override
  Future<({int nivel, bool cargando})?> bateria() async {
    try {
      final r = await _canal.invokeMapMethod<String, Object?>('bateria');
      final nivel = r?['nivel'];
      if (nivel is! int || nivel < 0) return null;
      return (nivel: nivel, cargando: r?['cargando'] == true);
    } catch (e) {
      debugPrint('Batería: $e');
      return null;
    }
  }

  /// Pide de una vez los permisos de SMS, llamadas y ubicación. Se llama al
  /// guardar el contacto de emergencia: es mejor preguntar en calma que en
  /// plena emergencia. Devuelve los permisos que el usuario NO dio.
  static Future<List<String>> pedirPermisos() async {
    final faltan = <String>[];
    try {
      final r = await [
        Permission.sms,
        Permission.phone,
        Permission.locationWhenInUse,
      ].request();
      if (r[Permission.sms]?.isGranted != true) faltan.add('mensajes');
      if (r[Permission.phone]?.isGranted != true) faltan.add('llamadas');
      if (r[Permission.locationWhenInUse]?.isGranted != true) {
        faltan.add('ubicación');
      }
    } catch (e) {
      debugPrint('Permisos: $e');
    }
    return faltan;
  }
}
