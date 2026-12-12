import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/emergencia.dart';
import 'package:lumina/services/preferencias_emergencia.dart';
import 'package:lumina/services/servicios_telefono.dart';

class TelefonoFalso implements ServiciosTelefono {
  TelefonoFalso({this.sms = ResultadoAviso.hecho, this.donde});

  final ResultadoAviso sms;
  final ({double lat, double lon})? donde;
  final List<String> mensajes = [];
  final List<String> llamadas = [];

  @override
  Future<ResultadoAviso> enviarSms(String numero, String texto) async {
    mensajes.add('$numero: $texto');
    return sms;
  }

  @override
  Future<ResultadoAviso> llamar(String numero) async {
    llamadas.add(numero);
    return ResultadoAviso.hecho;
  }

  @override
  Future<({double lat, double lon})?> ubicacion() async => donde;

  @override
  Future<({int nivel, bool cargando})?> bateria() async => null;
}

void main() {
  setUp(() => Emergencia.pausaAntesDeLlamar = const Duration(seconds: 1));

  Emergencia crear(TelefonoFalso tel, List<String> dicho,
          {String numero = '+56912345678'}) =>
      Emergencia(
        telefono: tel,
        decir: dicho.add,
        nombreContacto: () => 'María',
        telefonoContacto: () => numero,
      );

  testWidgets('Cuenta regresiva, luego SMS con ubicación y llamada',
      (tester) async {
    final tel = TelefonoFalso(donde: (lat: -33.4489, lon: -70.6693));
    final dicho = <String>[];
    final e = crear(tel, dicho);

    e.pedirAyuda();
    expect(e.estado, EstadoEmergencia.cuentaRegresiva);
    expect(dicho.last, contains('Voy a avisar a María en 10 segundos'));

    await tester.pump(const Duration(seconds: 9));
    expect(e.segundosRestantes, 1);
    expect(tel.mensajes, isEmpty);

    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(tel.mensajes.single,
        contains('maps.google.com/?q=-33.448900,-70.669300'));
    expect(tel.mensajes.single, startsWith('+56912345678: Lumina: necesito ayuda'));
    expect(tel.llamadas, ['+56912345678']);
    expect(e.estado, EstadoEmergencia.inactiva);
    e.dispose();
  });

  testWidgets('Cancelar antes de tiempo: no avisa a nadie', (tester) async {
    final tel = TelefonoFalso();
    final dicho = <String>[];
    final e = crear(tel, dicho);

    e.pedirAyuda();
    await tester.pump(const Duration(seconds: 4));
    expect(e.cancelar(), isTrue);
    await tester.pump(const Duration(seconds: 20));
    expect(tel.mensajes, isEmpty);
    expect(tel.llamadas, isEmpty);
    expect(dicho.last, contains('Cancelado'));
    expect(e.cancelar(), isFalse); // ya no hay nada que cancelar
    e.dispose();
  });

  testWidgets('Sin contacto: no cuenta, sugiere 131 y Ajustes', (tester) async {
    final tel = TelefonoFalso();
    final dicho = <String>[];
    final e = crear(tel, dicho, numero: '');
    e.pedirAyuda();
    expect(e.activa, isFalse);
    expect(dicho.last, contains('131'));
    e.dispose();
  });

  testWidgets('Sin permiso de SMS: abre el mensaje y no llama encima',
      (tester) async {
    final tel = TelefonoFalso(sms: ResultadoAviso.abierto);
    final dicho = <String>[];
    final e = crear(tel, dicho);
    e.pedirAyuda(segundos: 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 2));
    expect(tel.mensajes, hasLength(1));
    expect(tel.llamadas, isEmpty);
    expect(dicho.last, contains('Toca Enviar'));
    e.dispose();
  });

  testWidgets('Caída: espera larga y recuerda a los 10 segundos',
      (tester) async {
    final tel = TelefonoFalso();
    final dicho = <String>[];
    final e = crear(tel, dicho);
    e.pedirAyuda(motivo: 'posible caída', segundos: 30, mensajeInicial: '¿Estás bien?');
    expect(dicho.last, '¿Estás bien?');
    await tester.pump(const Duration(seconds: 20));
    expect(dicho.last, contains('10 segundos'));
    expect(e.cancelar(), isTrue);
    e.dispose();
  });

  group('Teléfono del contacto', () {
    test('Formatos chilenos comunes', () {
      expect(normalizarTelefono('9 1234 5678'), '+56912345678');
      expect(normalizarTelefono('+56 9 1234-5678'), '+56912345678');
      expect(normalizarTelefono('56912345678'), '+56912345678');
      expect(normalizarTelefono('221234567'), '+56221234567');
      expect(normalizarTelefono('0056912345678'), '+56912345678');
    });

    test('Lo que no es un teléfono', () {
      expect(normalizarTelefono(''), isNull);
      expect(normalizarTelefono('hola'), isNull);
      expect(normalizarTelefono('123'), isNull);
    });
  });
}
