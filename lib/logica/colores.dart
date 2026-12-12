import 'dart:math' as math;
import 'dart:typed_data';

/// Una foto achicada (unos 96 píxeles de ancho), en RGBA: 4 bytes por píxel.
/// Alcanza para saber colores y brillo, y se procesa en milisegundos.
class ImagenPequena {
  ImagenPequena(this.ancho, this.alto, this.rgba)
      : assert(rgba.length >= ancho * alto * 4);

  final int ancho;
  final int alto;
  final Uint8List rgba;

  /// Crea una imagen de un solo color (útil en las pruebas).
  factory ImagenPequena.lisa(int ancho, int alto, int r, int g, int b) {
    final datos = Uint8List(ancho * alto * 4);
    for (var i = 0; i < datos.length; i += 4) {
      datos[i] = r;
      datos[i + 1] = g;
      datos[i + 2] = b;
      datos[i + 3] = 255;
    }
    return ImagenPequena(ancho, alto, datos);
  }
}

/// Nombre de un color: [familia] sirve para agrupar ("azul") y [nombre] es
/// lo que se dice ("azul oscuro").
class ColorNombrado {
  const ColorNombrado(this.familia, this.nombre);

  final String familia;
  final String nombre;

  @override
  String toString() => nombre;
}

/// Pone nombre en español a un color RGB (0 a 255).
///
/// Usa tono, saturación y brillo (HSV), que se parecen más a cómo vemos los
/// colores que el RGB: "qué color" (tono), "qué tan vivo" (saturación) y
/// "qué tan claro" (brillo).
ColorNombrado nombrarColor(int r, int g, int b) {
  final rf = r / 255, gf = g / 255, bf = b / 255;
  final maximo = math.max(rf, math.max(gf, bf));
  final minimo = math.min(rf, math.min(gf, bf));
  final v = maximo; // brillo
  final delta = maximo - minimo;
  final s = maximo == 0 ? 0.0 : delta / maximo; // saturación

  // Sin luz suficiente todo se ve negro
  if (v < 0.16) return const ColorNombrado('negro', 'negro');

  // Poco saturado: blanco, grises o negro
  if (s < 0.16 || delta < 0.07) {
    if (v > 0.85) return const ColorNombrado('blanco', 'blanco');
    if (v > 0.62) return const ColorNombrado('gris', 'gris claro');
    if (v > 0.36) return const ColorNombrado('gris', 'gris');
    if (v > 0.22) return const ColorNombrado('gris', 'gris oscuro');
    return const ColorNombrado('negro', 'negro');
  }

  // Tono en grados (0 = rojo, 120 = verde, 240 = azul)
  double h;
  if (maximo == rf) {
    h = 60 * (((gf - bf) / delta) % 6);
  } else if (maximo == gf) {
    h = 60 * (((bf - rf) / delta) + 2);
  } else {
    h = 60 * (((rf - gf) / delta) + 4);
  }
  if (h < 0) h += 360;

  final oscuro = v < 0.42;
  final claro = v > 0.8 && s < 0.45;

  // Rojos
  if (h < 12 || h >= 345) {
    // Un rojo apagado ya se ve burdeo antes que los demás colores "oscuros"
    if (v < 0.5) return const ColorNombrado('rojo', 'burdeo');
    if (claro) return const ColorNombrado('rosado', 'rosado');
    return const ColorNombrado('rojo', 'rojo');
  }
  // Naranjos y cafés (el café es un naranjo oscuro)
  if (h < 42) {
    if (s < 0.4 && v > 0.7) return const ColorNombrado('beige', 'beige');
    if (v < 0.62) return ColorNombrado('café', v < 0.35 ? 'café oscuro' : 'café');
    if (claro) return const ColorNombrado('naranjo', 'naranjo claro');
    return const ColorNombrado('naranjo', 'naranjo');
  }
  // Amarillos
  if (h < 68) {
    if (s < 0.4 && v > 0.7) return const ColorNombrado('beige', 'beige');
    if (v < 0.55) return const ColorNombrado('verde', 'verde oliva');
    if (claro) return const ColorNombrado('amarillo', 'amarillo claro');
    return const ColorNombrado('amarillo', 'amarillo');
  }
  // Verdes
  if (h < 160) {
    if (oscuro) return const ColorNombrado('verde', 'verde oscuro');
    if (claro) return const ColorNombrado('verde', 'verde claro');
    return const ColorNombrado('verde', 'verde');
  }
  // Turquesas y celestes
  if (h < 200) {
    if (oscuro) return const ColorNombrado('verde', 'verde petróleo');
    if (v > 0.7 && s < 0.6) return const ColorNombrado('celeste', 'celeste');
    return const ColorNombrado('celeste', 'turquesa');
  }
  // Azules
  if (h < 255) {
    if (v < 0.4) return const ColorNombrado('azul', 'azul marino');
    if (v > 0.75 && s < 0.55) return const ColorNombrado('celeste', 'celeste');
    if (oscuro) return const ColorNombrado('azul', 'azul oscuro');
    return const ColorNombrado('azul', 'azul');
  }
  // Morados
  if (h < 290) {
    if (claro) return const ColorNombrado('morado', 'lila');
    if (oscuro) return const ColorNombrado('morado', 'morado oscuro');
    return const ColorNombrado('morado', 'morado');
  }
  // Fucsias y rosados
  if (oscuro) return const ColorNombrado('morado', 'morado oscuro');
  if (claro) return const ColorNombrado('rosado', 'rosado');
  return ColorNombrado('rosado', s > 0.6 ? 'fucsia' : 'rosado');
}

