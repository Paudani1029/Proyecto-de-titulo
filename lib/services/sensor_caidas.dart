import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../logica/detector_caidas.dart';

/// Escucha el acelerómetro y avisa cuando DetectorCaidas confirma una caída.
/// Solo funciona con la app abierta (no corre en segundo plano).
class SensorCaidas {
  SensorCaidas({required this.alCaer});

  final VoidCallback alCaer;
  final DetectorCaidas _detector = DetectorCaidas();
  StreamSubscription<AccelerometerEvent>? _suscripcion;

  bool get activo => _suscripcion != null;

  void iniciar() {
    if (_suscripcion != null) return;
    try {
      // ~50 lecturas por segundo: el golpe dura muy poco y no se puede perder
      _suscripcion = accelerometerEventStream(
        samplingPeriod: SensorInterval.gameInterval,
      ).listen(
        (e) {
          if (_detector.procesar(e.x, e.y, e.z, DateTime.now())) alCaer();
        },
        onError: (Object e) => debugPrint('Acelerómetro: $e'),
        cancelOnError: true,
      );
    } catch (e) {
      debugPrint('Sin acelerómetro: $e');
    }
  }

  void detener() {
    unawaited(_suscripcion?.cancel());
    _suscripcion = null;
  }
}
