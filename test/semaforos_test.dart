import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/colores.dart';
import 'package:lumina/logica/semaforos.dart';
import 'package:lumina/models/deteccion.dart';

const _rojo = [230, 30, 25];
const _verde = [20, 220, 150]; // los LED verdes tiran a turquesa
const _ambar = [240, 170, 20];

/// Un semáforo peatonal de 20x48: caja oscura con dos luces (arriba y abajo).
/// [arriba] y [abajo] son el color de cada luz encendida, o null si está apagada.
ImagenPequena _semaforo({
  List<int>? arriba,
  List<int>? abajo,
  int ancho = 20,
  int alto = 48,
  bool centroBlanco = false,
}) {
  final d = Uint8List(ancho * alto * 4);
  for (var y = 0; y < alto; y++) {
    for (var x = 0; x < ancho; x++) {
      final i = (y * ancho + x) * 4;
      var c = [35, 35, 38]; // carcasa
      final cx = ancho / 2;
      for (final (color, cy) in [(arriba, alto * 0.27), (abajo, alto * 0.73)]) {
        final dx = x + 0.5 - cx, dy = y + 0.5 - cy;
        final r2 = dx * dx + dy * dy;
        final radio = ancho * 0.35;
        if (r2 <= radio * radio) {
          if (color == null) {
            c = [55, 50, 50]; // luz apagada
          } else if (centroBlanco && r2 <= radio * radio * 0.3) {
            c = [255, 250, 245]; // la cámara satura el centro del LED
          } else {
            c = color;
          }
        }
      }
      d[i] = c[0];
      d[i + 1] = c[1];
      d[i + 2] = c[2];
      d[i + 3] = 255;
    }
  }
  return ImagenPequena(ancho, alto, d);
}

Deteccion _luz({double x = 0.5, double alto = 0.08, String clase = 'traffic light'}) =>
    Deteccion(
      clase: clase,
      confianza: 0.8,
      centroX: x,
      centroY: 0.3,
      alto: alto,
      ancho: alto / 2.5,
    );

