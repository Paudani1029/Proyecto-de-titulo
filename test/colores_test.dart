import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/colores.dart';

/// Imagen con un recuadro central de un color y el resto de otro.
ImagenPequena centroYFondo(List<int> centro, List<int> fondo,
    {double lado = 0.4}) {
  const ancho = 50, alto = 50;
  final datos = Uint8List(ancho * alto * 4);
  for (var y = 0; y < alto; y++) {
    for (var x = 0; x < ancho; x++) {
      final enCentro = (x - ancho / 2).abs() < ancho * lado / 2 &&
          (y - alto / 2).abs() < alto * lado / 2;
      final col = enCentro ? centro : fondo;
      final i = (y * ancho + x) * 4;
      datos[i] = col[0];
      datos[i + 1] = col[1];
      datos[i + 2] = col[2];
      datos[i + 3] = 255;
    }
  }
  return ImagenPequena(ancho, alto, datos);
}

void main() {
  group('Nombre de un color', () {
    String nombre(int r, int g, int b) => nombrarColor(r, g, b).nombre;

    test('Colores básicos', () {
      expect(nombre(220, 30, 30), 'rojo');
      expect(nombre(30, 160, 40), 'verde');
      expect(nombre(30, 60, 200), 'azul');
      expect(nombre(240, 220, 30), 'amarillo');
      expect(nombre(240, 140, 20), 'naranjo');
      expect(nombre(130, 40, 170), 'morado');
    });

    test('Blanco, negro y grises', () {
      expect(nombre(250, 250, 250), 'blanco');
      expect(nombre(10, 10, 10), 'negro');
      expect(nombre(128, 128, 128), 'gris');
      expect(nombre(190, 190, 195), 'gris claro');
    });

    test('Variantes claras y oscuras', () {
      expect(nombre(20, 30, 80), 'azul marino');
      expect(nombre(110, 20, 25), 'burdeo');
      expect(nombre(120, 70, 30), 'café');
      expect(nombre(240, 170, 190), 'rosado');
      expect(nombre(140, 200, 240), 'celeste');
      expect(nombre(230, 215, 180), 'beige');
    });
  });

  group('¿De qué color es?', () {
    test('Mira el centro, no el fondo', () {
      final img = centroYFondo([30, 60, 200], [250, 250, 250], lado: 0.6);
      expect(describirColor(img), 'Es azul.');
    });

    test('Dos colores en el centro: los dice los dos', () {
      // Centro mitad rojo, mitad blanco
      final img = centroYFondo([220, 30, 30], [250, 250, 250], lado: 0.28);
      expect(describirColor(img), contains(' con '));
    });

    test('Muy oscuro: no inventa un color', () {
      final img = ImagenPequena.lisa(20, 20, 8, 8, 8);
      expect(describirColor(img), contains('muy oscuro'));
    });

    test('Con poca luz avisa que puede no ser exacto', () {
      final img = ImagenPequena.lisa(20, 20, 20, 40, 110);
      expect(describirColor(img), contains('poca luz'));
    });
  });

  group('¿Está prendida la luz?', () {
    test('Oscuro', () {
      expect(responderLuz(ImagenPequena.lisa(20, 20, 10, 10, 10)),
          contains('apagada'));
    });

    test('Bien iluminado', () {
      expect(responderLuz(ImagenPequena.lisa(20, 20, 170, 160, 150)),
          contains('buena luz'));
    });

    test('Oscuro con una lámpara encendida', () {
      final img = centroYFondo([255, 255, 255], [10, 10, 10], lado: 0.3);
      expect(responderLuz(img), contains('punto de luz'));
    });
  });
}
