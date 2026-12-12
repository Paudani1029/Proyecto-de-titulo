import 'dart:async';
import 'dart:io' show File;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../logica/asistente.dart';
import '../theme/lumina_tema.dart';

/// Cómo se pintan los colores en la lupa. Las personas con baja visión suelen
/// leer mejor con alto contraste o con letras claras sobre fondo oscuro.
enum FiltroLupa {
  normal('Colores normales', null),
  contraste('Alto contraste', <double>[
    // Gris con el doble de contraste: (gris - 128) * 2 + 128
    0.598, 1.174, 0.228, 0, -128,
    0.598, 1.174, 0.228, 0, -128,
    0.598, 1.174, 0.228, 0, -128,
    0, 0, 0, 1, 0,
  ]),
  invertido('Blanco sobre negro', <double>[
    // Lo mismo, pero invertido: la hoja queda negra y la letra blanca
    -0.598, -1.174, -0.228, 0, 383,
    -0.598, -1.174, -0.228, 0, 383,
    -0.598, -1.174, -0.228, 0, 383,
    0, 0, 0, 1, 0,
  ]),
  amarillo('Amarillo sobre negro', <double>[
    -0.598, -1.174, -0.228, 0, 383,
    -0.598, -1.174, -0.228, 0, 383,
    0, 0, 0, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  const FiltroLupa(this.nombre, this.matriz);

  final String nombre;
  final List<double>? matriz;

  FiltroLupa get siguiente => values[(index + 1) % values.length];
}

/// Lupa: muestra la cámara en grande, con zoom, filtros de color, linterna,
/// y permite "congelar" la imagen para leerla con calma (pellizcar para ampliar).
class PantallaLupa extends StatefulWidget {
  const PantallaLupa({super.key, required this.asistente});

  final Asistente asistente;

  @override
  State<PantallaLupa> createState() => _PantallaLupaState();
}

class _PantallaLupaState extends State<PantallaLupa> {
  static const List<double> _zooms = [1, 1.5, 2, 3, 4, 6];

  int _zoom = 2; // empieza en 2x
  FiltroLupa _filtro = FiltroLupa.normal;
  bool _congelando = false;
  String? _fotoCongelada; // archivo de la foto (cámara del teléfono)
  Uint8List? _bytesCongelados; // foto de Lumina Cam
  bool _prendioLinterna = false;
  final TransformationController _transformacion = TransformationController();

  Asistente get _a => widget.asistente;
  bool get _congelada => _fotoCongelada != null || _bytesCongelados != null;
  double get _escala => _zooms[_zoom];

  @override
  void initState() {
    super.initState();
    _a.lupaAbierta = true;
  }

  @override
  void dispose() {
    _a.lupaAbierta = false;
    if (_prendioLinterna && _a.linternaEncendida) {
      unawaited(_a.cambiarLinterna(false, hablar: false));
    }
    _borrarFoto();
    _transformacion.dispose();
    super.dispose();
  }

  void _borrarFoto() {
    final ruta = _fotoCongelada;
    _fotoCongelada = null;
    _bytesCongelados = null;
    if (ruta != null) {
      File(ruta).delete().catchError((_) => File(ruta));
    }
  }

  void _cambiarZoom(int paso) {
    final nuevo = (_zoom + paso).clamp(0, _zooms.length - 1);
    if (nuevo == _zoom) return;
    setState(() => _zoom = nuevo);
    _anunciar('Zoom ${_textoZoom(_escala)}');
  }

  String _textoZoom(double z) =>
      z == z.roundToDouble() ? '${z.toInt()} veces' : '${z.toString()} veces';

  void _cambiarFiltro() {
    setState(() => _filtro = _filtro.siguiente);
    _anunciar(_filtro.nombre);
  }

  Future<void> _alternarCongelar() async {
    if (_congelada) {
      setState(_borrarFoto);
      _anunciar('Imagen en vivo');
      return;
    }
    if (_congelando) return;

    final esp32 = _a.camaraEsp32;
    if (esp32 != null) {
      final bytes = esp32.ultimaFoto.value;
      if (bytes == null) return;
      setState(() => _bytesCongelados = bytes);
    } else {
      setState(() => _congelando = true);
      final ruta = await _a.fotoParaLupa();
      if (!mounted) {
        if (ruta != null) File(ruta).delete().catchError((_) => File(ruta));
        return;
      }
      setState(() {
        _congelando = false;
        _fotoCongelada = ruta;
      });
      if (ruta == null) {
        _anunciar('No pude tomar la foto');
        return;
      }
    }
    _transformacion.value = Matrix4.identity();
    _anunciar('Imagen congelada. Pellizca la pantalla para ampliar');
  }

  Future<void> _alternarLinterna() async {
    final encender = !_a.linternaEncendida;
    await _a.cambiarLinterna(encender, hablar: false);
    if (!mounted) return;
    if (encender) _prendioLinterna = _a.linternaEncendida;
    setState(() {});
    _anunciar(_a.linternaEncendida ? 'Linterna encendida' : 'Linterna apagada');
  }

  void _anunciar(String texto) {
    final vista = View.of(context);
    SemanticsService.sendAnnouncement(vista, texto, TextDirection.ltr);
  }

  // ------------------------------------------------------------------
  // Interfaz
  // ------------------------------------------------------------------

  Widget _conFiltro(Widget imagen) {
    final m = _filtro.matriz;
    return m == null ? imagen : ColorFiltered(colorFilter: ColorFilter.matrix(m), child: imagen);
  }

  /// Imagen en vivo, ampliada desde el centro.
  Widget _vivo() {
    final esp32 = _a.camaraEsp32;
    Widget imagen;
    if (esp32 != null) {
      imagen = ValueListenableBuilder<Uint8List?>(
        valueListenable: esp32.ultimaFoto,
        builder: (context, foto, _) => foto == null
            ? _mensaje('Esperando la imagen de Lumina Cam…')
            : Image.memory(foto, fit: BoxFit.cover, gaplessPlayback: true),
      );
    } else {
      final c = _a.controladorCamara;
      if (c == null || !c.value.isInitialized) {
        return _mensaje('Abriendo la cámara…');
      }
      imagen = FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 100,
          height: 100 * c.value.aspectRatio,
          child: CameraPreview(c),
        ),
      );
    }
    return ClipRect(
      child: Transform.scale(scale: _escala, child: _conFiltro(imagen)),
    );
  }

