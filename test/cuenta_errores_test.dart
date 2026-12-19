import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina/services/cuenta_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<String> mensajeDe(Object error, {required bool internet}) async {
  CuentaService.hayInternet = () async => internet;
  try {
    await CuentaService.intentar<void>(() async => throw error);
  } on ErrorCuenta catch (e) {
    return e.mensaje;
  }
  fail('Debía lanzar ErrorCuenta');
}

void main() {
  group('Sin respuesta del servidor', () {
    final sinRespuesta = AuthRetryableFetchException(message: 'Failed host lookup');

    test('sin internet: dice que no hay conexión', () async {
      expect(await mensajeDe(sinRespuesta, internet: false),
          CuentaService.sinConexion);
    });

    test('con internet (servidor pausado o caído): culpa al servidor', () async {
      expect(await mensajeDe(sinRespuesta, internet: true),
          CuentaService.sinServidor);
    });

    test('SocketException se trata igual', () async {
      const e = SocketException('Failed host lookup');
      expect(await mensajeDe(e, internet: true), CuentaService.sinServidor);
      expect(await mensajeDe(e, internet: false), CuentaService.sinConexion);
    });
  });

  test('el servidor respondió con error 5xx: culpa al servidor', () async {
    final e = AuthRetryableFetchException(message: 'Bad gateway', statusCode: '502');
    expect(await mensajeDe(e, internet: false), CuentaService.sinServidor);
  });

  test('contraseña incorrecta sigue con su mensaje', () async {
    const e = AuthApiException('Invalid login', code: 'invalid_credentials');
    expect(await mensajeDe(e, internet: true),
        'El correo o la contraseña no son correctos.');
  });

  test('el mensaje del servidor no dice que falte internet', () {
    expect(CuentaService.sinServidor, contains('servidor de Lumina'));
    expect(CuentaService.sinServidor, isNot(contains('No hay conexión')));
  });
}
