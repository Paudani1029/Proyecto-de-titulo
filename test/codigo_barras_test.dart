import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lumina/logica/codigo_barras.dart';
import 'package:lumina/logica/interprete_comandos.dart';
import 'package:lumina/services/productos_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Validar el código', () {
    test('EAN-13 reales', () {
      expect(codigoProductoValido('5449000000996'), isTrue); // Coca-Cola
      expect(codigoProductoValido('7801610001196'), isTrue); // Coca-Cola Chile
    });
    test('EAN-8 y UPC-A', () {
      expect(codigoProductoValido('96385074'), isTrue);
      expect(codigoProductoValido('036000291452'), isTrue);
    });
    test('dígito verificador malo', () {
      expect(codigoProductoValido('5449000000997'), isFalse);
      expect(codigoProductoValido('7801610001190'), isFalse);
    });
    test('largos o caracteres inválidos', () {
      expect(codigoProductoValido(''), isFalse);
      expect(codigoProductoValido('12345'), isFalse);
      expect(codigoProductoValido('544900000099A'), isFalse);
    });
    test('UPC-E a UPC-A', () {
      expect(upcEaUpcA('04252614'), '042100005264');
      expect(upcEaUpcA('01234565'), '012345000065');
      expect(upcEaUpcA('99999999'), isNull);
    });
  });

  group('Cantidad hablada', () {
    test('unidades comunes', () {
      expect(cantidadHablada('330 ml'), '330 mililitros');
      expect(cantidadHablada('1,5 L'), '1,5 litros');
      expect(cantidadHablada('1 L'), '1 litro');
      expect(cantidadHablada('1kg'), '1 kilo');
      expect(cantidadHablada('500 g'), '500 gramos');
      expect(cantidadHablada('250 cc'), '250 centímetros cúbicos');
      expect(cantidadHablada('1.5 l'), '1,5 litros');
      expect(cantidadHablada('400 g e'), '400 gramos');
      expect(cantidadHablada('400 g ℮'), '400 gramos');
    });
    test('lo raro se deja igual', () {
      expect(cantidadHablada('6 x 200 ml'), '6 x 200 ml');
      expect(cantidadHablada('pack'), 'pack');
    });
  });

  group('Describir el producto', () {
    test('Coca-Cola: la marca ya va en el nombre', () {
      final p = Producto.desdeOpenFoodFacts('5449000000996', {
        'product_name': 'Coca-Cola Original',
        'product_name_es': 'Coca-Cola Original',
        'brands': 'COCA-COLA SERVICES SA/NV',
        'quantity': '330 ml',
      });
      expect(describirProducto(p), 'Es Coca-Cola Original, 330 mililitros.');
    });

    test('dice la marca si no va en el nombre', () {
      const p = Producto(
          codigo: '1', nombre: 'Leche entera', marca: 'Colun', cantidad: '1 L');
      expect(describirProducto(p), 'Es Leche entera, marca Colun, 1 litro.');
    });

    test('marca en mayúsculas se lee como nombre propio', () {
      const p = Producto(codigo: '1', nombre: 'Galletas de avena', marca: 'COSTA');
      expect(describirProducto(p), 'Es Galletas de avena, marca Costa.');
    });

    test('solo la primera marca', () {
      const p = Producto(codigo: '1', nombre: 'Atún', marca: 'Van Camps, Costa');
      expect(describirProducto(p), 'Es Atún, marca Van Camps.');
    });

    test('no repite la cantidad si el nombre la trae', () {
      const p = Producto(codigo: '1', nombre: 'Agua mineral 1,5 L', cantidad: '1,5 L');
      expect(describirProducto(p), 'Es Agua mineral 1,5 L.');
    });

    test('sin nombre usa la descripción', () {
      final p = Producto.desdeOpenFoodFacts('1', {
        'generic_name_es': 'Bebida refrescante',
        'quantity': '',
      });
      expect(p.tieneDatos, isTrue);
      expect(describirProducto(p), 'Es Bebida refrescante.');
    });

    test('prefiere el nombre en español', () {
      final p = Producto.desdeOpenFoodFacts('1', {
        'product_name': 'Whole milk',
        'product_name_es': 'Leche entera',
      });
      expect(p.nombre, 'Leche entera');
    });

    test('sin nombre ni descripción no tiene datos', () {
      final p = Producto.desdeOpenFoodFacts('1', {'brands': 'X'});
      expect(p.tieneDatos, isFalse);
    });
  });

  group('Guía para encontrar el código', () {
    final t0 = DateTime(2026, 1, 1, 12);

    test('apenas ve un código válido, termina', () {
      final g = GuiaCodigo(inicio: t0);
      final paso = g.procesar(['7801610001196'], t0.add(const Duration(seconds: 1)));
      expect(paso.codigo, '7801610001196');
      expect(paso.terminada, isTrue);
    });

    test('ignora un código con verificador malo', () {
      final g = GuiaCodigo(inicio: t0);
      final paso = g.procesar(['7801610001190'], t0.add(const Duration(seconds: 1)));
      expect(paso.terminada, isFalse);
    });

    test('convierte UPC-E', () {
      final g = GuiaCodigo(inicio: t0);
      expect(g.procesar(['04252614'], t0).codigo, '042100005264');
    });

    test('da pistas cada 7 segundos, sin repetir seguidas', () {
      final g = GuiaCodigo(inicio: t0);
      expect(g.procesar([], t0.add(const Duration(seconds: 3))).mensaje, isNull);
      final p1 = g.procesar([], t0.add(const Duration(seconds: 7))).mensaje;
      expect(p1, GuiaCodigo.pistas[0]);
      expect(g.procesar([], t0.add(const Duration(seconds: 9))).mensaje, isNull);
      final p2 = g.procesar([], t0.add(const Duration(seconds: 14))).mensaje;
      expect(p2, GuiaCodigo.pistas[1]);
    });

    test('se rinde a los 40 segundos y sugiere leer la etiqueta', () {
      final g = GuiaCodigo(inicio: t0);
      final paso = g.procesar([], t0.add(const Duration(seconds: 40)));
      expect(paso.rendirse, isTrue);
      expect(paso.mensaje, contains('lee esto'));
    });
  });

  group('Comandos de voz', () {
    for (final frase in [
      'qué producto es',
      'Lumina, ¿qué producto es este?',
      'lee el código de barras',
      'escanea esto',
      'escanéalo',
      'qué marca es',
      'cuál producto es',
    ]) {
      test('"$frase"', () {
        expect(interpretarComando(frase).tipo, TipoComando.producto);
      });
    }

    test('el precio y el vencimiento siguen funcionando', () {
      expect(interpretarComando('cuánto cuesta este producto').tipo,
          TipoComando.leerTexto);
      expect(interpretarComando('cuándo vence este producto').tipo,
          TipoComando.leerTexto);
    });

    test('se puede decir de corrido con el nombre', () {
      expect(ordenDeCorrido('lumina qué producto es')?.tipo, TipoComando.producto);
    });
  });

  group('Buscar el producto (servidor simulado)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    http.Response json(Object o, [int code = 200]) => http.Response.bytes(
        utf8.encode(jsonEncode(o)), code,
        headers: {'content-type': 'application/json; charset=utf-8'});

    test('lo encuentra en Open Food Facts y pide solo los campos necesarios', () async {
      final pedidas = <Uri>[];
      final b = BuscadorOpenFoodFacts(cliente: MockClient((r) async {
        pedidas.add(r.url);
        expect(r.headers['User-Agent'], startsWith('Lumina/'));
        return json({
          'status': 1,
          'product': {'product_name_es': 'Coca-Cola', 'quantity': '350 ml'},
        });
      }));
      final r = await b.buscar('7801610001196');
      expect(r.estado, EstadoBusquedaProducto.encontrado);
      expect(r.producto!.nombre, 'Coca-Cola');
      expect(pedidas.single.host, 'world.openfoodfacts.org');
      expect(pedidas.single.path, '/api/v2/product/7801610001196.json');
      expect(pedidas.single.queryParameters['fields'], contains('product_name_es'));
    });

    test('si no está en alimentos, prueba cosméticos', () async {
      final b = BuscadorOpenFoodFacts(cliente: MockClient((r) async {
        if (r.url.host.contains('openfoodfacts')) {
          return json({'status': 0}, 404);
        }
        return json({
          'status': 1,
          'product': {'product_name': 'Shampoo', 'brands': 'Sedal'},
        });
      }));
      final r = await b.buscar('7791293000000');
      expect(r.producto!.nombre, 'Shampoo');
    });

    test('no está en ninguna base', () async {
      final b = BuscadorOpenFoodFacts(
          cliente: MockClient((r) async => json({'status': 0}, 404)));
      expect((await b.buscar('7802800716005')).estado,
          EstadoBusquedaProducto.noEncontrado);
    });

    test('sin internet', () async {
      final b = BuscadorOpenFoodFacts(cliente: MockClient(
          (r) async => throw const SocketException('Failed host lookup')));
      expect((await b.buscar('7802800716005')).estado,
          EstadoBusquedaProducto.sinInternet);
    });

    test('lo encontrado se guarda y después funciona sin internet', () async {
      final conInternet = BuscadorOpenFoodFacts(cliente: MockClient((r) async =>
          json({'status': 1, 'product': {'product_name': 'Té verde'}})));
      await conInternet.buscar('7801234567892');
      await Future<void>.delayed(Duration.zero); // se guarda en segundo plano

      final sinInternet = BuscadorOpenFoodFacts(cliente: MockClient(
          (r) async => throw const SocketException('sin red')));
      final r = await sinInternet.buscar('7801234567892');
      expect(r.estado, EstadoBusquedaProducto.encontrado);
      expect(r.producto!.nombre, 'Té verde');
    });
  });
}
