import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../logica/lector_textos.dart';

/// Contrato de cualquier motor que lea texto en una foto.
abstract class LectorTexto {
  /// Devuelve los bloques de texto de la foto (vacío si no hay texto).
  Future<List<BloqueTexto>> leer(String rutaFoto);

  void liberar();
}

/// Lee texto con Google ML Kit, en el teléfono y sin internet.
/// Reconoce el alfabeto latino: español, inglés, portugués, etc.
class LectorTextoMlKit implements LectorTexto {
  final TextRecognizer _ml = TextRecognizer(script: TextRecognitionScript.latin);

  @override
  Future<List<BloqueTexto>> leer(String rutaFoto) async {
    final resultado = await _ml.processImage(InputImage.fromFilePath(rutaFoto));
    if (resultado.blocks.isEmpty) return const [];

    var (ancho, alto) = await _tamano(rutaFoto);

    // ML Kit endereza la foto según cómo se sostuvo el teléfono (EXIF), pero el
    // archivo guarda el tamaño sin enderezar. Si las cajas no caben, está girada.
    final masDerecha = resultado.blocks
        .map((b) => b.boundingBox.right)
        .reduce((a, b) => a > b ? a : b);
    final masAbajo = resultado.blocks
        .map((b) => b.boundingBox.bottom)
        .reduce((a, b) => a > b ? a : b);
    if (masDerecha > ancho * 1.02 || masAbajo > alto * 1.02) {
      (ancho, alto) = (alto, ancho);
    }

    double x(double v) => (v / ancho).clamp(0.0, 1.0);
    double y(double v) => (v / alto).clamp(0.0, 1.0);

    return [
      for (final b in resultado.blocks)
        BloqueTexto(
          lineas: [for (final l in b.lines) l.text],
          izquierda: x(b.boundingBox.left),
          arriba: y(b.boundingBox.top),
          derecha: x(b.boundingBox.right),
          abajo: y(b.boundingBox.bottom),
        ),
    ];
  }

  /// Ancho y alto de la foto, leyendo solo la cabecera (sin decodificarla entera).
  Future<(double, double)> _tamano(String ruta) async {
    final datos = await ui.ImmutableBuffer.fromUint8List(
      await File(ruta).readAsBytes(),
    );
    final descriptor = await ui.ImageDescriptor.encoded(datos);
    final tamano = (descriptor.width.toDouble(), descriptor.height.toDouble());
    descriptor.dispose();
    datos.dispose();
    return tamano;
  }

  @override
  void liberar() {
    _ml.close();
  }
}
