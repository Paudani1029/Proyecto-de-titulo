import 'package:flutter_test/flutter_test.dart';
import 'package:lumina/logica/generador_respuestas.dart';
import 'package:lumina/logica/semaforos.dart';
import 'package:lumina/logica/vibracion_avisos.dart';
import 'package:lumina/models/deteccion.dart';

Deteccion det(String clase, {double x = 0.5, double alto = 0.9}) => Deteccion(
      clase: clase,
      confianza: 0.9,
      centroX: x,
      centroY: 0.5,
      alto: alto,
      ancho: 0.5,
    );

void main() {
  group('Patrones', () {
    test('cada aviso tiene un patrón distinto', () {
      final textos =
          patronesVibracion.values.map((p) => p.join(',')).toSet();
      expect(textos.length, AvisoVibracion.values.length);
    });

    test('formato de Android: empieza sin espera y tiene largo par de vibraciones', () {
      for (final p in patronesVibracion.values) {
        expect(p.first, 0);
        expect(p.length.isEven, isTrue); // espera + pares vibra/pausa, termina en vibra
        expect(p.every((ms) => ms >= 0 && ms <= 1000), isTrue);
      }
    });

    test('cantidad de vibraciones de cada aviso', () {
      int vibraciones(AvisoVibracion a) => patronesVibracion[a]!.length ~/ 2;
      expect(vibraciones(AvisoVibracion.escalera), 3);
      expect(vibraciones(AvisoVibracion.vehiculo), 5);
      expect(vibraciones(AvisoVibracion.obstaculo), 2);
      expect(vibraciones(AvisoVibracion.puerta), 1);
      expect(vibraciones(AvisoVibracion.semaforoRojo), 2);
      expect(vibraciones(AvisoVibracion.semaforoVerde), 1);
    });

    test('el rojo se distingue del obstáculo por ser más largo', () {
      final rojo = patronesVibracion[AvisoVibracion.semaforoRojo]![1];
      final obstaculo = patronesVibracion[AvisoVibracion.obstaculo]![1];
      expect(rojo, greaterThanOrEqualTo(obstaculo * 3));
    });
  });

  group('Qué aviso vibra', () {
    AvisoVibracion? de(List<Deteccion> d) =>
        avisoMasImportante(evaluarRiesgos(d, modoGuia: true));

    test('escalera', () => expect(de([det('stairs')]), AvisoVibracion.escalera));
    test('auto cerca', () => expect(de([det('car')]), AvisoVibracion.vehiculo));
    test('perro cerca', () => expect(de([det('dog')]), AvisoVibracion.vehiculo));
    test('puerta', () => expect(de([det('door')]), AvisoVibracion.puerta));
    test('persona muy cerca',
        () => expect(de([det('person')]), AvisoVibracion.obstaculo));
    test('sin peligros, no vibra', () => expect(de([]), isNull));

    test('con escalera y auto juntos, vibra la escalera', () {
      expect(de([det('car', x: 0.3), det('stairs', x: 0.6)]),
          AvisoVibracion.escalera);
    });

    test('con auto y puerta juntos, vibra el auto', () {
      expect(de([det('door'), det('car', x: 0.3)]), AvisoVibracion.vehiculo);
    });
  });

  group('Semáforo', () {
    test('rojo', () {
      expect(avisoDeSemaforo(textoSemaforoRojo), AvisoVibracion.semaforoRojo);
    });
    test('verde y cambio a verde', () {
      expect(avisoDeSemaforo(textoSemaforoVerde), AvisoVibracion.semaforoVerde);
      expect(avisoDeSemaforo(textoSemaforoCambioVerde),
          AvisoVibracion.semaforoVerde);
    });
  });
}
