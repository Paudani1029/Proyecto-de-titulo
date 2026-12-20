import 'dart:math' as math;

/// Revisa hacia dónde apunta la cámara del teléfono en el modo guía.
///
/// Una persona ciega no ve si el teléfono quedó mirando el suelo o el cielo, y
/// en esos casos la guía no ve el camino aunque parezca funcionar.
///
/// Usa el acelerómetro: en reposo marca la gravedad, y de ahí sale el ángulo
/// de la cámara trasera respecto al horizonte (0° = mira al frente,
/// -90° = mira el suelo, +90° = mira el cielo). Ese ángulo es el mismo con el
/// teléfono vertical u horizontal.
///
/// No usa sensores directamente (igual que DetectorCaidas): recibe cada lectura
/// con su hora, así se puede probar sin teléfono.
class VigiaOrientacion {
  // --- Ajustes (calibrar con pruebas reales) ---

  /// Más abajo que esto, la foto muestra casi solo el suelo cerca de los pies.
  static const double limiteAbajo = -50;

  /// Más arriba que esto, ya no se ven los obstáculos del suelo ni las escaleras.
  static const double limiteArriba = 25;

  /// Margen para no avisar "así está bien" justo en el borde.
  static const double margen = 8;

  /// Cuánto tiempo seguido debe estar mal antes de avisar (al caminar el
  /// teléfono se balancea y no hay que avisar por cada vaivén).
  static const Duration tiempoParaAvisar = Duration(seconds: 2);

  /// Cuánto tiempo seguido debe estar bien antes de decir "así está bien".
  static const Duration tiempoParaConfirmar = Duration(milliseconds: 800);

  /// Si sigue mal, se repite el aviso cada tanto (no más seguido).
  static const Duration repetirAviso = Duration(seconds: 12);

  /// Suavizado: las sacudidas de los pasos duran menos que esto.
  static const double constanteTiempo = 0.6; // segundos

  static const String textoMuyAbajo =
      'Levanta un poco el teléfono: estoy mirando el suelo.';
  static const String textoMuyArriba =
      'Baja un poco el teléfono: estoy mirando muy arriba.';
  static const String textoBien = 'Así está bien.';

  // --- Estado ---
  double? _gx, _gy, _gz; // gravedad suavizada
  DateTime? _ultimaLectura;
  _Zona _zona = _Zona.bien;
  DateTime? _desde; // desde cuándo está en la zona actual
  _Zona? _avisada; // la última zona mala que se avisó
  DateTime? _ultimoAviso;
  bool _pendienteBien = false;

  /// Ángulo de la cámara en grados, o null si aún no hay lecturas.
  double? get angulo {
    final x = _gx, y = _gy, z = _gz;
    if (x == null || y == null || z == null) return null;
    return anguloCamara(x, y, z);
  }

  /// true si la cámara mira el camino (o si aún no se sabe).
  bool get bienOrientada => _zona == _Zona.bien;

  void procesar(double x, double y, double z, DateTime ahora) {
    final anterior = _ultimaLectura;
    _ultimaLectura = ahora;
    if (_gx == null || anterior == null) {
      _gx = x;
      _gy = y;
      _gz = z;
    } else {
      final dt = ahora.difference(anterior).inMicroseconds / 1e6;
      final a = dt <= 0 ? 0.0 : (dt / (constanteTiempo + dt));
      _gx = _gx! + a * (x - _gx!);
      _gy = _gy! + a * (y - _gy!);
      _gz = _gz! + a * (z - _gz!);
    }

    final ang = angulo;
    if (ang == null) return;
    final nueva = _clasificar(ang);
    if (nueva != _zona) {
      _zona = nueva;
      _desde = ahora;
    }
  }

  /// Con histéresis: para volver a "bien" hay que entrar [margen] grados.
  _Zona _clasificar(double ang) {
    switch (_zona) {
      case _Zona.muyAbajo:
        if (ang < limiteAbajo + margen) return _Zona.muyAbajo;
      case _Zona.muyArriba:
        if (ang > limiteArriba - margen) return _Zona.muyArriba;
      case _Zona.bien:
        break;
    }
    if (ang < limiteAbajo) return _Zona.muyAbajo;
    if (ang > limiteArriba) return _Zona.muyArriba;
    return _Zona.bien;
  }

  /// Lo que hay que decir ahora, o null. Al devolver un mensaje, lo da por dicho.
  String? mensaje(DateTime ahora) {
    final desde = _desde;
    if (desde == null) return null;
    final tiempo = ahora.difference(desde);

    if (_zona == _Zona.bien) {
      if (_pendienteBien && tiempo >= tiempoParaConfirmar) {
        _pendienteBien = false;
        _avisada = null;
        return textoBien;
      }
      return null;
    }

    if (tiempo < tiempoParaAvisar) return null;
    final ultimo = _ultimoAviso;
    if (_avisada == _zona && ultimo != null && ahora.difference(ultimo) < repetirAviso) {
      return null;
    }
    _avisada = _zona;
    _ultimoAviso = ahora;
    _pendienteBien = true;
    return _zona == _Zona.muyAbajo ? textoMuyAbajo : textoMuyArriba;
  }

  void reiniciar() {
    _gx = _gy = _gz = null;
    _ultimaLectura = null;
    _zona = _Zona.bien;
    _desde = null;
    _avisada = null;
    _ultimoAviso = null;
    _pendienteBien = false;
  }
}

enum _Zona { bien, muyAbajo, muyArriba }

/// Ángulo de la cámara trasera sobre el horizonte, en grados, a partir de la
/// lectura del acelerómetro (que en reposo apunta hacia arriba).
///
/// La cámara trasera mira hacia -Z del teléfono: con el teléfono acostado
/// boca arriba (z = +9,8) mira el suelo (-90°); de pie (z = 0) mira al frente.
double anguloCamara(double x, double y, double z) {
  final g = math.sqrt(x * x + y * y + z * z);
  if (g < 1e-6) return 0;
  final s = (-z / g).clamp(-1.0, 1.0);
  return math.asin(s) * 180 / math.pi;
}
