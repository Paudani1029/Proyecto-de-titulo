import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logica/registro_avisos.dart';

/// Guarda el registro de avisos EN EL TELÉFONO (no se envía a ningún lado).
/// Se copia desde Ajustes para pegarlo en un correo o en una planilla.
class RegistroAvisosService {
  RegistroAvisosService._();
  static final RegistroAvisosService instancia = RegistroAvisosService._();

  static const String _clave = 'registro_avisos';

  RegistroAvisos _registro = RegistroAvisos();
  Timer? _guardado;

  /// Cambia cada vez que el registro cambia (para refrescar Ajustes).
  final ValueNotifier<int> version = ValueNotifier<int>(0);

  RegistroAvisos get registro => _registro;

  /// Lee lo guardado. Llamar antes de runApp.
  Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final texto = prefs.getString(_clave);
      if (texto == null) return;
      final lista = (jsonDecode(texto) as List)
          .map((e) => EntradaAviso.desdeJson(e as Map<String, dynamic>))
          .toList();
      _registro = RegistroAvisos(lista);
      version.value++;
    } catch (e) {
      debugPrint('No se pudo cargar el registro de avisos: $e');
    }
  }

  void anotar(EntradaAviso e) {
    _registro.anotar(e);
    _cambio();
  }

  EntradaAviso? marcarFalso(DateTime ahora) {
    final e = _registro.marcarFalso(ahora);
    if (e != null) _cambio();
    return e;
  }

  void borrar() {
    _registro.borrar();
    _cambio();
  }

  void _cambio() {
    version.value++;
    // Se guarda unos segundos después: en la calle llegan varios avisos seguidos
    _guardado?.cancel();
    _guardado = Timer(const Duration(seconds: 2), _guardar);
  }

  Future<void> _guardar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _clave,
        jsonEncode(_registro.entradas.map((e) => e.aJson()).toList()),
      );
    } catch (e) {
      debugPrint('No se pudo guardar el registro de avisos: $e');
    }
  }
}
