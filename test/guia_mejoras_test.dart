import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina/logica/generador_respuestas.dart';
import 'package:lumina/logica/interprete_comandos.dart';
import 'package:lumina/logica/movimiento_usuario.dart';
import 'package:lumina/logica/registro_avisos.dart';
import 'package:lumina/logica/seguimiento_vehiculos.dart';
import 'package:lumina/models/deteccion.dart';

Deteccion auto(double x, double alto, {String clase = 'car'}) =>
    Deteccion(clase: clase, confianza: 0.8, centroX: x, alto: alto, ancho: alto);

final t0 = DateTime(2026, 1, 1, 12);
DateTime ms(int n) => t0.add(Duration(milliseconds: n));

/// Pasa una serie de fotos (cada 400 ms) y devuelve el movimiento en la última.
Movimiento movimientoTras(List<double> altos, {double x = 0.5}) {
  final s = SeguidorVehiculos();
  late Deteccion ultima;
  for (var i = 0; i < altos.length; i++) {
    ultima = auto(x, altos[i]);
    s.procesar([ultima], ms(400 * i), vehiculosYAnimales);
  }
  return s.movimientoDe(ultima);
}

void main() {
  group('Seguir vehículos', () {
    test('una sola foto: no se sabe', () {
      expect(movimientoTras([0.2]), Movimiento.desconocido);
    });

    test('se agranda: se acerca', () {
      expect(movimientoTras([0.12, 0.14, 0.17, 0.21]), Movimiento.acercandose);
    });

    test('se achica: se aleja', () {
      expect(movimientoTras([0.3, 0.27, 0.24, 0.2]), Movimiento.alejandose);
    });

    test('mismo tamaño un buen rato: detenido (aunque la caja tiemble un poco)', () {
      expect(movimientoTras([0.3, 0.31, 0.29, 0.3, 0.31, 0.3, 0.29]),
          Movimiento.detenido);
    });

    test('poco tiempo con el mismo tamaño: todavía no se sabe', () {
      expect(movimientoTras([0.3, 0.3, 0.3]), Movimiento.desconocido);
    });

    test('distingue dos autos a distinto lado', () {
      final s = SeguidorVehiculos();
      late Deteccion izq, der;
      for (var i = 0; i < 5; i++) {
        izq = auto(0.2, 0.25); // estacionado a la izquierda
        der = auto(0.8, 0.12 + 0.03 * i); // viene por la derecha
        s.procesar([izq, der], ms(400 * i), vehiculosYAnimales);
      }
      expect(s.movimientoDe(der), Movimiento.acercandose);
      expect(s.movimientoDe(izq), isNot(Movimiento.acercandose));
    });

    test('se olvida de lo que deja de ver', () {
      final s = SeguidorVehiculos();
      s.procesar([auto(0.5, 0.2)], ms(0), vehiculosYAnimales);
      expect(s.hayVehiculos, isTrue);
      s.procesar(const [], ms(2000), vehiculosYAnimales);
      expect(s.hayVehiculos, isFalse);
    });

    test('no sigue cosas que no son vehículos', () {
      final s = SeguidorVehiculos();
      s.procesar(const [Deteccion(clase: 'chair', confianza: 0.9, centroX: 0.5, alto: 0.4)],
          ms(0), vehiculosYAnimales);
      expect(s.hayVehiculos, isFalse);
    });
  });

  group('Avisos según el movimiento', () {
    List<Alerta> avisos(Deteccion d, Movimiento m) =>
        evaluarRiesgos([d], modoGuia: true, movimiento: (_) => m);

    test('se acerca: aviso urgente aunque todavía se vea chico', () {
      final a = avisos(auto(0.8, 0.14), Movimiento.acercandose);
      expect(a.single.mensaje, 'Cuidado, un auto cada vez más cerca, a tu derecha.');
      expect(a.single.urgente, isTrue);
      expect(a.single.repetirCada, repetirAvisoAcercandose);
    });

    test('chico y sin acercarse: no avisa', () {
      expect(avisos(auto(0.8, 0.14), Movimiento.desconocido), isEmpty);
    });

    test('detenido: aviso tranquilo que no se repite seguido', () {
      final a = avisos(auto(0.5, 0.3), Movimiento.detenido);
      expect(a.single.mensaje, 'Hay un auto detenido, frente a ti.');
      expect(a.single.urgente, isFalse);
      expect(a.single.repetirCada, repetirAvisoDetenido);
    });

    test('detenido usa la misma clave que el aviso normal (no se dice dos veces)', () {
      final normal = avisos(auto(0.5, 0.3), Movimiento.desconocido).single;
      final detenido = avisos(auto(0.5, 0.3), Movimiento.detenido).single;
      expect(detenido.clave, normal.clave);
    });

    test('femenino y animales', () {
      expect(avisos(auto(0.5, 0.3, clase: 'bicycle'), Movimiento.detenido).single.mensaje,
          'Hay una bicicleta detenida, frente a ti.');
      expect(avisos(auto(0.5, 0.3, clase: 'dog'), Movimiento.detenido).single.mensaje,
          'Hay un perro quieto, frente a ti.');
    });

    test('se aleja: no avisa', () {
      expect(avisos(auto(0.5, 0.4), Movimiento.alejandose), isEmpty);
    });

    test('sin seguimiento funciona como antes', () {
      final a = evaluarRiesgos([auto(0.5, 0.3)], modoGuia: true);
      expect(a.single.mensaje, 'Cuidado, un auto muy cerca, frente a ti.');
      expect(a.single.repetirCada, repetirAvisoNormal);
    });

    test('los avisos guardan qué los provocó (para el registro)', () {
      final d = auto(0.5, 0.3);
      expect(evaluarRiesgos([d], modoGuia: true).single.deteccion, same(d));
    });
  });

  group('Persona quieta o caminando', () {
    const g = 9.81;

    DateTime alimentar(DetectorMovimiento m, DateTime t, Duration duracion,
        double Function(double s) fuerza) {
      final fin = t.add(duracion);
      while (t.isBefore(fin)) {
        final s = t.difference(t0).inMilliseconds / 1000;
        m.procesar(0, fuerza(s), 0, t);
        t = t.add(const Duration(milliseconds: 70));
      }
      return t;
    }

    double quieto(double s) => g + 0.05 * math.sin(s * 7);
    double caminando(double s) => g + 2.5 * math.sin(2 * math.pi * 1.8 * s);

    test('quieto un rato: quieto', () {
      final m = DetectorMovimiento();
      alimentar(m, t0, const Duration(seconds: 8), quieto);
      expect(m.quieto, isTrue);
    });

    test('quieto poco rato: todavía no', () {
      final m = DetectorMovimiento();
      alimentar(m, t0, const Duration(seconds: 4), quieto);
      expect(m.quieto, isFalse);
    });

    test('caminando: nunca quieto', () {
      final m = DetectorMovimiento();
      alimentar(m, t0, const Duration(seconds: 10), caminando);
      expect(m.quieto, isFalse);
    });

    test('apenas vuelve a caminar, deja de estar quieto', () {
      final m = DetectorMovimiento();
      var t = alimentar(m, t0, const Duration(seconds: 8), quieto);
      expect(m.quieto, isTrue);
      alimentar(m, t, const Duration(milliseconds: 1500), caminando);
      expect(m.quieto, isFalse);
    });
  });

  group('Registro de avisos', () {
    EntradaAviso e(String clave, DateTime hora) =>
        EntradaAviso(hora: hora, clave: clave, mensaje: 'Aviso $clave', alto: 0.5);

    test('marca como falso el último aviso, si fue hace poco', () {
      final r = RegistroAvisos();
      r.anotar(e('stairs', t0));
      expect(r.marcarFalso(t0.add(const Duration(seconds: 5)))?.clave, 'stairs');
      expect(r.entradas.single.falso, isTrue);
    });

    test('pasado medio minuto ya no se puede marcar', () {
      final r = RegistroAvisos();
      r.anotar(e('stairs', t0));
      expect(r.marcarFalso(t0.add(const Duration(seconds: 40))), isNull);
    });

    test('sin avisos no marca nada', () {
      expect(RegistroAvisos().marcarFalso(t0), isNull);
    });

    test('resumen por tipo', () {
      final r = RegistroAvisos();
      r.anotar(e('stairs', t0));
      r.anotar(e('stairs', ms(1000)));
      r.marcarFalso(ms(2000));
      r.anotar(e('car:a tu derecha', ms(3000)));
      r.anotar(e('semaforo:rojo', ms(4000)));
      final s = r.resumen();
      expect(s, startsWith('4 avisos, 1 marcado como falso (25 %).'));
      expect(s, contains('Escalera: 2, 1 falso'));
      expect(s, contains('Auto: 1'));
      expect(s, contains('Semáforo: 1'));
    });

    test('tabla CSV para Excel', () {
      final r = RegistroAvisos();
      r.anotar(EntradaAviso(
          hora: t0, clave: 'door:frente a ti', mensaje: 'Hay una puerta; frente a ti.',
          alto: 0.512, centroX: 0.5, confianza: 0.81));
      final lineas = r.aCsv().trim().split('\n');
      expect(lineas.first, 'hora;tipo;clave;mensaje;alto;centro_x;confianza;falso');
      expect(lineas[1], contains(';door;door:frente a ti;Hay una puerta, frente a ti.;0,512;0,500;0,810;no'));
    });

    test('se guarda y se recupera igual', () {
      final original = e('stairs', t0)..falso = true;
      final copia = EntradaAviso.desdeJson(original.aJson());
      expect(copia.clave, 'stairs');
      expect(copia.falso, isTrue);
      expect(copia.alto, 0.5);
      expect(copia.hora, t0);
    });

    test('no crece sin límite', () {
      final r = RegistroAvisos();
      for (var i = 0; i < RegistroAvisos.maximo + 10; i++) {
        r.anotar(e('stairs', ms(i)));
      }
      expect(r.entradas.length, RegistroAvisos.maximo);
    });
  });

  group('Comando "falso aviso"', () {
    for (final frase in ['falso aviso', 'Lumina, aviso falso', 'te equivocaste', 'aviso equivocado']) {
      test('"$frase"', () => expect(interpretarComando(frase).tipo, TipoComando.falsoAviso));
    }
    test('"falsa alarma" sigue cancelando una emergencia', () {
      expect(interpretarComando('falsa alarma').tipo, TipoComando.cancelar);
    });
  });
}
