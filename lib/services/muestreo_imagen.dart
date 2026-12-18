import 'dart:io' show File;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../logica/colores.dart';
import '../models/deteccion.dart';

/// Abre una foto JPEG achicada a [ancho] píxeles (para colores y brillo no
/// hace falta más, y así se procesa en milisegundos). Null si falla.
/// Recorta de la foto cada objeto de [objetos] (con un pequeño margen), a buena
/// resolución: un semáforo lejano ocupa pocos píxeles. Lista vacía si falla.
Future<List<ImagenPequena>> leerRecortes(
  String ruta,
  List<Deteccion> objetos, {
  int anchoMaximo = 1600,
  double margen = 0.1,
}) async {
  if (objetos.isEmpty) return const [];
  try {
    final bytes = await File(ruta).readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final achicar = descriptor.width > anchoMaximo;
    final codec = await descriptor.instantiateCodec(
      targetWidth: achicar ? anchoMaximo : null,
    );
    final cuadro = await codec.getNextFrame();
    final imagen = cuadro.image;
    final datos = await imagen.toByteData(format: ui.ImageByteFormat.rawRgba);
    final w = imagen.width, h = imagen.height;
    imagen.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    if (datos == null) return const [];
    final rgba = datos.buffer.asUint8List();

    final recortes = <ImagenPequena>[];
    for (final o in objetos) {
      final cx = o.centroX, cy = o.centroY;
      if (cx == null || cy == null) continue;
      final mx = o.ancho * margen, my = o.alto * margen;
      final x0 = ((cx - o.ancho / 2 - mx) * w).floor().clamp(0, w - 1);
      final x1 = ((cx + o.ancho / 2 + mx) * w).ceil().clamp(x0 + 1, w);
      final y0 = ((cy - o.alto / 2 - my) * h).floor().clamp(0, h - 1);
      final y1 = ((cy + o.alto / 2 + my) * h).ceil().clamp(y0 + 1, h);
      final rw = x1 - x0, rh = y1 - y0;
      final salida = Uint8List(rw * rh * 4);
      for (var y = 0; y < rh; y++) {
        final desde = ((y0 + y) * w + x0) * 4;
        salida.setRange(y * rw * 4, (y + 1) * rw * 4, rgba, desde);
      }
      recortes.add(ImagenPequena(rw, rh, salida));
    }
    return recortes;
  } catch (e) {
    debugPrint('No se pudo recortar la imagen: $e');
    return const [];
  }
}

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
