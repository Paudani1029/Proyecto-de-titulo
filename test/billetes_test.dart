import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/billetes.dart';
import 'package:lumina/logica/datos_en_texto.dart';
import 'package:lumina/logica/guia_lectura.dart';
import 'package:lumina/logica/lector_textos.dart';

BloqueTexto b(List<String> lineas) => BloqueTexto(
      lineas: lineas,
      izquierda: 0.2,
      arriba: 0.3,
      derecha: 0.8,
      abajo: 0.3 + 0.06 * lineas.length,
    );

void main() {
  group('Buscar el billete en el texto', () {
    test('En palabras', () {
      expect(buscarBillete(['BANCO CENTRAL DE CHILE', 'DIEZ MIL PESOS'])?.valor, 10000);
      expect(buscarBillete(['Veinte mil pesos'])?.valor, 20000);
      expect(buscarBillete(['MIL PESOS'])?.valor, 1000);
      expect(buscarBillete(['DOS MIL PESOS'])?.valor, 2000);
      expect(buscarBillete(['DOS MIL PESOS'])!.porPalabras, isTrue);
    });

    test('"DOS MIL PESOS" no cuenta también como "MIL PESOS"', () {
      expect(buscarBillete(['DOS MIL PESOS', 'DOS MIL PESOS'])?.valor, 2000);
    });

    test('En números, con o sin punto', () {
      expect(buscarBillete(['5000'])?.valor, 5000);
      expect(buscarBillete(['\$10.000'])?.valor, 10000);
      expect(buscarBillete(['20 000'])?.valor, 20000);
      expect(buscarBillete(['5000'])!.porPalabras, isFalse);
    });

    test('20000 no se confunde con 2000, ni 10000 con 1000', () {
      expect(buscarBillete(['20000'])?.valor, 20000);
      expect(buscarBillete(['10000'])?.valor, 10000);
    });

    test('Corrige la O que el lector confunde con cero', () {
      expect(buscarBillete(['10OOO'])?.valor, 10000);
    });

    test('Otros números no son billetes', () {
      expect(buscarBillete(['AB12345678', 'SERIE 2010']), isNull);
      expect(buscarBillete(['3000']), isNull);
    });

    test('Dos billetes distintos empatados: no responde', () {
      expect(buscarBillete(['MIL PESOS', 'CINCO MIL']), isNull);
    });
  });

  group('Reconocedor', () {
    test('Con palabras responde a la primera', () {
      final r = ReconocedorBillete();
      expect(r.procesar([b(['CINCO MIL PESOS'])]), 'Es un billete de 5 mil pesos.');
    });

    test('Solo con números espera dos fotos que coincidan', () {
      final r = ReconocedorBillete();
      expect(r.procesar([b(['1000'])]), isNull);
      expect(r.procesar([b(['1000'])]), 'Es un billete de mil pesos.');
    });

    test('Si las dos fotos no coinciden, sigue mirando', () {
      final r = ReconocedorBillete();
      expect(r.procesar([b(['1000'])]), isNull);
      expect(r.procesar([b(['10000'])]), isNull);
    });
  });

  group('Guía para billetes', () {
    final t0 = DateTime(2026, 12, 12, 10);

    test('Mensaje inicial y respuesta', () {
      final g = GuiaLectura(que: QueLeer.billete, inicio: t0);
      expect(g.mensajeInicial, contains('billete'));
      final paso = g.procesar([b(['VEINTE MIL PESOS'])], t0.add(const Duration(seconds: 1)));
      expect(paso.terminada, isTrue);
      expect(paso.exito, isTrue);
      expect(paso.mensaje, 'Es un billete de 20 mil pesos.');
    });

    test('Se rinde con un consejo', () {
      final g = GuiaLectura(que: QueLeer.billete, inicio: t0);
      final paso = g.procesar([b(['HOLA MUNDO'])], t0.add(const Duration(seconds: 31)));
      expect(paso.terminada, isTrue);
      expect(paso.mensaje, contains('No reconocí el billete'));
    });
  });
}
