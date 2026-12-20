import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina/logica/orientacion_camara.dart';

const g = 9.81;

/// Lectura del acelerómetro con la cámara a [grados] sobre el horizonte
/// (teléfono vertical, solo inclinado hacia adelante o atrás).
(double, double, double) lectura(double grados) {
  final r = grados * math.pi / 180;
  return (0, g * math.cos(r), -g * math.sin(r));
}

/// Alimenta lecturas cada 70 ms (como el sensor) durante [duracion].
DateTime alimentar(VigiaOrientacion v, DateTime t, Duration duracion,
    double Function(DateTime) grados) {
  final fin = t.add(duracion);
  while (t.isBefore(fin)) {
    final (x, y, z) = lectura(grados(t));
    v.procesar(x, y, z, t);
    t = t.add(const Duration(milliseconds: 70));
  }
  return t;
}

void main() {
  group('Ángulo de la cámara', () {
    test('posiciones típicas', () {
      expect(anguloCamara(0, g, 0), closeTo(0, 0.01)); // de pie, mira al frente
      expect(anguloCamara(0, 0, g), closeTo(-90, 0.01)); // boca arriba: mira el suelo
      expect(anguloCamara(0, 0, -g), closeTo(90, 0.01)); // boca abajo: mira el cielo
      expect(anguloCamara(g, 0, 0), closeTo(0, 0.01)); // horizontal, al frente
    });
    test('inclinado hacia abajo 30°', () {
      final (x, y, z) = lectura(-30);
      expect(anguloCamara(x, y, z), closeTo(-30, 0.01));
    });
    test('da lo mismo vertical u horizontal', () {
      final r = -40 * math.pi / 180;
      expect(anguloCamara(g * math.cos(r), 0, -g * math.sin(r)), closeTo(-40, 0.01));
    });
  });

  group('Avisos', () {
    final t0 = DateTime(2026, 1, 1, 12);

    test('bien sostenido: nunca avisa', () {
      final v = VigiaOrientacion();
      var t = t0;
      for (var i = 0; i < 100; i++) {
        t = alimentar(v, t, const Duration(milliseconds: 500), (_) => -20);
        expect(v.mensaje(t), isNull);
      }
      expect(v.bienOrientada, isTrue);
    });

    test('mirando el suelo: avisa después de 2 segundos, no antes', () {
      final v = VigiaOrientacion();
      var t = alimentar(v, t0, const Duration(seconds: 1), (_) => -75);
      expect(v.mensaje(t), isNull);
      t = alimentar(v, t, const Duration(milliseconds: 1500), (_) => -75);
      expect(v.mensaje(t), VigiaOrientacion.textoMuyAbajo);
      expect(v.bienOrientada, isFalse);
    });

    test('mirando el cielo', () {
      final v = VigiaOrientacion();
      final t = alimentar(v, t0, const Duration(seconds: 3), (_) => 50);
      expect(v.mensaje(t), VigiaOrientacion.textoMuyArriba);
    });

    test('no repite el aviso antes de 12 segundos', () {
      final v = VigiaOrientacion();
      var t = alimentar(v, t0, const Duration(seconds: 3), (_) => -75);
      expect(v.mensaje(t), isNotNull);
      t = alimentar(v, t, const Duration(seconds: 5), (_) => -75);
      expect(v.mensaje(t), isNull);
      t = alimentar(v, t, const Duration(seconds: 8), (_) => -75);
      expect(v.mensaje(t), VigiaOrientacion.textoMuyAbajo);
    });

    test('al corregirlo dice "así está bien", una sola vez', () {
      final v = VigiaOrientacion();
      var t = alimentar(v, t0, const Duration(seconds: 3), (_) => -75);
      expect(v.mensaje(t), VigiaOrientacion.textoMuyAbajo);
      t = alimentar(v, t, const Duration(seconds: 3), (_) => -15);
      expect(v.mensaje(t), VigiaOrientacion.textoBien);
      t = alimentar(v, t, const Duration(seconds: 3), (_) => -15);
      expect(v.mensaje(t), isNull);
      expect(v.bienOrientada, isTrue);
    });

    test('sin aviso previo no dice "así está bien"', () {
      final v = VigiaOrientacion();
      final t = alimentar(v, t0, const Duration(seconds: 3), (_) => -10);
      expect(v.mensaje(t), isNull);
    });

    test('el vaivén al caminar no provoca avisos', () {
      final v = VigiaOrientacion();
      // Oscila ±25° alrededor de -25° dos veces por segundo, y con sacudidas
      double paso(DateTime t) {
        final s = t.difference(t0).inMilliseconds / 1000;
        return -25 + 25 * math.sin(2 * math.pi * 2 * s);
      }
      var t = t0;
      for (var i = 0; i < 40; i++) {
        t = alimentar(v, t, const Duration(milliseconds: 500), paso);
        expect(v.mensaje(t), isNull, reason: 'a los ${i / 2} s');
      }
    });

    test('un instante mirando el suelo (menos de 2 s) no avisa', () {
      final v = VigiaOrientacion();
      var t = alimentar(v, t0, const Duration(seconds: 2), (_) => -20);
      t = alimentar(v, t, const Duration(milliseconds: 1200), (_) => -80);
      expect(v.mensaje(t), isNull);
      t = alimentar(v, t, const Duration(seconds: 3), (_) => -20);
      expect(v.mensaje(t), isNull);
    });

    test('en el borde no salta de un estado a otro (histéresis)', () {
      final v = VigiaOrientacion();
      var t = alimentar(v, t0, const Duration(seconds: 3), (_) => -55);
      expect(v.mensaje(t), VigiaOrientacion.textoMuyAbajo);
      // Sube apenas sobre el límite: todavía no cuenta como bien
      t = alimentar(v, t, const Duration(seconds: 3), (_) => -47);
      expect(v.bienOrientada, isFalse);
      expect(v.mensaje(t), isNull);
    });

    test('reiniciar borra todo', () {
      final v = VigiaOrientacion();
      alimentar(v, t0, const Duration(seconds: 3), (_) => -75);
      v.reiniciar();
      expect(v.bienOrientada, isTrue);
      expect(v.angulo, isNull);
    });
  });
}
