import 'package:camera/camera.dart';

import 'fuente_imagen.dart';

/// Toma fotos con la cámara trasera del teléfono.
class FuenteImagenTelefono implements FuenteImagen, ConLinterna {
  CameraController? _controller;
  bool _linterna = false;

  /// Para mostrar la vista previa en pantalla (Ajustes -> Ver la cámara).
  CameraController? get controller => _controller;

  @override
  bool get linternaEncendida => _linterna;

  @override
  Future<bool> conectar() async {
    try {
      final camaras = await availableCameras();
      if (camaras.isEmpty) return false;

      final trasera = camaras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => camaras.first,
      );

      final controlador = CameraController(
        trasera,
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await controlador.initialize(); // también pide el permiso de cámara
      // Sin flash automático: con poca luz destellaría en cada foto (una cada
      // segundo). Para iluminar está la linterna, que queda prendida fija.
      try {
        await controlador.setFlashMode(FlashMode.off);
      } catch (_) {}
      _controller = controlador;
      _linterna = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> cambiarLinterna(bool encendida) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return false;
    try {
      await c.setFlashMode(encendida ? FlashMode.torch : FlashMode.off);
      _linterna = encendida;
      return true;
    } catch (_) {
      return false; // el teléfono no tiene flash
    }
  }

  @override
  Future<String?> capturarFoto() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || c.value.isTakingPicture) {
      return null;
    }
    try {
      final foto = await c.takePicture();
      return foto.path;
    } catch (_) {
      return null;
    }
  }

  @override
  void desconectar() {
    _controller?.dispose();
    _controller = null;
    _linterna = false;
  }
}
