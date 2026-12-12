import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/detector_caidas.dart';

final DateTime t0 = DateTime(2026, 12, 12, 10);

/// Lecturas simuladas: (milisegundos desde t0, fuerza en m/s²).
/// La fuerza se pone toda en el eje z.
bool simular(DetectorCaidas d, List<(int, double)> lecturas) {
  var detecto = false;
  for (final (ms, f) in lecturas) {
    if (d.procesar(0, 0, f, t0.add(Duration(milliseconds: ms)))) detecto = true;
  }
  return detecto;
}

/// Lecturas cada 20 ms entre [desde] y [hasta] con la misma fuerza.
List<(int, double)> tramo(int desde, int hasta, double fuerza) => [
      for (var ms = desde; ms < hasta; ms += 20) (ms, fuerza),
    ];

void main() {
  const g = DetectorCaidas.gravedad;

  test('Caída libre + golpe + quietud = caída', () {
    final d = DetectorCaidas();
    expect(
      simular(d, [
        ...tramo(0, 500, g), // de pie
        ...tramo(500, 800, 2.0), // cayendo
        ...tramo(800, 860, 35.0), // golpe
        ...tramo(860, 1800, 15.0), // rebote (se ignora)
        ...tramo(1800, 4500, g), // quieto en el suelo
      ]),
      isTrue,
    );
  });

  test('Golpe sin caída libre antes (un golpe al teléfono): no', () {
    final d = DetectorCaidas();
    expect(
      simular(d, [
        ...tramo(0, 500, g),
        ...tramo(500, 560, 35.0),
        ...tramo(560, 4500, g),
      ]),
      isFalse,
    );
  });

  test('Caída libre sin golpe (lo lanzó a la cama suavemente): no', () {
    final d = DetectorCaidas();
    expect(
      simular(d, [
        ...tramo(0, 500, g),
        ...tramo(500, 800, 2.0),
        ...tramo(800, 4500, g + 2),
      ]),
      isFalse,
    );
  });

  test('Golpe muy tarde después de la caída libre: no', () {
    final d = DetectorCaidas();
    expect(
      simular(d, [
        ...tramo(0, 300, 2.0),
        ...tramo(300, 1800, g),
        ...tramo(1800, 1860, 35.0),
        ...tramo(1860, 5500, g),
      ]),
      isFalse,
    );
  });

  test('Después del golpe se mueve mucho (se levantó): no', () {
    final d = DetectorCaidas();
    final movimiento = [
      for (var ms = 1800; ms < 4500; ms += 20) (ms, ms % 40 == 0 ? 3.0 : 18.0),
    ];
    expect(
      simular(d, [
        ...tramo(0, 500, g),
        ...tramo(500, 800, 2.0),
        ...tramo(800, 860, 35.0),
        ...tramo(860, 1800, g),
        ...movimiento,
      ]),
      isFalse,
    );
  });

  test('No avisa dos veces seguidas', () {
    final d = DetectorCaidas();
    List<(int, double)> caida(int inicio) => [
          ...tramo(inicio, inicio + 300, 2.0),
          ...tramo(inicio + 300, inicio + 360, 35.0),
          ...tramo(inicio + 360, inicio + 4000, g),
        ];
    expect(simular(d, caida(0)), isTrue);
    expect(simular(d, caida(5000)), isFalse); // dentro del descanso
    expect(simular(d, caida(40000)), isTrue); // pasado el descanso
  });
}
