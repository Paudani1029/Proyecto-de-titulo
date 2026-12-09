import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/datos_en_texto.dart';
import 'package:lumina/logica/guia_lectura.dart';
import 'package:lumina/logica/lector_textos.dart';

final DateTime t0 = DateTime(2026, 12, 9, 10);
DateTime seg(double s) => t0.add(Duration(milliseconds: (s * 1000).round()));

BloqueTexto bloque(
  List<String> lineas, {
  double izquierda = 0.2,
  double arriba = 0.3,
  double derecha = 0.8,
  double? abajo,
}) =>
    BloqueTexto(
      lineas: lineas,
      izquierda: izquierda,
      arriba: arriba,
      derecha: derecha,
      abajo: abajo ?? arriba + 0.06 * lineas.length,
    );

void main() {
  group('Instrucciones de encuadre', () {
    test('Bien encuadrado: ninguna instrucción', () {
      expect(instruccionEncuadre([bloque(['Hola'])]), isNull);
    });

    test('Cortado a un lado: mover hacia ese lado', () {
      expect(instruccionEncuadre([bloque(['Hola'], derecha: 1)]),
          'Mueve el teléfono un poco a la derecha.');
      expect(instruccionEncuadre([bloque(['Hola'], arriba: 0)]),
          'Mueve el teléfono un poco hacia arriba.');
    });

    test('Cortado en dos lados vecinos: las dos direcciones', () {
      expect(instruccionEncuadre([bloque(['Hola'], izquierda: 0, abajo: 1)]),
          'Mueve el teléfono un poco a la izquierda y hacia abajo.');
    });

    test('Cortado en lados opuestos: no cabe, alejar', () {
      expect(instruccionEncuadre([bloque(['Hola'], izquierda: 0, derecha: 1)]),
          'Aleja un poco el teléfono.');
    });

    test('Letra muy chica: acercar', () {
      expect(instruccionEncuadre([bloque(['Hola'], arriba: 0.5, abajo: 0.51)]),
          'Acerca un poco el teléfono.');
    });
  });

  group('Leer todo', () {
    late GuiaLectura guia;
    setUp(() => guia = GuiaLectura(inicio: t0));

    test('Lee después de dos fotos bien encuadradas', () {
      final primera = guia.procesar([bloque(['Paracetamol'])], seg(1));
      expect(primera.terminada, isFalse);
      expect(primera.mensaje, isNull);

      final segunda = guia.procesar([bloque(['Paracetamol'])], seg(2));
      expect(segunda.terminada, isTrue);
      expect(segunda.exito, isTrue);
      expect(segunda.mensaje, 'Dice: Paracetamol.');
    });

    test('Si se mueve entre fotos, vuelve a esperar dos buenas', () {
      guia.procesar([bloque(['Hola'])], seg(1));
      guia.procesar([bloque(['Hola'], derecha: 1)], seg(2));
      expect(guia.procesar([bloque(['Hola'])], seg(3)).terminada, isFalse);
      expect(guia.procesar([bloque(['Hola'])], seg(4)).terminada, isTrue);
    });

    test('Da instrucciones sin repetirlas muy seguido', () {
      final cortado = [bloque(['Hola'], derecha: 1)];
      expect(guia.procesar(cortado, seg(3)).mensaje,
          'Mueve el teléfono un poco a la derecha.');
      expect(guia.procesar(cortado, seg(4)).mensaje, isNull);
      expect(guia.procesar(cortado, seg(8.5)).mensaje,
          'Mueve el teléfono un poco a la derecha.');
    });

    test('Si no logra encuadrar, lee lo que ve', () {
      final cortado = [bloque(['Afiche grande'], izquierda: 0, derecha: 1)];
      guia.procesar(cortado, seg(1));
      final fin = guia.procesar(cortado, seg(16.5));
      expect(fin.terminada, isTrue);
      expect(fin.mensaje, startsWith('No logré que el texto quepa entero.'));
      expect(fin.mensaje, contains('Dice: Afiche grande.'));
    });

    test('Sin texto: pistas y, al final, se rinde', () {
      expect(guia.procesar([], seg(3)).mensaje, isNull);
      expect(guia.procesar([], seg(7.5)).mensaje,
          startsWith('Todavía no veo texto.'));
      final fin = guia.procesar([], seg(31));
      expect(fin.terminada, isTrue);
      expect(fin.exito, isFalse);
    });
  });

  group('Buscar un dato', () {
    test('Vencimiento: responde apenas lo ve, aunque no esté encuadrado', () {
      final guia = GuiaLectura(que: QueLeer.vencimiento, inicio: t0);
      final paso = guia.procesar(
        [bloque(['VENC 12/03/2027'], derecha: 1)],
        seg(1),
      );
      expect(paso.terminada, isTrue);
      expect(paso.mensaje, 'Vence el 12 de marzo de 2027.');
    });

    test('Vencimiento: si ve texto sin fecha, sugiere girar el envase', () {
      final guia = GuiaLectura(que: QueLeer.vencimiento, inicio: t0);
      expect(guia.procesar([bloque(['Leche entera'])], seg(7.5)).mensaje,
          contains('Gira el envase despacio'));
    });

    test('Precio: con letra chica, pide acercarse', () {
      final guia = GuiaLectura(que: QueLeer.precio, inicio: t0);
      expect(
        guia.procesar([bloque(['Arroz'], arriba: 0.5, abajo: 0.51)], seg(7.5))
            .mensaje,
        contains('Acerca un poco el teléfono'),
      );
    });

    test('Si no encuentra el dato, se rinde y ofrece leer todo', () {
      final guia = GuiaLectura(que: QueLeer.precio, inicio: t0);
      final fin = guia.procesar([bloque(['Arroz'])], seg(31));
      expect(fin.terminada, isTrue);
      expect(fin.exito, isFalse);
      expect(fin.mensaje, contains('di: lee esto'));
    });
  });
}
