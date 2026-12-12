import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/hora_fecha.dart';

void main() {
  group('Hora', () {
    test('Como lo diría una persona', () {
      expect(decirHora(DateTime(2026, 1, 1, 15, 20)), 'Son las 3 y 20 de la tarde.');
      expect(decirHora(DateTime(2026, 1, 1, 9, 0)), 'Son las 9 en punto de la mañana.');
      expect(decirHora(DateTime(2026, 1, 1, 13, 30)), 'Es la una y media del día.');
      expect(decirHora(DateTime(2026, 1, 1, 21, 15)), 'Son las 9 y cuarto de la noche.');
      expect(decirHora(DateTime(2026, 1, 1, 0, 5)), 'Son las 12 y 5 de la noche.');
      expect(decirHora(DateTime(2026, 1, 1, 3, 45)), 'Son las 3 y 45 de la madrugada.');
    });
  });

  test('Fecha', () {
    expect(decirFecha(DateTime(2026, 12, 12)), 'Hoy es sábado 12 de diciembre de 2026.');
    expect(decirFecha(DateTime(2027, 3, 1)), 'Hoy es lunes 1 de marzo de 2027.');
  });

  group('Batería', () {
    test('Normal, baja y cargando', () {
      expect(decirBateria(80), 'La batería está al 80 por ciento.');
      expect(decirBateria(10), contains('Carga el teléfono pronto'));
      expect(decirBateria(25), contains('cuando puedas'));
      expect(decirBateria(40, cargando: true), contains('se está cargando'));
      expect(decirBateria(100, cargando: true), contains('terminó de cargar'));
    });

    test('Sin datos', () {
      expect(decirBateria(null), contains('No pude saber'));
    });
  });
}
