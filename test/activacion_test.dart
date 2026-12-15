import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/interprete_comandos.dart';
import 'package:lumina/services/palabra_activacion_service.dart';

void main() {
  group('Orden en la misma frase que el nombre', () {
    test('Se ejecuta si se entiende', () {
      expect(ordenDeCorrido('qué hora es')?.tipo, TipoComando.hora);
      expect(ordenDeCorrido('que tengo enfrente')?.tipo,
          TipoComando.queHayEnfrente);
      expect(ordenDeCorrido('le esto')?.tipo, TipoComando.leerTexto);
      expect(ordenDeCorrido('dónde está la botella')?.tipo,
          TipoComando.dondeEsta);
      expect(ordenDeCorrido('auxilio')?.tipo, TipoComando.emergencia);
      expect(ordenDeCorrido('estoy bien')?.tipo, TipoComando.cancelar);
    });

    test('Si no se entiende o no hay orden, se pregunta', () {
      expect(ordenDeCorrido(''), isNull);
      expect(ordenDeCorrido('el perro de ayer'), isNull);
      expect(ordenDeCorrido('dónde está la'), isNull);
    });

    test('Nunca guarda ni borra remedios sin volver a preguntar', () {
      expect(ordenDeCorrido('recuérdame tomar esto a las ocho'), isNull);
      expect(ordenDeCorrido('borra el recordatorio del paracetamol'), isNull);
    });
  });

  test('Reconoce cuando la propia app dice su nombre', () {
    expect(nombraALumina('Lumina lista. Toca el círculo.'), isTrue);
    expect(nombraALumina('La luz ilumina la pieza'), isTrue);
    expect(nombraALumina('Veo una silla al frente.'), isFalse);
    expect(nombraALumina(''), isFalse);
  });

  group('Servicio', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const canal = MethodChannel('lumina/activacion');
    final mensajero =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<String> llamadas;

    Future<void> desdeAndroid(String metodo, String dato) =>
        mensajero.handlePlatformMessage(
          canal.name,
          canal.codec.encodeMethodCall(MethodCall(metodo, dato)),
          (_) {},
        );

    setUp(() {
      llamadas = [];
      mensajero.setMockMethodCallHandler(canal, (l) async {
        llamadas.add(l.method);
        return null;
      });
    });

    test('Avisa una vez y vuelve a escuchar solo si se lo piden', () async {
      final oidas = <String>[];
      final s = PalabraActivacionVosk()..alOir = oidas.add;
      await s.iniciar();
      await s.iniciar(); // repetido: no hace nada
      await desdeAndroid('oida', 'qué hora es');
      await desdeAndroid('oida', 'tarde');
      expect(oidas, ['qué hora es']);
      await s.iniciar();
      expect(llamadas, ['iniciar', 'iniciar']);
    });

    test('Detenida, ignora lo que llegue tarde', () async {
      final oidas = <String>[];
      final s = PalabraActivacionVosk()..alOir = oidas.add;
      await s.iniciar();
      await s.detener();
      await desdeAndroid('oida', '');
      expect(oidas, isEmpty);
      expect(llamadas, ['iniciar', 'detener']);
    });

    testWidgets('Si el micrófono está ocupado, reintenta', (tester) async {
      final s = PalabraActivacionVosk();
      await s.iniciar();
      await desdeAndroid('error', 'Micrófono ocupado');
      await tester.pump(const Duration(seconds: 4));
      expect(llamadas, ['iniciar', 'iniciar']);
    });
  });
}
