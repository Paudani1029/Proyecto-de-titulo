/// De dónde salen las fotos: la cámara del teléfono o Lumina Cam
/// (XIAO ESP32-S3 Sense, que las manda por Wi-Fi).
abstract class FuenteImagen {
  /// Abre la cámara. Devuelve false si no se pudo (sin permiso, sin cámara...).
  Future<bool> conectar();

  /// Toma UNA foto y devuelve la ruta del archivo JPEG, o null si falló.
  Future<String?> capturarFoto();

  void desconectar();
}

/// Una cámara que tiene linterna (la del teléfono; Lumina Cam no tiene flash).
abstract class ConLinterna {
  bool get linternaEncendida;

  /// Prende o apaga la linterna. Devuelve false si no se pudo.
  Future<bool> cambiarLinterna(bool encendida);
}