  /// Foto congelada: se puede pellizcar para ampliar y arrastrar para moverla.
  Widget _congeladaVista() {
    final imagen = _bytesCongelados != null
        ? Image.memory(_bytesCongelados!, fit: BoxFit.contain)
        : Image.file(File(_fotoCongelada!), fit: BoxFit.contain);
    return InteractiveViewer(
      transformationController: _transformacion,
      minScale: 1,
      maxScale: 10,
      child: SizedBox.expand(child: _conFiltro(imagen)),
    );
  }

  Widget _mensaje(String texto) => Center(
        child: Text(
          texto,
          textAlign: TextAlign.center,
          style: estiloTexto(20, FontWeight.w700, Colors.white),
        ),
      );

  Widget _boton({
    required IconData icono,
    required String etiqueta,
    required VoidCallback? onTap,
    bool activo = false,
  }) {
    final color = activo ? const Color(0xFF111820) : Colors.white;
    return Expanded(
      child: Semantics(
        button: true,
        selected: activo,
        label: etiqueta,
        excludeSemantics: true,
        child: Material(
          color: activo ? const Color(0xFFFFD84D) : const Color(0xFF26313D),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 84),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icono, size: 34, color: color),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        etiqueta,
                        style: estiloTexto(16, FontWeight.w800, color),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _a,
          builder: (context, _) {
            final estado = _congelada
                ? 'Congelada · ${_filtro.nombre}'
                : 'Zoom ${_escala == _escala.roundToDouble() ? _escala.toInt() : _escala}x · ${_filtro.nombre}';
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      Icon(Icons.search, color: Colors.white, size: 30),
                      const SizedBox(width: 8),
                      Text(
                        'Lupa',
                        style: estiloTexto(24, FontWeight.w800, Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          estado,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: estiloTexto(16, FontWeight.w700,
                              const Color(0xFFFFD84D)),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Semantics(
                    label: _congelada
                        ? 'Imagen congelada. Pellizca para ampliar'
                        : 'Imagen de la cámara ampliada',
                    image: true,
                    child: Container(
                      width: double.infinity,
                      color: LuminaColors.camera,
                      child: _congelando
                          ? _mensaje('Tomando la foto…')
                          : _congelada
                              ? _congeladaVista()
                              : _vivo(),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: Row(
                    children: [
                      _boton(
                        icono: Icons.zoom_out,
                        etiqueta: 'Menos',
                        onTap: _congelada || _zoom == 0
                            ? null
                            : () => _cambiarZoom(-1),
                      ),
                      const SizedBox(width: 8),
                      _boton(
                        icono: Icons.zoom_in,
                        etiqueta: 'Más',
                        onTap: _congelada || _zoom == _zooms.length - 1
                            ? null
                            : () => _cambiarZoom(1),
                      ),
                      const SizedBox(width: 8),
                      _boton(
                        icono: Icons.contrast,
                        etiqueta: 'Colores',
                        onTap: _cambiarFiltro,
                        activo: _filtro != FiltroLupa.normal,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Row(
                    children: [
                      _boton(
                        icono: _congelada ? Icons.play_arrow : Icons.pause,
                        etiqueta: _congelada ? 'En vivo' : 'Congelar',
                        onTap: _alternarCongelar,
                        activo: _congelada,
                      ),
                      const SizedBox(width: 8),
                      if (_a.tieneLinterna) ...[
                        _boton(
                          icono: _a.linternaEncendida
                              ? Icons.flashlight_on
                              : Icons.flashlight_off,
                          etiqueta: 'Linterna',
                          onTap: _alternarLinterna,
                          activo: _a.linternaEncendida,
                        ),
                        const SizedBox(width: 8),
                      ],
                      _boton(
                        icono: Icons.close,
                        etiqueta: 'Cerrar',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
