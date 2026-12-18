import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/datos_en_texto.dart';
import 'package:lumina/logica/guia_lectura.dart';
import 'package:lumina/logica/lector_textos.dart';

List<BloqueTexto> texto(List<String> lineas) => [
      BloqueTexto(
        lineas: lineas,
        izquierda: 0.2,
        arriba: 0.3,
        derecha: 0.8,
        abajo: 0.3 + 0.06 * lineas.length,
      ),
    ];

String? decir(List<String> lineas) => responderPrecio(texto(lineas));

void main() {
  group('Uno a 1000 y tres por 2500:', () {
    const esperado = 'Uno cuesta 1000 pesos. 3 por 2500 pesos: '
        'cada uno sale a unos 833 pesos, y ahorras 500 pesos.';
    for (final lineas in [
      [r'1 X $1.000', r'3 X $2.500'],
      [r'1 X $1.000 3 X $2.500'],
      [r'1x$1.000  3x$2.500'],
      ['1 x 1000', '3 x 2500'],
      ['1x1000 3x2500'],
      ['UNO A 1000 Y TRES POR 2500'],
      [r'Uno a $1.000 y tres por $2.500'],
      [r'$1.000 c/u', r'3 por $2.500'],
      [r'$1.000 c/u', r'Lleva 3 por $2.500'],
      [r'$1.000', r'LLEVANDO 3 $2.500'],
      [r'$1.000 UNIDAD', r'$2.500 LOS 3'],
      [r'$1.000', r'$2.500 X 3'],
      ['1 X', r'$1.000', '3 X', r'$2.500'],
      ['1 X', '3 X', r'$1.000', r'$2.500'], // leído por columnas
      ['1 UNIDAD', r'$1.000', '3 UNIDADES', r'$2.500'],
      [r'$1.000', 'C/U', '3 X', r'$2.500'],
      ['OFERTA', r'1 X $1.000', r'3 X $2.500'],
      [r'PROMO 3 X $2.500', r'1 X $1.000'],
      ['1 X LUCA', r'3 X S2.500'],
      [r'1 × $1.000 3 × $2.5O0'],
      ['1000 C/U', '3 POR 2.500.-'],
      ['UNO 1000', 'TRES 2500'],
      ['1 PAR 1.000', '3 PARES 2.500'],
      [r'$1.000 C/U', r'$ 2.500 3 UNIDADES'],
    ]) {
      test(lineas.join(' | '), () => expect(decir(lineas), esperado));
    }
  });

  group('Llevar más de uno', () {
    test('Solo el pack', () {
      expect(decir([r'2 X $1.000']),
          '2 por 1000 pesos: cada uno sale a 500 pesos.');
    });

    test('Varios packs', () {
      expect(decir([r'1 X $500', r'3 X $1.200', r'6 X $2.000']),
          'Uno cuesta 500 pesos. '
          '3 por 1200 pesos: cada uno sale a 400 pesos, y ahorras 300 pesos. '
          '6 por 2000 pesos: cada uno sale a unos 333 pesos, y ahorras 1000 pesos.');
    });

    test('Precio por unidad al llevar varios', () {
      expect(decir([r'$1.190', r'LLEVANDO 3 $890 C/U']),
          'Uno cuesta 1190 pesos. Llevando 3, cada uno sale a 890 pesos: '
          '2670 en total, y ahorras 900 pesos.');
    });

    test('Avisa si la promoción no conviene', () {
      expect(decir([r'1 X $500', r'3 X $1.500']),
          endsWith('lo mismo que comprando de a uno.'));
      expect(decir([r'1 X $500', r'3 X $1.800']),
          endsWith('Ojo: sale más caro que comprar de a uno.'));
    });

    test('Por kilos, como en la feria', () {
      for (final uno in [r'1 KILO $1.000', r'$1.000 EL KILO']) {
        expect(
            decir([uno, r'2 KILOS X $1.500']),
            '2 kilos por 1500 pesos: el kilo sale a 750 pesos, y ahorras 500 '
            'pesos. Precio por kilo: 1000 pesos.');
      }
    });

    test('El "c/u" es del precio que corresponde', () {
      expect(decir([r'4 X $1.000', 'C/U', r'$300']),
          'Uno cuesta 300 pesos. 4 por 1000 pesos: cada uno sale a 250 pesos, '
          'y ahorras 200 pesos.');
    });
  });

  group('Promociones', () {
    test('3x2 y 2x1', () {
      const tres = 'Cuesta 1990 pesos. Promoción: llevas 3 y pagas 2. '
          'Los 3 salen 3980 pesos, cada uno a unos 1327 pesos.';
      expect(decir(['3X2', r'$1.990']), tres);
      expect(decir([r'LLEVA 3 PAGA 2 $1.990']), tres);
      expect(decir([r'$1.990', 'Lleve 3 y pague 2']), tres);
      expect(decir(['2x1']), 'Promoción: llevas 2 y pagas 1.');
      expect(decir(['2 por 1 en pizzas']), 'Promoción: llevas 2 y pagas 1.');
    });

    test('Segunda unidad', () {
      const frase = 'Cuesta 2000 pesos. Promoción: la segunda unidad tiene 50 '
          'por ciento de descuento. Llevando dos pagas 3000 pesos.';
      expect(decir([r'$2.000', '2DA UNIDAD 50%']), frase);
      expect(decir([r'$2.000', '50% DCTO EN LA SEGUNDA UNIDAD']), frase);
      expect(decir([r'$2.000', 'SEGUNDA UNIDAD A MITAD DE PRECIO']), frase);
    });

    test('Porcentaje de descuento', () {
      expect(decir(['30% DCTO', r'$2.990']),
          'Cuesta 2990 pesos. Tiene 30 por ciento de descuento. '
          'No sé si el precio ya lo incluye.');
      expect(decir([r'ANTES $2.000', r'AHORA $1.400', '30% DESCUENTO']),
          'Precio oferta: 1400 pesos. Precio normal: 2000 pesos. '
          'Ahorras 600 pesos. Tiene 30 por ciento de descuento.');
      expect(decir(['-25%', r'$7.490', r'$9.990']),
          'Precio oferta: 7490 pesos. Precio normal: 9990 pesos. '
          'Ahorras 2500 pesos. Tiene 25 por ciento de descuento.');
      expect(decir(['HASTA 40% DCTO', r'$2.990']), contains('hasta 40'));
      expect(decir(['CHOCOLATE 70% CACAO', r'$2.990']), 'Cuesta 2990 pesos.');
    });
  });

  group('Oferta y precio normal', () {
    const frase = 'Precio oferta: 1990 pesos. Precio normal: 2990 pesos. '
        'Ahorras 1000 pesos.';
    for (final lineas in [
      [r'ANTES $2.990', r'AHORA $1.990'],
      [r'OFERTA $1.990 NORMAL $2.990'],
      [r'$2.990 NORMAL $1.990 OFERTA'],
      ['ANTES', 'AHORA', r'$2.990', r'$1.990'],
      ['ANTES', r'$2.990', 'AHORA', r'$1.990'],
      ['OFERTA 1.990', 'NORMAL 2.990'],
      [r'OFERTA $1.990', r'NORMAL $2.990', r'AHORRA $1.000'],
    ]) {
      test(lineas.join(' | '), () => expect(decir(lineas), frase));
    }

    test('Oferta más cara que lo normal: no confía en las etiquetas', () {
      expect(decir([r'OFERTA $2.990', r'NORMAL $1.990']),
          startsWith('Veo varios precios'));
    });

    test('Con tarjeta', () {
      expect(decir([r'$2.990', r'CON TARJETA $2.490']),
          'Cuesta 2990 pesos. Cuesta 2490 pesos pagando con tarjeta.');
      expect(decir([r'$2.990', r'$2.490', 'CON TARJETA CMR']),
          'Cuesta 2990 pesos. Cuesta 2490 pesos pagando con tarjeta.');
      expect(decir([r'$2.490', 'SOLO EFECTIVO']),
          'Cuesta 2490 pesos, en efectivo.');
    });
  });

  group('Para comparar', () {
    test('Precio del envase y por kilo', () {
      expect(decir(['Arroz 500 g', r'$990', r'$1.980 X KG']),
          'Cuesta 990 pesos. Precio por kilo: 1980 pesos.');
      expect(decir([r'$990', r'PRECIO X KG $1.980']),
          'Cuesta 990 pesos. Precio por kilo: 1980 pesos.');
      expect(decir([r'$990', r'$198 X 100 G']),
          'Cuesta 990 pesos. Precio cada 100 gramos: 198 pesos.');
    });

    test('Solo por kilo', () {
      for (final l in [
        [r'$1.990 EL KILO'], [r'$1.990 / KG'], [r'1 KILO A $1.990'],
        [r'$1.990', 'X KG'], [r'TOMATE $1.990 KG'],
      ]) {
        expect(decir(l), 'Cuesta 1990 pesos el kilo.', reason: '$l');
      }
    });

    test('Cuotas', () {
      expect(decir([r'$119.880', r'12 CUOTAS DE $9.990']),
          'Cuesta 119880 pesos. 12 cuotas de 9990 pesos.');
    });
  });

  group('No se confunde con', () {
    test('tamaños de envase', () {
      expect(decir(['BEBIDA 6 X 330 ML', r'$3.990']), 'Cuesta 3990 pesos.');
      expect(decir(['PAPEL 4 X 100 HOJAS', r'$1.500']), 'Cuesta 1500 pesos.');
      expect(decir(['ARROZ 2 KG', r'$3.000']), 'Cuesta 3000 pesos.');
      expect(decir([r'ARROZ GRADO 2 $1.990']), 'Cuesta 1990 pesos.');
      expect(decir(['FOTO 15 X 10 CM', r'$500']), 'Cuesta 500 pesos.');
      expect(decir(['REFRESCO', r'$990']), 'Cuesta 990 pesos.');
    });

    test('textos sin precio', () {
      for (final l in [
        'TEL 22 345 6789', 'COD 7802920', 'CONT. NETO 500 G', '6 X 330 ML',
        '100% NATURAL', 'VENC 12/03/2027', '1 A 3 AÑOS', 'RUT 12.345.678-9',
      ]) {
        expect(decir([l]), isNull, reason: l);
      }
    });
  });

  test('Sin signo peso lo dice con cuidado', () {
    expect(decir(['Pan', '1.990']),
        'Creo que cuesta 1990 pesos, pero no veo bien el signo peso.');
  });

  group('La guía', () {
    final t0 = DateTime(2026, 12, 15, 10);
    DateTime seg(int s) => t0.add(Duration(seconds: s));
    late GuiaLectura guia;
    setUp(() => guia = GuiaLectura(que: QueLeer.precio, inicio: t0));

    test('Espera a ver lo mismo en dos fotos', () {
      expect(guia.procesar(texto([r'$1.000']), seg(1)).terminada, isFalse);
      expect(guia.procesar(texto([r'$1.000']), seg(2)).mensaje,
          'Cuesta 1000 pesos.');
    });

    test('Si la primera foto vio solo una parte, no se queda con ella', () {
      final completa = texto([r'1 X $1.000', r'3 X $2.500']);
      guia.procesar(texto([r'1 X $1.000']), seg(1));
      expect(guia.procesar(completa, seg(2)).terminada, isFalse);
      expect(guia.procesar(completa, seg(3)).mensaje, contains('ahorras 500'));
    });

    test('Si ninguna se repite, a los 5 segundos dice la más completa', () {
      guia.procesar(texto([r'1 X $1.000']), seg(1));
      guia.procesar(texto([r'1 X $1.000', r'3 X $2.500']), seg(3));
      final fin = guia.procesar(texto(['Pan']), seg(7));
      expect(fin.terminada, isTrue);
      expect(fin.mensaje, contains('ahorras 500'));
    });
  });
}
