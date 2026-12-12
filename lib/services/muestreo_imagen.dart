import 'dart:io' show File;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../logica/colores.dart';

/// Abre una foto JPEG achicada a [ancho] píxeles (para colores y brillo no
/// hace falta más, y así se procesa en milisegundos). Null si falla.
Future<ImagenPequena?> leerImagenPequena(String ruta, {int ancho = 96}) async {
  try {
    final bytes = await File(ruta).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: ancho);
    final cuadro = await codec.getNextFrame();
    final imagen = cuadro.image;
    final datos = await imagen.toByteData(format: ui.ImageByteFormat.rawRgba);
    final resultado = datos == null
        ? null
        : ImagenPequena(imagen.width, imagen.height, datos.buffer.asUint8List());
    imagen.dispose();
    codec.dispose();
    return resultado;
  } catch (e) {
    debugPrint('No se pudo leer la imagen: $e');
    return null;
  }
}
