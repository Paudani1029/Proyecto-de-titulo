import 'dart:math' as math;

/// Reconoce una caída con el acelerómetro del teléfono.
///
/// Una caída tiene tres partes, y deben darse las tres en orden:
///  1. Caída libre: por un instante el teléfono "pesa" casi nada
///     (la aceleración baja de ~9,8 m/s² a menos de [umbralCaidaLibre]).
///  2. Golpe: poco después, un pico fuerte al chocar con el suelo
///     (más de [umbralGolpe], unas 2,7 veces la gravedad).
///  3. Quietud: la persona queda en el suelo y el teléfono casi no se mueve.
///
/// Si después del golpe hay mucho movimiento (la persona se levantó, o solo
/// fue un salto o un golpe al teléfono), no es una caída.
///
/// No usa sensores directamente: recibe cada lectura con su hora, así se puede
/// probar sin teléfono (igual que las guías).
class DetectorCaidas {
  // --- Ajustes (calibrar con pruebas reales, con cuidado y sobre un colchón) ---
  static const double gravedad = 9.81;
  static const double umbralCaidaLibre = 0.6 * gravedad;
  static const double umbralGolpe = 2.7 * gravedad;

  /// Tiempo máximo entre la caída libre y el golpe.
  static const Duration ventanaGolpe = Duration(milliseconds: 1000);

  /// Después del golpe se ignora el rebote, y luego se mide la quietud.
  static const Duration reboteTrasGolpe = Duration(milliseconds: 1000);
  static const Duration duracionQuietud = Duration(milliseconds: 2500);

  /// Margen alrededor de la gravedad que se considera "quieto".
  static const double toleranciaQuieto = 2.5;

  /// Parte de las lecturas que puede salirse del margen (pequeños movimientos).
  static const double movimientoPermitido = 0.25;

  /// Tras avisar una caída, no vuelve a avisar durante este tiempo.
  static const Duration descanso = Duration(seconds: 30);

  DateTime? _caidaLibreEn;
  DateTime? _golpeEn;
  int _lecturasQuietud = 0;
  int _lecturasMovidas = 0;
  DateTime? _ultimoAviso;

  /// Recibe una lectura del acelerómetro (en m/s², con gravedad incluida).
  /// Devuelve true UNA vez, cuando confirma una caída.
  bool procesar(double x, double y, double z, DateTime t) {
    final fuerza = math.sqrt(x * x + y * y + z * z);

    if (_ultimoAviso != null && t.difference(_ultimoAviso!) < descanso) {
      return false;
    }

    // 3) Después del golpe: ¿quedó quieto?
    final golpe = _golpeEn;
    if (golpe != null) {
      final desde = t.difference(golpe);
      if (desde < reboteTrasGolpe) return false;

      if ((fuerza - gravedad).abs() > toleranciaQuieto) {
        _lecturasMovidas++;
      } else {
        _lecturasQuietud++;
      }
      if (desde < reboteTrasGolpe + duracionQuietud) return false;

      final total = _lecturasQuietud + _lecturasMovidas;
      final quieto =
          total > 0 && _lecturasMovidas / total <= movimientoPermitido;
      _reiniciar();
      if (quieto) {
        _ultimoAviso = t;
        return true;
      }
      return false;
    }

    // 2) Golpe poco después de la caída libre
    final caida = _caidaLibreEn;
    if (caida != null) {
      if (t.difference(caida) > ventanaGolpe) {
        _caidaLibreEn = null; // pasó mucho tiempo: no fue una caída
      } else if (fuerza > umbralGolpe) {
        _golpeEn = t;
        _lecturasQuietud = 0;
        _lecturasMovidas = 0;
        return false;
      }
    }

    // 1) Caída libre
    if (fuerza < umbralCaidaLibre) _caidaLibreEn = t;
    return false;
  }

  void _reiniciar() {
    _caidaLibreEn = null;
    _golpeEn = null;
    _lecturasQuietud = 0;
    _lecturasMovidas = 0;
  }
}
