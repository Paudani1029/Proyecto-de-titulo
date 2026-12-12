import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdatos;
import 'package:timezone/timezone.dart' as tz;

import '../logica/medicamentos.dart';

/// Remedios guardados, ordenados por nombre. La pantalla y el asistente lo escuchan.
final ValueNotifier<List<Medicamento>> medicamentos =
    ValueNotifier<List<Medicamento>>(const []);

/// Guarda los remedios EN EL TELÉFONO (son datos de salud: no salen de aquí)
/// y programa una notificación diaria por cada hora de toma. Las
/// notificaciones suenan aunque la app esté cerrada o el teléfono se reinicie.
class RecordatoriosService {
  RecordatoriosService._();

  static const String _clave = 'medicamentos';
  static const String _canal = 'recordatorios_remedios';
  static final FlutterLocalNotificationsPlugin _notificaciones =
      FlutterLocalNotificationsPlugin();
  static bool _listo = false;

  /// Lee los remedios guardados y prepara las notificaciones. Llamar antes de runApp.
  static Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final texto = prefs.getString(_clave);
      if (texto != null) {
        final lista = jsonDecode(texto);
        if (lista is List) {
          medicamentos.value = [
            for (final j in lista) ?Medicamento.fromJson(j),
          ];
        }
      }
    } catch (e) {
      debugPrint('No se pudieron leer los remedios: $e');
    }

    try {
      tzdatos.initializeTimeZones();
      // La hora local del teléfono (en Chile cambia con el horario de verano)
      final zona = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zona.identifier));

      await _notificaciones.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _listo = true;
    } catch (e) {
      debugPrint('No se pudieron preparar las notificaciones: $e');
    }
  }

  /// Agrega un remedio (o reemplaza las horas de uno con el mismo nombre).
  static Future<Medicamento> agregar(String nombre, List<HoraToma> horas) async {
    final existente = medicamentos.value.where(
      (m) => m.nombre.toLowerCase() == nombre.toLowerCase(),
    );
    final med = Medicamento(
      id: existente.isNotEmpty
          ? existente.first.id
          : DateTime.now().microsecondsSinceEpoch.toString(),
      nombre: nombre,
      horas: ({...horas}.toList())..sort(),
    );
    medicamentos.value = [
      for (final m in medicamentos.value)
        if (m.id != med.id) m,
      med,
    ]..sort((a, b) => a.nombre.compareTo(b.nombre));
    await _guardar();
    return med;
  }

  static Future<void> borrar(String id) async {
    medicamentos.value = [
      for (final m in medicamentos.value)
        if (m.id != id) m,
    ];
    await _guardar();
  }

  static Future<void> _guardar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _clave,
        jsonEncode([for (final m in medicamentos.value) m.toJson()]),
      );
    } catch (e) {
      debugPrint('No se pudieron guardar los remedios: $e');
    }
    await programar();
  }

  /// Pide permiso para mostrar notificaciones (Android 13+). Se llama al
  /// guardar el primer remedio. Devuelve false si el usuario no lo dio.
  static Future<bool> pedirPermiso() async {
    if (!_listo) return false;
    try {
      final android = _notificaciones.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? true;
    } catch (_) {
      return false;
    }
  }

  /// true si Android deja avisar a la hora EXACTA. Si no, el aviso puede
  /// atrasarse algunos minutos cuando el teléfono está en reposo.
  static Future<bool> horarioExacto() async {
    if (!_listo) return false;
    try {
      final android = _notificaciones.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.canScheduleExactNotifications() ?? true;
    } catch (_) {
      return false;
    }
  }

  /// Abre la pantalla de Android para permitir alarmas exactas.
  static Future<void> pedirHorarioExacto() async {
    try {
      final android = _notificaciones.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestExactAlarmsPermission();
      await programar();
    } catch (_) {}
  }

  /// Borra todas las notificaciones programadas y las vuelve a crear.
  static Future<void> programar() async {
    if (!_listo) return;
    try {
      await _notificaciones.cancelAll();
      final exacto = await horarioExacto();
      const detalles = NotificationDetails(
        android: AndroidNotificationDetails(
          _canal,
          'Recordatorios de remedios',
          channelDescription: 'Avisa cuándo tomar cada remedio.',
          importance: Importance.max,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
        ),
        iOS: DarwinNotificationDetails(presentSound: true),
      );

      var id = 1;
      final ahora = tz.TZDateTime.now(tz.local);
      for (final m in medicamentos.value) {
        for (final h in m.horas) {
          var cuando = tz.TZDateTime(
              tz.local, ahora.year, ahora.month, ahora.day, h.hora, h.minuto);
          if (!cuando.isAfter(ahora)) cuando = cuando.add(const Duration(days: 1));
          await _notificaciones.zonedSchedule(
            id: id++,
            title: 'Hora de tu remedio',
            body: 'Toma ${m.nombre}.',
            scheduledDate: cuando,
            notificationDetails: detalles,
            androidScheduleMode: exacto
                ? AndroidScheduleMode.exactAllowWhileIdle
                : AndroidScheduleMode.inexactAllowWhileIdle,
            matchDateTimeComponents: DateTimeComponents.time, // todos los días
          );
        }
      }
    } catch (e) {
      debugPrint('No se pudieron programar los recordatorios: $e');
    }
  }
}

/// Remedios que tocan a esta hora (para que Lumina lo diga en voz alta si la
/// app está abierta).
List<Medicamento> remediosDeAhora(List<Medicamento> lista, DateTime ahora) => [
      for (final m in lista)
        if (m.horas.any((h) => h.hora == ahora.hour && h.minuto == ahora.minute))
          m,
    ];
