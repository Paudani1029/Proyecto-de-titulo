import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/datos_en_texto.dart';
import 'package:lumina/logica/guia_lectura.dart';
import 'package:lumina/logica/lector_textos.dart';

final hoy = DateTime(2026, 12, 14);

List<BloqueTexto> texto(List<String> lineas) => [
      BloqueTexto(
        lineas: lineas,
        izquierda: 0.2,
        arriba: 0.3,
        derecha: 0.8,
        abajo: 0.3 + 0.06 * lineas.length,
      ),
    ];

/// "V 12/3/2027" por cada fecha: V = vence, E = elaboración, ? = sin etiqueta.
List<String> leer(List<String> lineas) => [
      for (final f in buscarFechas(lineas, hoy: hoy))
        '${switch (f.tipo) {
          TipoFecha.vencimiento => 'V',
          TipoFecha.elaboracion => 'E',
          TipoFecha.sinEtiqueta => '?',
        }} ${f.dia ?? '-'}/${f.mes}/${f.sinAnio ? '-' : f.anio}',
    ];

void main() {
  group('Formatos del 12 de marzo de 2027:', () {
    for (final linea in [
      'VENC 12/03/2027', 'VENC 12-03-27', 'VENC 12.03.27', 'VENC 12 / 03 / 27',
      'VENC 12 03 2027', 'VENC 12 03 27', 'VENC 12·03·27', r'VENC 12\03\27',
      'VENC 12–03–2027', 'VENC 12:03:27', 'VENC 12,03,27', 'VENC 12_03_27',
      'VENC 120327', 'VENC 12032027', 'VENC 20270312', 'VENC 2027-03-12',
      'VENC 2027 03 12', 'VENC 12 MAR 2027', 'VENC 12MAR27', 'VENC 12-MAR-27',
      "VENC 12 MAR '27", 'Vence 12 de marzo de 2027', 'VENCE 12 MARZO DEL 2027',
      'EXP MAR 12 2027', 'EXP March 12, 2027', 'EXP 2027 MAR 12',
      'VAL 12 março 2027', 'VENC 12/03/27 14:35', 'VENC 14:35 12/03/27',
      'VENC12/03/27', 'EXP120327', 'V12/03/27', 'VTO12MAR27',
    ]) {
      test(linea, () => expect(leer([linea]), ['V 12/3/2027']));
    }
  });

  group('Otros formatos', () {
    test('Mes y año', () {
      for (final l in [
        'EXP 03/27', 'EXP 03/2027', 'EXP 03-27', 'EXP 03 2027', 'EXP 0327',
        'EXP 2027/03', 'EXP 2027-03', 'EXP MAR 27', 'EXP MAR2027', 'EXP MAR-27',
        'EXP 03 27',
      ]) {
        expect(leer([l]), ['V -/3/2027'], reason: l);
      }
    });

    test('Mes antes que el día, solo si no puede ser de otra forma', () {
      expect(leer(['EXP 03/25/2027']), ['V 25/3/2027']);
      expect(leer(['EXP 03/25/27']), ['V 25/3/2027']);
      expect(leer(['EXP 03/05/2027']), ['V 3/5/2027']);
    });

    test('Meses en otros idiomas', () {
      expect(leer(['VAL 10 FEV 2027']), ['V 10/2/2027']);
      expect(leer(['VAL 10 DEZ 27']), ['V 10/12/2027']);
      expect(leer(['EXP 10 SEPT 2027']), ['V 10/9/2027']);
      expect(leer(['VAL 10 OUT 27']), ['V 10/10/2027']);
    });

    test('Año en la línea de abajo', () {
      expect(leer(['VENC 12 MAR', '2027']), ['V 12/3/2027']);
      expect(leer(['VENC 12/03/', '2027']), ['V 12/3/2027']);
      expect(leer(['VENC 12/03', '2027']), ['V 12/3/2027']);
    });

    test('Día y mes sin año: lo dice', () {
      expect(leer(['VENCE 12 MAR']), ['V 12/3/-']);
      expect(leer(['VENCE 12/03']), ['V 12/3/-']);
      expect(responderVencimiento(texto(['VENCE 12/03']), hoy),
          'Vence el 12 de marzo. No veo el año en el envase.');
    });

    test('Año primero con dos cifras: no lo da por seguro', () {
      final f = buscarFechas(['VENC 27/03/12'], hoy: hoy).single;
      expect((f.dia, f.mes, f.anio, f.ambigua), (12, 3, 2027, true));
      expect(responderVencimiento(texto(['VENC 270312']), hoy),
          startsWith('Creo que vence el 12 de marzo de 2027'));
    });

    test('Un producto muy vencido sigue leyéndose', () {
      expect(leer(['VENC 27/03/2012']), ['V 27/3/2012']);
    });
  });

  group('Lote, elaboración y vencimiento seguidos', () {
    const dos = ['E -/4/2026', 'V -/9/2027'];

    for (final lineas in [
      ['L0353 0426 0927'], ['L 0353 0426 0927'], ['LOTE 353 0426 0927'],
      ['L:0353 0426 0927'], ['L0353', '0426', '0927'], ['L0353 0426', '0927'],
      ['L0353', '0426 0927'], ['0426 0927'], ['0426 0927 L0353'],
      ['L0353 04/26 09/27'], ['04/26 09/27'], ['04-26 09-27'],
      ['LO353 O426 O927'], ['L0353 E0426 V0927'], ['LECHE ENTERA', 'L0353 0426 0927'],
      ['LOTE / ELAB / VENC', 'L0353 0426 0927'],
    ]) {
      test(lineas.join(' | '), () => expect(leer(lineas), dos));
    }

    test('Con día', () {
      expect(leer(['L0353 120426 150927']), ['E 12/4/2026', 'V 15/9/2027']);
    });

    test('Dice las dos fechas', () {
      expect(responderVencimiento(texto(['L0353 0426 0927']), hoy),
          'Vence en septiembre de 2027. Elaborado en abril de 2026.');
      expect(responderVencimiento(texto(['L0353 0424 0926']), hoy),
          'Vence en septiembre de 2026. Ya venció. Elaborado en abril de 2024.');
    });

    test('Lote y una sola fecha: con cuidado', () {
      expect(leer(['L0353 0927']), ['? -/9/2027']);
      expect(leer(['L0353 0426']), isEmpty); // ya pasó: puede ser elaboración
    });

    test('Números que no calzan no son fechas', () {
      for (final l in [
        'L0353 0927 0426', 'L0353 1526 0927', 'TEL 0426 0927', '7802 0426 0927',
        'L0353 0427 0927', 'COD 0426 0927 1234', 'L0353 4471 8820',
      ]) {
        expect(leer([l]).where((x) => x.startsWith('V')), isEmpty, reason: l);
      }
    });

    test('Una fecha con etiqueta manda', () {
      expect(
          responderVencimiento(
              texto(['L0353 0426 0927', 'VENC 12/03/2027']), hoy),
          'Vence el 12 de marzo de 2027.');
    });
  });

  group('mm/aa sin etiqueta', () {
    test('Lo dice sin asegurarlo', () {
      expect(leer(['09/27']), ['? -/9/2027']);
      expect(leer(['09-27']), ['? -/9/2027']);
      expect(responderVencimiento(texto(['Atún', '09/27']), hoy),
          'La única fecha que veo es septiembre de 2027. '
          'Probablemente es el vencimiento.');
      expect(responderVencimiento(texto(['VENC 09/27']), hoy),
          'Vence en septiembre de 2027.');
    });

    test('No cualquier par de números', () {
      for (final l in [
        '15/27', '09/45', '1/27', '09/27 G', '09/12', '0927', 'F-09/27',
      ]) {
        expect(leer([l]), isEmpty, reason: l);
      }
    });
  });

  group('Errores del lector:', () {
    for (final linea in [
      'VENC 12/O3/2O27', 'VENC I2/03/27', 'VENC 1Z/03/27', 'VENC 12I03I27',
      'VENC 12|03|27', 'VENC 12O327', 'VENC 12/03/Z7',
    ]) {
      test(linea, () {
        final f = buscarFechas([linea], hoy: hoy).single;
        expect((f.dia, f.mes, f.anio), (12, 3, 2027));
        expect(f.dudosa, isTrue);
      });
    }

    test('Números dentro del nombre del mes', () {
      expect(leer(['VENC 15 D1C 27']), ['V 15/12/2027']);
      expect(leer(['VENC 15 0CT 27']), ['V 15/10/2027']);
      expect(leer(['VENC 15 A6O 27']), ['V 15/8/2027']);
      expect(leer(['VENC 15 5EP 27']), ['V 15/9/2027']);
    });

    test('Etiqueta mal leída', () {
      expect(leer(['VT0 12/03/27']), ['V 12/3/2027']);
      expect(leer(['VEMC 12/03/27']), ['V 12/3/2027']);
    });
  });

  group('Etiquetas', () {
    test('Muchas formas de decir vencimiento', () {
      for (final e in [
        'VENC.', 'F. VENC:', 'FECHA DE VENCIMIENTO', 'Vto.', 'F.V.', 'F/V',
        'FV:', 'V:', 'CAD.', 'Caducidad', 'Expiry date', 'EXP.', 'BEST BEFORE',
        'BEST BY', 'USE BY', 'BBE', 'Consumir preferentemente antes de',
        'CONS. PREF.', 'CONSUMIR ANTES DEL', 'Válido hasta', 'VALIDADE',
        'Usar antes de', 'BEST IF USED BY',
      ]) {
        expect(leer(['$e 12/03/2027']), ['V 12/3/2027'], reason: e);
      }
    });

    test('Elaboración y vencimiento juntos', () {
      const dos = ['E 1/6/2026', 'V 1/6/2027'];
      expect(leer(['ELAB 01/06/26 VENC 01/06/27']), dos);
      expect(leer(['E: 01/06/26 V: 01/06/27']), dos);
      expect(leer(['ELAB / VENC', '01/06/26 01/06/27']), dos);
      expect(leer(['ELAB/VENC: 01/06/26 01/06/27']), dos);
      expect(leer(['ELAB:', 'VENC:', '01/06/26', '01/06/27']), dos);
      expect(
          leer(['LOTE:', 'ELAB:', 'VENC:', 'A123', '01/06/26', '01/06/27']), dos);
      expect(leer(['ELAB 06/26 VENC 06/27']), ['E -/6/2026', 'V -/6/2027']);
    });

    test('Dos etiquetas y una sola fecha: no adivina de cuál es', () {
      expect(leer(['ELAB / VENC', '01/06/26']), ['? 1/6/2026']);
    });

    test('Si la elaboración sale después del vencimiento, desconfía', () {
      expect(leer(['ELAB 01/06/27 VENC 01/06/26']),
          ['? 1/6/2027', '? 1/6/2026']);
    });

    test('Etiqueta después de la fecha', () {
      expect(leer(['12/03/2027 VENC']), ['V 12/3/2027']);
    });

    test('El lote no le quita la etiqueta', () {
      expect(leer(['VENC/LOTE: 12/03/27 L4471']), ['V 12/3/2027']);
      expect(leer(['LOTE 4471 VENC 12/03/27']), ['V 12/3/2027']);
      expect(leer(['VENC:', 'LOTE 4471 12/03/27']), ['V 12/3/2027']);
      expect(leer(['VENC 12/03/27 LOTE 120328']), ['V 12/3/2027']);
    });

    test('Palabras parecidas no son etiquetas', () {
      for (final l in [
        'CADA 100 G', 'PRODUCTO DE CHILE', 'ELABORADO POR NESTLE', 'EXPORTADO',
        'AGITAR ANTES DE USAR',
      ]) {
        expect(leer([l, '12/03/2027']), ['? 12/3/2027'], reason: l);
      }
    });
  });

  group('No son fechas:', () {
    for (final linea in [
      'MAYONESA 50', 'MAYO 20 G', 'LOTE 120327', 'L120327', 'TEL 22 345 6789',
      '7 802920 120327', '7802920120327', 'RUT 12.345.678-9',
      'CONT. NETO 500 G', '31/02/2027', 'VENC 31/02/2027', 'VENC 31/02/27',
      'VENC 45/13/2027', '12:03:27', '120327', '12 03 27',
      'PORCION 1/2 TAZA 25 G', 'RES SEREMI 1234 12/03/2024', 'LEY 20.606',
      r'$1.990', 'Atención 24/7', 'VENC VER TAPA', 'ENERGIA 120 KCAL 12 30',
      'SET 24 PIEZAS', 'FONO 600 600 2027', 'VENC 14:35', 'VENC 2027',
    ]) {
      test(linea, () => expect(leer([linea]), isEmpty));
    }
  });

  group('La guía', () {
    final t0 = DateTime(2026, 12, 14, 10);
    DateTime seg(int s) => t0.add(Duration(seconds: s));
    late GuiaLectura guia;
    setUp(() => guia = GuiaLectura(que: QueLeer.vencimiento, inicio: t0));

    test('Fecha clara: una foto basta', () {
      expect(
          guia.procesar(texto(['VENC 12 MAR 27']), seg(1)).terminada, isTrue);
    });

    test('Fecha dudosa: espera verla dos veces', () {
      expect(guia.procesar(texto(['VENC 120327']), seg(1)).terminada, isFalse);
      final paso = guia.procesar(texto(['VENC 120327']), seg(2));
      expect(paso.mensaje, 'Vence el 12 de marzo de 2027.');
    });

    test('Dos lecturas distintas no se confirman entre sí', () {
      guia.procesar(texto(['VENC 1Z/03/27']), seg(1));
      expect(
          guia.procesar(texto(['VENC 18/O3/27']), seg(2)).terminada, isFalse);
      final fin = guia.procesar(texto(['Leche']), seg(31));
      expect(fin.terminada, isTrue);
      expect(fin.exito, isFalse);
    });

    test('Si aparece la fecha con etiqueta, gana sobre la suelta', () {
      guia.procesar(texto(['01/06/2026']), seg(1));
      expect(guia.procesar(texto(['VENC 01/06/2027']), seg(2)).mensaje,
          'Vence el 1 de junio de 2027.');
    });

    test('Vista una sola vez: al final la dice, avisando', () {
      guia.procesar(texto(['12/03/2027']), seg(1));
      final fin = guia.procesar([], seg(31));
      expect(fin.exito, isTrue);
      expect(fin.mensaje, startsWith('Solo alcancé a ver la fecha una vez'));
      expect(fin.mensaje, contains('12 de marzo de 2027'));
    });
  });
}
