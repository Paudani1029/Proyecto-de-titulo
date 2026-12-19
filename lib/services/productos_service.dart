import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../logica/codigo_barras.dart';

enum EstadoBusquedaProducto { encontrado, noEncontrado, sinInternet }

class ResultadoProducto {
  const ResultadoProducto(this.estado, [this.producto]);

  final EstadoBusquedaProducto estado;
  final Producto? producto;
}

/// Contrato de cualquier fuente de productos (para poder probar sin internet).
abstract class BuscadorProductos {
  Future<ResultadoProducto> buscar(String codigo);
}

/// Busca el producto en Open Food Facts y sus bases hermanas (cosméticos y
/// otros productos). Son bases libres y abiertas (datos con licencia ODbL).
///
/// Solo se envía el número del código de barras, nunca la foto.
/// Lo encontrado se guarda en el teléfono: la próxima vez funciona sin internet.
class BuscadorOpenFoodFacts implements BuscadorProductos {
  BuscadorOpenFoodFacts({http.Client? cliente}) : _cliente = cliente ?? http.Client();

  final http.Client _cliente;

  static const List<String> _bases = [
    'https://world.openfoodfacts.org',
    'https://world.openbeautyfacts.org',
    'https://world.openproductsfacts.org',
  ];

  static const String _campos =
      'product_name,product_name_es,brands,quantity,generic_name,generic_name_es';

  static const String _prefijoGuardado = 'producto_';

  @override
  Future<ResultadoProducto> buscar(String codigo) async {
    final guardado = await _leerGuardado(codigo);
    if (guardado != null) {
      return ResultadoProducto(EstadoBusquedaProducto.encontrado, guardado);
    }

    var respondioAlguna = false;
    for (final base in _bases) {
      try {
        final r = await _cliente.get(
          Uri.parse('$base/api/v2/product/$codigo.json?fields=$_campos'),
          headers: const {'User-Agent': 'Lumina/1.0 (app de accesibilidad)'},
        ).timeout(const Duration(seconds: 8));
        // 404 = no está en esta base (respondió bien)
        if (r.statusCode != 200 && r.statusCode != 404) continue;
        respondioAlguna = true;
        if (r.statusCode == 404) continue;

        final datos = jsonDecode(utf8.decode(r.bodyBytes));
        if (datos is! Map<String, dynamic> || datos['status'] != 1) continue;
        final p = datos['product'];
        if (p is! Map<String, dynamic>) continue;

        final producto = Producto.desdeOpenFoodFacts(codigo, p);
        if (!producto.tieneDatos) continue;
        unawaited(_guardar(producto));
        return ResultadoProducto(EstadoBusquedaProducto.encontrado, producto);
      } on SocketException {
        continue;
      } on TimeoutException {
        continue;
      } on http.ClientException {
        continue;
      } catch (e) {
        debugPrint('Producto: $e');
        respondioAlguna = true; // respondió algo raro: no es falta de internet
      }
    }
    return ResultadoProducto(respondioAlguna
        ? EstadoBusquedaProducto.noEncontrado
        : EstadoBusquedaProducto.sinInternet);
  }

  Future<Producto?> _leerGuardado(String codigo) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final texto = prefs.getString('$_prefijoGuardado$codigo');
      if (texto == null) return null;
      return Producto.desdeOpenFoodFacts(
          codigo, jsonDecode(texto) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> _guardar(Producto p) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          '$_prefijoGuardado${p.codigo}', jsonEncode(p.aJson()));
    } catch (_) {}
  }
}
