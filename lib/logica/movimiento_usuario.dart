import 'dart:math' as math;

/// Sabe si la persona está quieta o caminando, con el acelerómetro.
///
/// Al caminar, el teléfono se sacude con cada paso: la fuerza que marca el
/// acelerómetro varía bastante. Quieto (esperando en una esquina, por ejemplo)
/// casi no varía. Sirve para analizar menos fotos y ahorrar batería cuando
/// no hace falta mirar tan seguido.
///
/// Funciona aunque el teléfono vaya en el bolsillo (con Lumina Cam).
/// No usa sensores directamente: recibe cada lectura con su hora.
class DetectorMovimiento {
  // --- Ajustes (calibrar con pruebas reales) ---

  /// Ventana en la que se mide cuánto varía la fuerza.
  static const Duration ventana = Duration(milliseconds: 2500);

  /// Por debajo de esta variación (m/s²) se considera quieto.
  static const double umbralQuieto = 0.35;

  /// Por encima de esta, se considera en movimiento (al tiro).
  static const double umbralMovimiento = 0.6;

  /// Debe estar quieto este tiempo seguido antes de bajar el ritmo.
  static const Duration tiempoParaQuieto = Duration(seconds: 4);

  final List<(DateTime, double)> _lecturas = [];
  bool _quieto = false;
  DateTime? _calmaDesde;

  /// true si lleva un rato quieto.
  bool get quieto => _quieto;

  void procesar(double x, double y, double z, DateTime ahora) {
    _lecturas.add((ahora, math.sqrt(x * x + y * y + z * z)));
    _lecturas.removeWhere((l) => ahora.difference(l.$1) > ventana);
    if (_lecturas.length < 5) return;
    final abarca = ahora.difference(_lecturas.first.$1);
    if (abarca < ventana * 0.8) return; // todavía no hay suficientes lecturas

    final variacion = _desviacion(_lecturas.map((l) => l.$2));
    if (variacion >= umbralMovimiento) {
      _quieto = false;
      _calmaDesde = null;
    } else if (variacion < umbralQuieto) {
      _calmaDesde ??= ahora;
      if (ahora.difference(_calmaDesde!) >= tiempoParaQuieto) _quieto = true;
    } else {
      _calmaDesde = null; // zona intermedia: no cambia el estado
    }
  }

  void reiniciar() {
    _lecturas.clear();
    _quieto = false;
    _calmaDesde = null;
  }
}

double _desviacion(Iterable<double> valores) {
  final lista = valores.toList();
  final promedio = lista.reduce((a, b) => a + b) / lista.length;
  final suma = lista.fold<double>(0, (s, v) => s + (v - promedio) * (v - promedio));
  return math.sqrt(suma / lista.length);
}