/// Brillo promedio de la imagen, de 0 (negro) a 255 (blanco).
double brilloPromedio(ImagenPequena img) {
  final n = img.ancho * img.alto;
  if (n == 0) return 0;
  var suma = 0.0;
  for (var i = 0; i < n * 4; i += 4) {
    suma += _luminancia(img.rgba[i], img.rgba[i + 1], img.rgba[i + 2]);
  }
  return suma / n;
}

double _luminancia(int r, int g, int b) => 0.299 * r + 0.587 * g + 0.114 * b;

/// Brillo bajo el cual el color de la foto ya no es confiable.
const double brilloPocaLuz = 55;

/// "¿De qué color es esto?": mira el CENTRO de la foto (donde el usuario
/// apunta) y dice el color principal y, si hay, el segundo.
String describirColor(ImagenPequena img) {
  // Recuadro central: 40 % del ancho y del alto
  final x0 = (img.ancho * 0.3).floor(), x1 = (img.ancho * 0.7).ceil();
  final y0 = (img.alto * 0.3).floor(), y1 = (img.alto * 0.7).ceil();

  final cuenta = <String, int>{};
  final sumas = <String, List<int>>{}; // familia -> [r, g, b]
  var total = 0;
  var brillo = 0.0;

  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      final i = (y * img.ancho + x) * 4;
      final r = img.rgba[i], g = img.rgba[i + 1], b = img.rgba[i + 2];
      final familia = nombrarColor(r, g, b).familia;
      cuenta[familia] = (cuenta[familia] ?? 0) + 1;
      final s = sumas.putIfAbsent(familia, () => [0, 0, 0]);
      s[0] += r;
      s[1] += g;
      s[2] += b;
      brillo += _luminancia(r, g, b);
      total++;
    }
  }
  if (total == 0) return 'No pude ver el color. Inténtalo de nuevo.';
  brillo /= total;

  if (brillo < 30) {
    return 'Está muy oscuro para ver el color. Prende la luz o di: '
        'prende la linterna.';
  }

  final orden = cuenta.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  // El nombre exacto sale del promedio de los píxeles de esa familia
  // ("azul" + oscuro -> "azul marino"), así un píxel raro no cambia el resultado.
  String nombreDe(String familia) {
    final s = sumas[familia]!;
    final n = cuenta[familia]!;
    return nombrarColor(s[0] ~/ n, s[1] ~/ n, s[2] ~/ n).nombre;
  }

  final principal = nombreDe(orden.first.key);
  final parte = orden.first.value / total;
  String respuesta;
  if (orden.length > 1 && orden[1].value / total >= 0.25) {
    respuesta = 'Es $principal con ${nombreDe(orden[1].key)}.';
  } else if (parte >= 0.7) {
    respuesta = 'Es $principal.';
  } else {
    respuesta = 'Es mayormente $principal.';
  }
  if (brillo < brilloPocaLuz) {
    respuesta += ' Hay poca luz, así que el color puede no ser exacto.';
  }
  return respuesta;
}

/// "¿Está prendida la luz?": brillo general y si se ve una fuente de luz.
///
/// Ojo: la cámara ajusta la exposición sola y aclara un poco las escenas
/// oscuras, por eso la respuesta es aproximada ("parece").
String responderLuz(ImagenPequena img) {
  final brillo = brilloPromedio(img);
  final n = img.ancho * img.alto;
  var muyBrillantes = 0;
  for (var i = 0; i < n * 4; i += 4) {
    if (_luminancia(img.rgba[i], img.rgba[i + 1], img.rgba[i + 2]) > 240) {
      muyBrillantes++;
    }
  }
  final hayFuente = n > 0 && muyBrillantes / n > 0.02;

  if (brillo < 35) {
    return hayFuente
        ? 'Está casi todo oscuro, pero veo un punto de luz encendido, '
            'como una lámpara o una pantalla.'
        : 'Está muy oscuro. Parece que la luz está apagada.';
  }
  if (brillo < 85) {
    return hayFuente
        ? 'Hay poca luz, pero veo una luz encendida hacia donde apunta el teléfono.'
        : 'Hay poca luz. Puede que la luz esté apagada y entre algo de claridad.';
  }
  return 'Hay buena luz. Parece que está encendida, o es de día.';
}
