import '../models/deteccion.dart';

/// Cómo se mueve un vehículo (o animal) respecto a la cámara.
enum Movimiento { desconocido, acercandose, detenido, alejandose }

/// Sigue cada vehículo de una foto a la siguiente y mira si se agranda
/// (se acerca), se mantiene (está detenido) o se achica (se aleja).
///
/// Sirve para avisar con urgencia lo que viene hacia la persona y no repetir
/// avisos por un auto estacionado.
///
/// Si la persona camina hacia un auto detenido, también se agranda: por eso el
/// aviso dice "cada vez más cerca", que es cierto en los dos casos.
///
/// No toca la cámara: recibe las detecciones con su hora (se prueba sin teléfono).
class SeguidorVehiculos {
  // --- Ajustes (calibrar con pruebas reales) ---

  /// Cuánto debe crecer en ~1 segundo para decir que se acerca (+20 %).
  static const double crecimientoAcerca = 1.20;

  /// Cuánto debe achicarse para decir que se aleja (−17 %).
  static const double achicaAleja = 0.83;

  /// Variación máxima de tamaño para considerarlo detenido (±10 %).
  static const double variacionDetenido = 0.10;

  /// Tiempo que debe verse sin cambiar de tamaño para decir que está detenido.
  static const Duration tiempoDetenido = Duration(seconds: 2);

  /// Con qué foto anterior se compara (la más cercana a 1 segundo atrás,
  /// pero al menos de hace 0,6 s).
  static const Duration comparaCon = Duration(seconds: 1);
  static const Duration historiaMinima = Duration(milliseconds: 600);

  /// Si no se ve durante este tiempo, se olvida.
  static const Duration olvidar = Duration(milliseconds: 1500);

  /// Distancia horizontal máxima para decir que es el mismo vehículo.
  static const double distanciaMisma = 0.2;

  final List<_Pista> _pistas = [];
  final Map<Deteccion, _Pista> _deLaFoto = Map.identity();

  /// true si está siguiendo algún vehículo (entonces conviene mirar seguido).
  bool get hayVehiculos => _pistas.isNotEmpty;

  /// Procesa las detecciones de una foto. [clases] dice cuáles seguir.
  void procesar(List<Deteccion> detecciones, DateTime ahora, Set<String> clases) {
    _deLaFoto.clear();
    final libres = [..._pistas];
    for (final d in detecciones) {
      final x = d.centroX;
      if (x == null || !clases.contains(d.clase) || d.alto <= 0) continue;

      _Pista? mejor;
      var menor = distanciaMisma;
      for (final p in libres) {
        if (p.clase != d.clase) continue;
        final dx = (p.x - x).abs();
        if (dx <= menor) {
          menor = dx;
          mejor = p;
        }
      }
      if (mejor == null) {
        mejor = _Pista(d.clase);
        _pistas.add(mejor);
      } else {
        libres.remove(mejor);
      }
      mejor.agregar(x, d.alto, ahora);
      _deLaFoto[d] = mejor;
    }
    _pistas.removeWhere((p) => ahora.difference(p.vista) > olvidar);
  }

  /// El movimiento del vehículo [d] de la última foto procesada.
  Movimiento movimientoDe(Deteccion d) {
    final p = _deLaFoto[d];
    if (p == null || p.historia.length < 2) return Movimiento.desconocido;
    final ahora = p.historia.last;

    // La muestra más cercana a 1 segundo atrás (pero no demasiado reciente)
    _Muestra? referencia;
    for (final m in p.historia.reversed.skip(1)) {
      final edad = ahora.hora.difference(m.hora);
      if (edad < historiaMinima) continue;
      referencia = m;
      if (edad >= comparaCon) break;
    }
    if (referencia == null) return Movimiento.desconocido;

    // El tamaño actual es el promedio de las dos últimas fotos (las cajas tiemblan)
    final n = p.historia.length;
    final actual = (p.historia[n - 1].alto + p.historia[n - 2].alto) / 2;
    final razon = actual / referencia.alto;
    if (razon >= crecimientoAcerca) return Movimiento.acercandose;
    if (razon <= achicaAleja) return Movimiento.alejandose;

    // Detenido: lleva un buen rato con el mismo tamaño
    final inicio = p.historia.first.hora;
    if (ahora.hora.difference(inicio) >= tiempoDetenido) {
      final recientes = p.historia
          .where((m) => ahora.hora.difference(m.hora) <= tiempoDetenido)
          .map((m) => m.alto)
          .toList();
      final promedio = recientes.reduce((a, b) => a + b) / recientes.length;
      final quieto = recientes.every(
          (a) => (a - promedio).abs() <= promedio * variacionDetenido);
      if (quieto) return Movimiento.detenido;
    }
    return Movimiento.desconocido;
  }

  void reiniciar() {
    _pistas.clear();
    _deLaFoto.clear();
  }
}

class _Muestra {
  const _Muestra(this.hora, this.alto);
  final DateTime hora;
  final double alto;
}

class _Pista {
  _Pista(this.clase);

  final String clase;
  double x = 0;
  DateTime vista = DateTime.fromMillisecondsSinceEpoch(0);
  final List<_Muestra> historia = [];

  void agregar(double nuevoX, double alto, DateTime hora) {
    x = nuevoX;
    vista = hora;
    historia.add(_Muestra(hora, alto));
    // Basta con los últimos segundos
    historia.removeWhere((m) => hora.difference(m.hora) > const Duration(seconds: 4));
  }
}