void main() {
  group('Color del recorte', () {
    test('rojo arriba = rojo', () {
      expect(leerColorSemaforo(_semaforo(arriba: _rojo)), ColorSemaforo.rojo);
    });

    test('verde abajo = verde', () {
      expect(leerColorSemaforo(_semaforo(abajo: _verde)), ColorSemaforo.verde);
    });

    test('LED con el centro blanco: se usa el borde de color', () {
      expect(
        leerColorSemaforo(_semaforo(arriba: _rojo, centroBlanco: true)),
        ColorSemaforo.rojo,
      );
      expect(
        leerColorSemaforo(_semaforo(abajo: _verde, centroBlanco: true)),
        ColorSemaforo.verde,
      );
    });

    test('luz en el lugar equivocado: no se cree', () {
      expect(leerColorSemaforo(_semaforo(abajo: _rojo)), ColorSemaforo.dudoso);
      expect(leerColorSemaforo(_semaforo(arriba: _verde)), ColorSemaforo.dudoso);
    });

    test('las dos encendidas, ámbar o apagado: dudoso', () {
      expect(leerColorSemaforo(_semaforo(arriba: _rojo, abajo: _verde)),
          ColorSemaforo.dudoso);
      expect(leerColorSemaforo(_semaforo(arriba: _ambar)), ColorSemaforo.dudoso);
      expect(leerColorSemaforo(_semaforo()), ColorSemaforo.dudoso);
    });

    test('un semáforo horizontal no exige posición', () {
      final img = ImagenPequena.lisa(30, 12, 230, 30, 25);
      expect(leerColorSemaforo(img), ColorSemaforo.rojo);
    });

    test('el LED rojo que la cámara ve naranja cuenta como rojo', () {
      expect(leerColorSemaforo(_semaforo(arriba: [255, 120, 20])), ColorSemaforo.rojo);
    });

    test('una carcasa pintada de naranja o crema no es una luz roja', () {
      expect(leerColorSemaforo(ImagenPequena.lisa(20, 48, 215, 130, 50)),
          ColorSemaforo.dudoso);
      expect(leerColorSemaforo(ImagenPequena.lisa(20, 48, 225, 190, 120)),
          ColorSemaforo.dudoso);
    });

    test('recorte vacío: dudoso', () {
      expect(leerColorSemaforo(ImagenPequena(0, 0, Uint8List(0))),
          ColorSemaforo.dudoso);
    });
  });

  group('Qué semáforos se miran', () {
    test('solo semáforos al frente y no diminutos, los más grandes primero', () {
      final grande = _luz(alto: 0.2);
      final chico = _luz(alto: 0.05);
      final c = semaforosCandidatos([
        chico,
        _luz(x: 0.05), // al costado: puede ser de otra calle
        _luz(alto: 0.01), // muy lejos
        _luz(clase: 'street lights'),
        grande,
      ]);
      expect(c, [grande, chico]);
    });

    test('dos semáforos que se contradicen: dudoso', () {
      expect(colorDeLaFoto([ColorSemaforo.rojo, ColorSemaforo.verde]),
          ColorSemaforo.dudoso);
      expect(colorDeLaFoto([ColorSemaforo.rojo, ColorSemaforo.dudoso]),
          ColorSemaforo.rojo);
      expect(colorDeLaFoto([]), ColorSemaforo.dudoso);
    });
  });

  group('Cuándo hablar', () {
    const r = [ColorSemaforo.rojo];
    const v = [ColorSemaforo.verde];
    const nada = <ColorSemaforo>[];

    test('necesita el mismo color en 3 fotos seguidas', () {
      final s = VigiaSemaforo();
      s.procesar(r);
      s.procesar(r);
      expect(s.mensaje, isNull);
      s.procesar(r);
      expect(s.mensaje, textoSemaforoRojo);
    });

    test('una foto dudosa en medio reinicia la cuenta', () {
      final s = VigiaSemaforo();
      s.procesar(v);
      s.procesar(v);
      s.procesar(nada);
      s.procesar(v);
      s.procesar(v);
      expect(s.mensaje, isNull);
      s.procesar(v);
      expect(s.mensaje, textoSemaforoVerde);
    });

    test('no repite lo ya dicho y avisa el cambio a verde', () {
      final s = VigiaSemaforo();
      for (var i = 0; i < 3; i++) {
        s.procesar(r);
      }
      s.dicho();
      s.procesar(r);
      expect(s.mensaje, isNull);
      for (var i = 0; i < 3; i++) {
        s.procesar(v);
      }
      expect(s.mensaje, textoSemaforoCambioVerde);
      s.dicho();
      for (var i = 0; i < 3; i++) {
        s.procesar(r);
      }
      expect(s.mensaje, textoSemaforoRojo);
    });

    test('si no se pudo decir, queda pendiente', () {
      final s = VigiaSemaforo();
      for (var i = 0; i < 3; i++) {
        s.procesar(r);
      }
      expect(s.mensaje, textoSemaforoRojo);
      s.procesar(r);
      expect(s.mensaje, textoSemaforoRojo);
    });

    test('tras perderlo de vista un rato, vuelve a avisar', () {
      final s = VigiaSemaforo();
      for (var i = 0; i < 3; i++) {
        s.procesar(r);
      }
      s.dicho();
      for (var i = 0; i < VigiaSemaforo.fotosParaOlvidar; i++) {
        s.procesar(nada);
      }
      for (var i = 0; i < 3; i++) {
        s.procesar(r);
      }
      expect(s.mensaje, textoSemaforoRojo);
    });

    test('nunca dice "puedes cruzar" y el verde siempre pide escuchar el tráfico', () {
      for (final t in [textoSemaforoRojo, textoSemaforoVerde, textoSemaforoCambioVerde]) {
        expect(t.toLowerCase(), isNot(contains('puedes cruzar')));
      }
      expect(textoSemaforoVerde, contains('escucha el tráfico'));
      expect(textoSemaforoCambioVerde, contains('escucha el tráfico'));
    });
  });
}
