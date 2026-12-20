import 'package:flutter_test/flutter_test.dart';
import 'package:lumina/logica/generador_respuestas.dart';
import 'package:lumina/models/deteccion.dart';

Deteccion d(String clase, double x, {double alto = 0.3, double ancho = 0.2}) =>
    Deteccion(clase: clase, confianza: 0.9, centroX: x, alto: alto, ancho: ancho);

void main() {
  group('Plurales', () {
    test('palabras comunes', () {
      expect(pluralDe('silla'), 'sillas');
      expect(pluralDe('celular'), 'celulares');
      expect(pluralDe('lápiz'), 'lápices');
      expect(pluralDe('sofá'), 'sofás');
    });
    test('la tilde se va', () {
      expect(pluralDe('avión'), 'aviones');
      expect(pluralDe('camión'), 'camiones');
      expect(pluralDe('delfín'), 'delfines');
    });
    test('terminadas en s', () {
      expect(pluralDe('bus'), 'buses');
      expect(pluralDe('lavamanos'), 'lavamanos');
    });
    test('nombres de varias palabras', () {
      expect(pluralDe('control remoto'), 'controles remotos');
      expect(pluralDe('silla de ruedas'), 'sillas de ruedas');
      expect(pluralDe('cepillo de dientes'), 'cepillos de dientes');
      expect(pluralDe('corno francés'), 'cornos franceses');
    });
  });

  group('Describir la escena', () {
    test('nada', () {
      expect(describirEscena(const []), 'No detecto objetos conocidos frente a ti.');
    });

    test('un objeto', () {
      expect(describirEscena([d('chair', 0.5)]), 'Frente a ti hay una silla.');
    });

    test('cuenta los repetidos en vez de nombrarlos uno por uno', () {
      final t = describirEscena([
        d('chair', 0.4), d('chair', 0.5), d('chair', 0.6),
      ]);
      expect(t, 'Frente a ti hay tres sillas.');
    });

    test('agrupa por zona: frente primero, después izquierda y derecha', () {
      final t = describirEscena([
        d('person', 0.1, alto: 0.5),
        d('dining table', 0.5, alto: 0.4),
        d('bottle', 0.8, alto: 0.1),
        d('bottle', 0.9, alto: 0.1),
      ]);
      expect(t, 'Frente a ti hay una mesa. A tu izquierda, una persona. '
          'A tu derecha, dos botellas.');
    });

    test('dice "muy cerca" solo de lo que está muy cerca, y una sola vez', () {
      final t = describirEscena([
        d('chair', 0.5, alto: 0.9, ancho: 0.5),
        d('dining table', 0.45, alto: 0.3),
        d('person', 0.1, alto: 0.4),
      ]);
      expect(t, 'Frente a ti hay una silla muy cerca y una mesa. '
          'A tu izquierda, una persona.');
      expect('muy cerca'.allMatches(t).length, 1);
      expect(RegExp(r'(?<!muy) cerca').hasMatch(t), isFalse); // ningún "cerca" suelto
      expect(t, isNot(contains('lejos')));
    });

    test('nunca dice "muy cerca" y "cerca" juntos', () {
      final t = describirEscena([d('chair', 0.5, alto: 0.95)]);
      expect(t, 'Frente a ti hay una silla muy cerca.');
    });

    test('con muchas cosas nombra las más grandes y resume el resto', () {
      final t = describirEscena([
        d('person', 0.5, alto: 0.8, ancho: 0.4),
        d('chair', 0.2, alto: 0.5, ancho: 0.3),
        d('dining table', 0.5, alto: 0.4, ancho: 0.5),
        d('tv', 0.8, alto: 0.3, ancho: 0.3),
        d('couch', 0.8, alto: 0.3, ancho: 0.6),
        d('cup', 0.5, alto: 0.05, ancho: 0.03),
        d('book', 0.2, alto: 0.04, ancho: 0.03),
        d('book', 0.25, alto: 0.04, ancho: 0.03),
      ]);
      expect(t, contains('una persona'));
      expect(t, isNot(contains('taza')));
      expect(t, endsWith('Y otras 3 cosas más.'));
    });

    test('una sola cosa de más', () {
      final t = describirEscena([
        for (final c in ['person', 'chair', 'dining table', 'tv', 'couch'])
          d(c, 0.5, alto: 0.4, ancho: 0.4),
        d('cup', 0.5, alto: 0.05, ancho: 0.03),
      ]);
      expect(t, endsWith('Y una cosa más.'));
    });

    test('lo que ya es plural no se cuenta ("unas llaves")', () {
      final t = describirEscena([
        d('key', 0.5, alto: 0.05), d('key', 0.55, alto: 0.05),
      ]);
      expect(t, 'Frente a ti hay unas llaves.');
    });

    test('más de diez se dice "varios"', () {
      final t = describirEscena([for (var i = 0; i < 12; i++) d('car', 0.5)]);
      expect(t, 'Frente a ti hay varios autos.');
    });

    test('femenino: "dos personas", "varias personas"', () {
      expect(describirEscena([d('person', 0.5), d('person', 0.5)]),
          'Frente a ti hay dos personas.');
      expect(describirEscena([for (var i = 0; i < 11; i++) d('person', 0.5)]),
          'Frente a ti hay varias personas.');
    });

    test('una persona a 3 o 4 metros no está "muy cerca"; a 2 metros sí', () {
      expect(describirEscena([d('person', 0.5, alto: 0.4)]), 'Frente a ti hay una persona.');
      expect(describirEscena([d('person', 0.5, alto: 0.75)]),
          'Frente a ti hay una persona muy cerca.');
    });

    test('sin posición cuenta como al frente', () {
      expect(describirEscena(const [Deteccion(clase: 'chair', confianza: 0.9, alto: 0.3)]),
          'Frente a ti hay una silla.');
    });
  });
}
