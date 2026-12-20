import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Contrato del sensor que dice cómo está inclinado el teléfono
/// (para poder probar el asistente sin teléfono).
abstract class SensorInclinacion {
  void iniciar(void Function(double x, double y, double z) alLeer);
  void detener();
}

/// Lee el acelerómetro unas 15 veces por segundo: para saber la inclinación no
/// hace falta más, y gasta menos batería que la detección de caídas.
class SensorInclinacionAcelerometro implements SensorInclinacion {
  StreamSubscription<AccelerometerEvent>? _suscripcion;

  @override
  void iniciar(void Function(double x, double y, double z) alLeer) {
    if (_suscripcion != null) return;
    try {
      _suscripcion = accelerometerEventStream(
        samplingPeriod: SensorInterval.uiInterval,
      ).listen(
        (e) => alLeer(e.x, e.y, e.z),
        onError: (Object e) => debugPrint('Inclinación: $e'),
        cancelOnError: true,
      );
    } catch (e) {
      debugPrint('Sin acelerómetro para la inclinación: $e');
    }
  }

  @override
  void detener() {
    unawaited(_suscripcion?.cancel());
    _suscripcion = null;
  }
}
