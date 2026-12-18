import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/datos_en_texto.dart';
import 'package:lumina/logica/lector_textos.dart';

/// Un bloque centrado con estas líneas.
List<BloqueTexto> texto(List<String> lineas) => [
      BloqueTexto(
        lineas: lineas,
        izquierda: 0.2,
        arriba: 0.3,
        derecha: 0.8,
        abajo: 0.3 + 0.06 * lineas.length,
      ),
    ];

final hoy = DateTime(2026, 12, 9);

void main() {
  group('Fechas', () {
    test('Reconoce los formatos típicos de envases', () {
      final f = buscarFechas([
        'VENC 12/03/2027',
        'VTO: 05-11-27',
        'EXP 2027-08-15',
        'CONSUMIR ANTES 3 DIC 2027',
        'VENCE MAR 2028',
        'FV 04/2029',
      ]);
      expect(f.map((x) => '${x.dia}/${x.mes}/${x.anio}').toList(), [
        '12/3/2027',
        '5/11/2027',
        '15/8/2027',
        '3/12/2027',
        'null/3/2028',
        'null/4/2029',
      ]);
      expect(f.every((x) => x.tipo == TipoFecha.vencimiento), isTrue);
    });

    test('Corrige letras que el lector confunde con números', () {
      final f = buscarFechas(['VENC 12/O3/2O27']);
      expect(f.single.mes, 3);
      expect(f.single.anio, 2027);
    });

    test('Distingue elaboración de vencimiento', () {
      final f = buscarFechas(['ELAB 01/06/2026 VENC 01/06/2027']);
      expect(f.map((x) => x.tipo).toList(),
          [TipoFecha.elaboracion, TipoFecha.vencimiento]);
    });

    test('La etiqueta puede estar en la línea de arriba', () {
      final f = buscarFechas(['FECHA DE VENCIMIENTO:', '20/10/2027']);
      expect(f.single.tipo, TipoFecha.vencimiento);
    });

    test('Ignora fechas imposibles y números que no son fechas', () {
      expect(buscarFechas(['31/02/2027', 'LOTE 4471', 'TEL 22 345 6789']),
          isEmpty);
    });
  });

  group('¿Cuándo vence?', () {
    test('Responde la fecha con etiqueta', () {
      expect(responderVencimiento(texto(['Leche entera', 'VENC 12/03/2027']), hoy),
          'Vence el 12 de marzo de 2027.');
    });

    test('Solo mes y año', () {
      expect(responderVencimiento(texto(['VENCE DIC 2027']), hoy),
          'Vence en diciembre de 2027.');
    });

    test('Avisa si ya venció', () {
      expect(responderVencimiento(texto(['VTO 01/11/2026']), hoy),
          'Vence el 1 de noviembre de 2026. Ya venció.');
    });

    test('Avisa si vence pronto', () {
      expect(responderVencimiento(texto(['VTO 12/12/2026']), hoy),
          endsWith('Faltan 3 días.'));
      expect(responderVencimiento(texto(['VTO 09/12/2026']), hoy),
          endsWith('Vence hoy.'));
    });

    test('Sin etiqueta, lo dice con cuidado', () {
      expect(
        responderVencimiento(texto(['Yogurt', '15/01/2027']), hoy),
        'La única fecha que veo es el 15 de enero de 2027. '
        'Probablemente es el vencimiento.',
      );
    });

    test('Con varias fechas sin etiqueta, elige la más lejana', () {
      expect(
        responderVencimiento(texto(['01/12/2026', '01/06/2027']), hoy),
        contains('La más lejana, que suele ser el vencimiento, es el 1 de junio de 2027'),
      );
    });

    test('Si solo ve la de elaboración, no responde (sigue buscando)', () {
      expect(responderVencimiento(texto(['ELAB 01/06/2026']), hoy), isNull);
    });
  });

  group('¿Cuánto cuesta?', () {
    test('Precio chileno con punto de miles', () {
      expect(responderPrecio(texto(['Arroz 1 kg', r'$1.990'])),
          'Cuesta 1990 pesos.');
    });

    test('Con espacio y sin puntos', () {
      expect(responderPrecio(texto([r'$ 990'])), 'Cuesta 990 pesos.');
      expect(responderPrecio(texto([r'$12490'])), 'Cuesta 12490 pesos.');
    });

    test('Oferta y precio normal: primero la oferta', () {
      expect(
        responderPrecio(texto([r'ANTES $2.990', r'AHORA $1.990'])),
        'Precio oferta: 1990 pesos. Precio normal: 2990 pesos. '
        'Ahorras 1000 pesos.',
      );
    });

    test('Precio por kilo', () {
      expect(responderPrecio(texto([r'PRECIO X KG $5.490'])),
          'Cuesta 5490 pesos el kilo.');
    });

    test('Etiqueta en la línea de arriba', () {
      expect(responderPrecio(texto(['OFERTA', r'$3.500'])),
          'Cuesta 3500 pesos, en oferta.');
    });

    test('Varios precios sin etiqueta', () {
      expect(responderPrecio(texto([r'$1.000 $2.000 $3.000'])),
          'Veo varios precios: 1000 pesos, 2000 pesos y 3000 pesos.');
    });

    test('"PRECIO" sin signo peso', () {
      expect(responderPrecio(texto(['PRECIO: 4.990'])), 'Cuesta 4990 pesos.');
    });

    test('Sin precio no responde', () {
      expect(responderPrecio(texto(['Leche entera 1 litro'])), isNull);
    });
  });
}
