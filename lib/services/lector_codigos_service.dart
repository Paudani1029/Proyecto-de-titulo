import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';

import '../logica/codigo_barras.dart';

/// Contrato de cualquier motor que lea códigos de barras en una foto.
abstract class LectorCodigos {
  /// Los números de los códigos de producto que encontró (vacío si ninguno).
  Future<List<String>> leer(String rutaFoto);

  void liberar();
}

/// Lee códigos de barras con Google ML Kit, en el teléfono y sin internet.
class LectorCodigosMlKit implements LectorCodigos {
  final BarcodeScanner _ml = BarcodeScanner(formats: const [
    BarcodeFormat.ean13,
    BarcodeFormat.ean8,
    BarcodeFormat.upca,
    BarcodeFormat.upce,
  ]);

  @override
  Future<List<String>> leer(String rutaFoto) async {
    final codigos = await _ml.processImage(InputImage.fromFilePath(rutaFoto));
    return [
      for (final c in codigos)
        if (c.rawValue case final v? when v.isNotEmpty)
          c.format == BarcodeFormat.upce ? (upcEaUpcA(v) ?? v) : v,
    ];
  }

  @override
  void liberar() {
    _ml.close();
  }
}
