import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/generador_respuestas.dart';
import 'package:lumina/logica/guia_busqueda.dart';
import 'package:lumina/logica/puertas_y_escaleras.dart';
import 'package:lumina/models/deteccion.dart';
import 'package:lumina/services/detector_onnx.dart';

Deteccion _d(String clase, {double x = 0.5, double alto = 0.5, double ancho = 0.3}) =>
    Deteccion(clase: clase, confianza: 0.8, centroX: x, alto: alto, ancho: ancho);

List<String> _avisos(List<Deteccion> d, {bool guia = true}) =>
    evaluarRiesgos(d, modoGuia: guia).map((a) => a.mensaje).toList();

void main() {
  group('Modo guía', () {
    test('la escalera avisa con urgencia y pide detenerse', () {
      final a = evaluarRiesgos([_d('stairs')], modoGuia: true).single;
      expect(a.urgente, isTrue);
      expect(a.mensaje, startsWith('Cuidado, hay una escalera frente a ti.'));
      expect(a.mensaje, contains('detente'));
    });

    test('una escalera que baja se ve baja y ancha: igual avisa', () {
      expect(_avisos([_d('stairs', alto: 0.12, ancho: 0.6)]), hasLength(1));
    });

    test('una escalera lejana no avisa', () {
      expect(_avisos([_d('stairs', alto: 0.12, ancho: 0.15)]), isEmpty);
    });

    test('la puerta avisa sin urgencia, solo adelante y cerca', () {
      final a = evaluarRiesgos([_d('door', alto: 0.6)], modoGuia: true).single;
      expect(a.urgente, isFalse);
      expect(a.mensaje, 'Hay una puerta frente a ti.');
      expect(_avisos([_d('door', alto: 0.3)]), isEmpty);
      expect(_avisos([_d('door', alto: 0.6, x: 0.1)]), isEmpty);
    });

    test('la escalera se dice antes que la puerta', () {
      final a = _avisos([_d('door', alto: 0.9), _d('stairs')]);
      expect(a.first, contains('escalera'));
      expect(a, hasLength(2));
    });

    test('fuera del modo guía no avisa', () {
      expect(_avisos([_d('door', alto: 0.9), _d('stairs')], guia: false), isEmpty);
    });
  });

  group('Confirmación en dos fotos', () {
    test('una sola foto no basta, dos de tres sí', () {
      final c = ConfirmadorPuertasEscaleras();
      expect(c.filtrar([_d('stairs')]), isEmpty);
      expect(c.filtrar([]), isEmpty);
      expect(c.filtrar([_d('stairs')]), hasLength(1));
    });

    test('se olvida de las fotos viejas y al reiniciar', () {
      final c = ConfirmadorPuertasEscaleras();
      c.filtrar([_d('door')]);
      c.filtrar([]);
      c.filtrar([]);
      expect(c.filtrar([_d('door')]), isEmpty);
      c.reiniciar();
      expect(c.filtrar([_d('door')]), isEmpty);
    });

    test('los autos no esperan', () {
      expect(ConfirmadorPuertasEscaleras().filtrar([_d('car')]), hasLength(1));
    });
  });

  group('Búsqueda', () {
    final t0 = DateTime(2026);

    test('una puerta a varios metros no dice "extiende la mano"', () {
      final g = GuiaBusqueda(clase: 'door', inicio: t0);
      final p = g.procesar([_d('door', alto: 0.4)], t0);
      expect(p.mensaje, isNot(contains('Extiende la mano')));
      g.procesar([_d('door', alto: 0.4)], t0);
      expect(g.encontrado, isFalse);
    });

    test('al llegar a la escalera pide usar el bastón, no estirar la mano', () {
      final g = GuiaBusqueda(clase: 'stairs', inicio: t0);
      final uno = g.procesar([_d('stairs', alto: 0.8)], t0);
      expect(uno.mensaje, contains('Detente'));
      final dos = g.procesar([_d('stairs', alto: 0.8)], t0);
      expect(dos.terminada, isTrue);
      expect(dos.mensaje, contains('bastón'));
      expect(dos.mensaje, isNot(contains('mano')));
    });

    test('una botella sigue igual que antes', () {
      final g = GuiaBusqueda(clase: 'bottle', inicio: t0);
      expect(g.procesar([_d('bottle', alto: 0.4)], t0).mensaje,
          contains('Extiende la mano'));
    });
  });

  test('describir: una puerta que ocupa un tercio de la foto no está "muy cerca"', () {
    expect(describirEscena([_d('door', alto: 0.4)]), isNot(contains('muy cerca')));
    expect(describirEscena([_d('door', alto: 0.9)]), contains('muy cerca'));
  });

  test('el modelo entrega escalera y puerta en los índices 365 y 366', () {
    const m = ModeloDeteccion.dfineSObj365;
    expect(m.clases.length, 367);
    expect(m.clases[365], 'stairs');
    expect(m.clases[366], 'door');
    expect(m.umbralDe('stairs'), 0.7);
    expect(m.umbralDe('door'), 0.7);
    expect(m.umbralDe('person'), m.umbral);
  });
}
