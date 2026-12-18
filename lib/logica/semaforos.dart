import 'dart:math' as math;

import '../models/deteccion.dart';
import 'colores.dart' show ImagenPequena;

// ---------------------------------------------------------------------------
// Semáforos en el modo guía: rojo o verde.
//
// El detector encuentra el semáforo; aquí se mira el RECORTE de la foto para ver
// qué luz está encendida. Es el aviso más delicado de la app: decir "verde" con
// el semáforo en rojo puede hacer que alguien cruce con autos pasando. Por eso:
//
//  - Nunca se dice "puedes cruzar": solo lo que se ve, y que escuche el tráfico.
//  - Solo se habla si el MISMO color se ve en varias fotos seguidas.
//  - Si hay dos semáforos con colores distintos, o algo no calza, se calla.
// ---------------------------------------------------------------------------

enum ColorSemaforo { rojo, verde, dudoso }

const String textoSemaforoRojo = 'Semáforo en rojo, espera.';
const String textoSemaforoVerde =
    'Veo el semáforo en verde. Antes de cruzar, escucha el tráfico.';
const String textoSemaforoCambioVerde =
    'El semáforo cambió a verde. Antes de cruzar, escucha el tráfico.';

/// Solo se miran semáforos más o menos al frente y no diminutos: uno chico o al
/// costado suele ser de otra calle, o de los autos.
const double semaforoMinAlto = 0.03;
const double semaforoMinX = 0.2;
const double semaforoMaxX = 0.8;

/// Cuántos semáforos, como máximo, se recortan por foto (los más grandes).
const int semaforosPorFoto = 3;

bool esSemaforoCandidato(Deteccion d) {
  final x = d.centroX;
  return d.clase == 'traffic light' &&
      d.centroY != null &&
      x != null &&
      x >= semaforoMinX &&
      x <= semaforoMaxX &&
      d.alto >= semaforoMinAlto;
}

/// Los semáforos que vale la pena recortar, del más grande al más chico.
List<Deteccion> semaforosCandidatos(List<Deteccion> detecciones) {
  final c = detecciones.where(esSemaforoCandidato).toList()
    ..sort((a, b) => b.area.compareTo(a.area));
  return c.take(semaforosPorFoto).toList();
}

/// Qué luz está encendida en el recorte de un semáforo.
///
/// Busca píxeles brillantes y de color vivo (la luz encendida; el centro de un
/// LED suele salir blanco, pero su borde conserva el color). En los semáforos
/// peatonales de Chile el rojo va arriba y el verde abajo: si el recorte es
/// vertical, la luz tiene que estar donde corresponde, o no se cree.
ColorSemaforo leerColorSemaforo(ImagenPequena img) {
  var rojos = 0, verdes = 0;
  var yRojo = 0.0, yVerde = 0.0;
  final n = img.ancho * img.alto;
  if (n == 0) return ColorSemaforo.dudoso;

  for (var y = 0; y < img.alto; y++) {
    for (var x = 0; x < img.ancho; x++) {
      final i = (y * img.ancho + x) * 4;
      final r = img.rgba[i] / 255, g = img.rgba[i + 1] / 255, b = img.rgba[i + 2] / 255;
      final maximo = math.max(r, math.max(g, b));
      final minimo = math.min(r, math.min(g, b));
      final delta = maximo - minimo;
      if (maximo < 0.55 || delta / maximo < 0.4) continue; // apagado o sin color

      double tono;
      if (maximo == r) {
        tono = 60 * (((g - b) / delta) % 6);
      } else if (maximo == g) {
        tono = 60 * ((b - r) / delta + 2);
      } else {
        tono = 60 * ((r - g) / delta + 4);
      }
      if (tono < 0) tono += 360;

      final fy = (y + 0.5) / img.alto;
      // La cámara suele ver anaranjado el LED rojo: ese naranja cuenta como rojo
      // solo si brilla como una luz encendida (la carcasa pintada de crema o
      // naranja no llega a tanto). Confundir ámbar con rojo solo hace esperar;
      // con el verde, en cambio, el rango es estricto.
      final naranjaEncendido = tono <= 32 && maximo >= 0.92;
      if (tono <= 20 || tono >= 335 || naranjaEncendido) {
        rojos++;
        yRojo += fy;
      } else if (tono >= 120 && tono <= 200) {
        // El verde de los semáforos LED tira a turquesa
        verdes++;
        yVerde += fy;
      }
    }
  }

  final minimo = math.max(3, (n * 0.015).ceil());
  final vertical = img.alto >= img.ancho * 1.3;

  if (rojos >= minimo && rojos >= verdes * 3) {
    if (vertical && yRojo / rojos > 0.6) return ColorSemaforo.dudoso;
    return ColorSemaforo.rojo;
  }
  if (verdes >= minimo && verdes >= rojos * 3) {
    if (vertical && yVerde / verdes < 0.4) return ColorSemaforo.dudoso;
    return ColorSemaforo.verde;
  }
  return ColorSemaforo.dudoso;
}

/// Junta los semáforos de UNA foto en un solo color. Si dos se contradicen
/// (uno rojo y otro verde), no se sabe cuál es el de uno: dudoso.
ColorSemaforo colorDeLaFoto(List<ColorSemaforo> colores) {
  final claros = colores.where((c) => c != ColorSemaforo.dudoso).toSet();
  return claros.length == 1 ? claros.first : ColorSemaforo.dudoso;
}

/// Sigue el semáforo foto a foto y decide cuándo hablar.
///
/// Uso: [procesar] con los colores de cada foto, luego [mensaje]; si se pudo
/// decir, [dicho]. Si no se pudo (había otro aviso), el mensaje sigue pendiente.
class VigiaSemaforo {
  /// Fotos seguidas con el mismo color para creerlo.
  static const int fotosParaConfirmar = 3;

  /// Fotos seguidas sin un color claro para olvidar lo último que se dijo
  /// (así, al llegar a otra esquina, se vuelve a avisar).
  static const int fotosParaOlvidar = 6;

  ColorSemaforo? _candidato;
  int _seguidas = 0;
  int _sinColor = 0;
  ColorSemaforo? _confirmado;
  ColorSemaforo? _anunciado;

  void procesar(List<ColorSemaforo> colores) {
    final c = colorDeLaFoto(colores);
    if (c == ColorSemaforo.dudoso) {
      _candidato = null;
      _seguidas = 0;
      _sinColor++;
      if (_sinColor >= fotosParaOlvidar) {
        _confirmado = null;
        _anunciado = null;
      }
      return;
    }
    _sinColor = 0;
    if (c == _candidato) {
      _seguidas++;
    } else {
      _candidato = c;
      _seguidas = 1;
    }
    if (_seguidas >= fotosParaConfirmar) _confirmado = c;
  }

  /// Qué decir ahora, o null si no hay nada nuevo.
  String? get mensaje {
    final c = _confirmado;
    if (c == null || c == _anunciado) return null;
    if (c == ColorSemaforo.rojo) return textoSemaforoRojo;
    return _anunciado == ColorSemaforo.rojo
        ? textoSemaforoCambioVerde
        : textoSemaforoVerde;
  }

  void dicho() => _anunciado = _confirmado;

  void reiniciar() {
    _candidato = null;
    _seguidas = 0;
    _sinColor = 0;
    _confirmado = null;
    _anunciado = null;
  }
}
