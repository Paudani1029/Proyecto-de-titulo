import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/datos_en_texto.dart';
import 'package:lumina/logica/guia_lectura.dart';
import 'package:lumina/logica/hora_fecha.dart';
import 'package:lumina/logica/lector_textos.dart';
import 'package:lumina/logica/medicamentos.dart';
import 'package:lumina/services/recordatorios_service.dart';

/// Un bloque con una sola línea; [alto] simula el tamaño de la letra.
BloqueTexto linea(String texto, {double arriba = 0.3, double alto = 0.05}) =>
    BloqueTexto(
      lineas: [texto],
      izquierda: 0.2,
      arriba: arriba,
      derecha: 0.8,
      abajo: arriba + alto,
    );

List<String> horas(String frase) =>
    horasEnFrase(frase).map((h) => h.toString()).toList();

const paracetamol = Medicamento(
  id: '1',
  nombre: 'Paracetamol 500 mg',
  horas: [HoraToma(8, 0), HoraToma(20, 0)],
);
const losartan = Medicamento(
  id: '2',
  nombre: 'Losartán 50 mg',
  horas: [HoraToma(9, 30)],
);

void main() {
  group('Horas dichas por voz', () {
    test('Con mañana, tarde y noche', () {
      expect(horas('recuérdame tomar esto a las 8 de la mañana'), ['08:00']);
      expect(horas('a las 8 de la noche'), ['20:00']);
      expect(horas('a las 3 y media de la tarde'), ['15:30']);
      expect(horas('a las 12 de la noche'), ['00:00']);
      expect(horas('a la una del día'), ['13:00']);
    });

    test('Sin decir el momento del día: lo más común', () {
      expect(horas('a las 8'), ['08:00']);
      expect(horas('a las 3'), ['15:00']);
      expect(horas('a las 20'), ['20:00']);
      expect(horas('a las 8 y cuarto'), ['08:15']);
      expect(horas('a las 7 30'), ['07:30']);
    });

    test('Varias horas, con números en palabras', () {
      expect(horas('a las ocho y a las ocho de la noche'), ['08:00', '20:00']);
      expect(horas('a las 9 y a las 21'), ['09:00', '21:00']);
    });

    test('Cada N horas', () {
      expect(horas('cada 8 horas'), ['00:00', '08:00', '16:00']);
      expect(horas('a las 9 cada 12 horas'), ['09:00', '21:00']);
    });

    test('Sin números: momentos del día', () {
      expect(horas('en la mañana y en la noche'), ['08:00', '21:00']);
      expect(horas('con el almuerzo'), ['13:00']);
    });

    test('"Las dos pastillas" no es una hora', () {
      expect(horas('tomar las dos pastillas'), isEmpty);
    });

    test('Se dicen de vuelta como una persona', () {
      expect(describirHoras(const [HoraToma(8, 0), HoraToma(20, 0)]),
          'a las 8 de la mañana y a las 8 de la noche');
      expect(horaHablada(13, 30), 'la una y media del día');
    });
  });

  group('Nombre en la caja', () {
    test('Elige la letra más grande y le agrega la dosis', () {
      final caja = [
        linea('LABORATORIO CHILE', arriba: 0.1, alto: 0.03),
        linea('PARACETAMOL', arriba: 0.3, alto: 0.09),
        linea('500 mg', arriba: 0.45, alto: 0.05),
        linea('20 comprimidos', arriba: 0.6, alto: 0.03),
      ];
      expect(nombreEnEnvase(caja), 'Paracetamol 500 mg');
    });

    test('Descarta palabras que no son nombre', () {
      expect(nombreEnEnvase([linea('VENTA BAJO RECETA MEDICA', alto: 0.1)]),
          isNull);
    });

    test('Pide dos fotos que coincidan (tolera una letra distinta)', () {
      final l = LectorNombreMedicamento();
      expect(l.procesar([linea('IBUPROFENO', alto: 0.08)]), isNull);
      expect(l.procesar([linea('IBUPR0FENO', alto: 0.08)]), isNotNull);
    });
  });

  group('Reconocer un remedio guardado', () {
    test('Aunque el lector se equivoque en una letra', () {
      expect(reconocerMedicamento(['PARACETAMOI 500'], [paracetamol, losartan])?.id,
          '1');
      expect(reconocerMedicamento(['Losartan potásico'], [paracetamol, losartan])?.id,
          '2');
    });

    test('Si no está, null', () {
      expect(reconocerMedicamento(['Ibuprofeno'], [paracetamol, losartan]), isNull);
    });

    test('"¿Qué remedio es?" con uno guardado dice sus horas', () {
      final id = IdentificadorMedicamento(const [paracetamol]);
      expect(id.procesar([linea('PARACETAMOL', alto: 0.08)]),
          'Es Paracetamol 500 mg. Lo tomas a las 8 de la mañana y a las 8 de la noche.');
    });

    test('"¿Qué remedio es?" con uno desconocido lee el nombre', () {
      final id = IdentificadorMedicamento(const [paracetamol]);
      final b = [linea('IBUPROFENO', alto: 0.08), linea('400 mg', arriba: 0.5)];
      expect(id.procesar(b), isNull); // espera la segunda foto
      expect(id.procesar(b), contains('Parece que dice: Ibuprofeno 400 mg'));
    });
  });

  test('Lista de remedios', () {
    expect(describirMisRemedios(const []), contains('No tienes'));
    expect(describirMisRemedios(const [paracetamol, losartan]),
        'Tienes 2 remedios: Paracetamol 500 mg, a las 8 de la mañana y a las 8 '
        'de la noche. Losartán 50 mg, a las 9 y media de la mañana.');
  });

  test('Se guarda y se lee igual', () {
    final copia = Medicamento.fromJson(paracetamol.toJson())!;
    expect(copia.nombre, paracetamol.nombre);
    expect(copia.horas, paracetamol.horas);
    expect(Medicamento.fromJson({'id': 3}), isNull);
  });

  test('Remedios que tocan ahora', () {
    final lista = const [paracetamol, losartan];
    expect(remediosDeAhora(lista, DateTime(2026, 12, 12, 20, 0)).single.id, '1');
    expect(remediosDeAhora(lista, DateTime(2026, 12, 12, 20, 1)), isEmpty);
  });

  test('La guía de lectura usa quien busca el dato', () {
    final t0 = DateTime(2026, 12, 12, 10);
    final g = GuiaLectura(
      que: QueLeer.medicamento,
      inicio: t0,
      buscarDato: (b) => b.isEmpty ? null : 'Encontrado',
    );
    expect(g.mensajeInicial, contains('caja del remedio'));
    final paso = g.procesar([linea('ALGO')], t0.add(const Duration(seconds: 1)));
    expect(paso.mensaje, 'Encontrado');
    expect(paso.terminada, isTrue);
  });
}
