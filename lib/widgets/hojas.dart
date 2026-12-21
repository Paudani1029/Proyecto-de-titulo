import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../logica/asistente.dart';
import '../logica/velocidad_voz.dart';
import '../models/aviso_historial.dart';
import '../services/banco_pruebas.dart';
import '../logica/medicamentos.dart';
import '../services/cuenta_service.dart';
import '../services/descripcion_ia_service.dart';
import '../services/detector_onnx.dart';
import '../services/palabra_activacion_service.dart';
import '../services/preferencias_camara.dart';
import '../services/preferencias_emergencia.dart';
import '../services/pulso_proximidad.dart';
import '../services/recordatorios_service.dart';
import '../services/registro_avisos_service.dart';
import '../services/servicios_telefono.dart';
import '../services/vibrador_avisos.dart';
import '../theme/lumina_tema.dart';
import 'lumina_widgets.dart';

/// Hoja "¿Necesitas ayuda?"
Future<void> mostrarHojaAyuda(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: LuminaColors.claro.overlay,
    constraints: const BoxConstraints(maxWidth: 448),
    builder: (contexto) => const _ContenidoAyuda(),
  );
}

/// Hoja "Ajustes". [camaraVisible] se comparte con la pantalla principal.
Future<void> mostrarHojaAjustes(
  BuildContext context, {
  required ValueNotifier<bool> camaraVisible,
  required List<AvisoHistorial> historial,
  required Asistente asistente,
  required VoidCallback alActivarCamara,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: LuminaColors.claro.overlay,
    constraints: const BoxConstraints(maxWidth: 448),
    builder: (contexto) => _ContenidoAjustes(
      camaraVisible: camaraVisible,
      historial: historial,
      asistente: asistente,
      alActivarCamara: alActivarCamara,
    ),
  );
}

/// Fondo redondeado de las hojas. Pinta su propio color para que cambie al
/// instante si el usuario activa el modo oscuro con la hoja abierta.
class _HojaBase extends StatelessWidget {
  const _HojaBase({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);
    final alturaMaxima = MediaQuery.sizeOf(context).height * 0.92;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: alturaMaxima),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          boxShadow: LuminaColors.sombraHoja,
        ),
        child: SingleChildScrollView(child: child),
      ),
    );
  }
}

class _BotonCerrar extends StatelessWidget {
  const _BotonCerrar({required this.etiqueta});

  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    return Semantics(
      button: true,
      label: etiqueta,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).pop(),
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.surfaceMuted,
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.close, size: 24, color: c.ink),
        ),
      ),
    );
  }
}

class _ContenidoAyuda extends StatelessWidget {
  const _ContenidoAyuda();

  Widget _linea(LuminaColors c, String negrita, String resto) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: negrita,
              style: estiloTexto(18, FontWeight.w800, c.ink, altura: 1.5),
            ),
            TextSpan(
              text: resto,
              style: estiloTexto(18, FontWeight.w400, c.ink, altura: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    return _HojaBase(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        '¿Necesitas ayuda?',
                        style: estiloTexto(24, FontWeight.w800, c.ink),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Di “Lumina” o toca el círculo, y di una de estas frases.',
                      style: estiloTexto(18, FontWeight.w400, c.inkMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              const _BotonCerrar(etiqueta: 'Cerrar ayuda'),
            ],
          ),
          const SizedBox(height: 20),
          _linea(c, '“¿Qué tengo enfrente?”', ' describe lo que ve la cámara.'),
          _linea(c, '“¿Dónde está la botella?”', ' busca un objeto y dice dónde está.'),
          _linea(c, '“Lee esto”', ' te guía para encuadrar un texto y lo lee en voz alta.'),
          _linea(c, '“¿Qué producto es?”', ' busca el código de barras y te dice el producto. Usa la base libre Open Food Facts.'),
          _linea(c, '“¿Cuándo vence?”', ' busca solo la fecha de vencimiento.'),
          _linea(c, '“¿Cuánto cuesta?”', ' lee el precio y las ofertas, y calcula cuánto ahorras.'),
          _linea(c, '“¿Qué billete es?”', ' reconoce billetes chilenos.'),
          _linea(c, '“¿De qué color es?”', ' dice el color de lo que apuntas.'),
          _linea(c, '“¿Está prendida la luz?”', ' dice si hay luz.'),
          _linea(c, '“Prende la linterna”', ' o “apaga la linterna”.'),
          _linea(c, '“Abre la lupa”', ' amplía lo que ve la cámara (botón Lupa).'),
          _linea(c, '“¿Qué hora es?”', ' también “¿qué día es hoy?” y “¿cuánta batería queda?”.'),
          _linea(c, '“Recuérdame tomar esto a las 8”', ' con la caja del remedio frente a la cámara.'),
          _linea(c, '“¿Qué remedio es este?”', ' y “¿qué remedios tengo?”.'),
          _linea(c, '“Descríbeme con detalle”', ' describe la escena con IA (se activa en Ajustes).'),
          _linea(c, '“Auxilio”', ' avisa a tu contacto de emergencia (botón SOS). Di “cancelar” si fue sin querer.'),
          _linea(c, '“Guía mi camino”', ' activa el modo guía con avisos de obstáculos.'),
          _linea(c, '“Para”', ' termina la guía.'),
          _linea(c, '“Repite”', ' vuelve a decir el último mensaje (o toca el último mensaje).'),
          _linea(c, '“Habla más rápido”', ' o “más lento”, o “velocidad normal”. También en Ajustes.'),
          _linea(c, '“Falso aviso”', ' justo después de un aviso equivocado: queda anotado para mejorar las pruebas.'),
          const SizedBox(height: 12),
          BotonPrimario(
            texto: 'Entendido',
            altura: 56,
            tamanoTexto: 18,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

class _IconoCaja extends StatelessWidget {
  const _IconoCaja(this.icono);

  final IconData icono;

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    return Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.iconSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icono, size: 28, color: c.brand),
    );
  }
}

/// Tarjeta de un ajuste: ícono, título, descripción, interruptor y nota opcional.
class _TarjetaAjuste extends StatelessWidget {
  const _TarjetaAjuste({
    required this.icono,
    required this.titulo,
    required this.descripcion,
    required this.interruptor,
    this.nota,
  });

  final IconData icono;
  final String titulo;
  final String descripcion;
  final Widget interruptor;
  final String? nota;

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    _IconoCaja(icono),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              titulo,
                              style: estiloTexto(20, FontWeight.w800, c.ink),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            descripcion,
                            style: estiloTexto(
                              16,
                              FontWeight.w400,
                              c.inkMuted,
                              altura: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              interruptor,
            ],
          ),
          if (nota != null) ...[
            const SizedBox(height: 16),
            Container(height: 1, color: c.border),
            const SizedBox(height: 16),
            Text(
              nota!,
              style: estiloTexto(
                16,
                FontWeight.w600,
                c.inkMuted,
                altura: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ContenidoAjustes extends StatelessWidget {
  const _ContenidoAjustes({
    required this.camaraVisible,
    required this.historial,
    required this.asistente,
    required this.alActivarCamara,
  });

  final ValueNotifier<bool> camaraVisible;
  final List<AvisoHistorial> historial;
  final Asistente asistente;
  final VoidCallback alActivarCamara;

  String _hace(DateTime hora) {
    final minutos = DateTime.now().difference(hora).inMinutes;
    if (minutos < 1) return 'Ahora';
    if (minutos == 1) return 'Hace 1 minuto';
    return 'Hace $minutos minutos';
  }

  Widget _tarjetaHistorial(BuildContext context, LuminaColors c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconoCaja(Icons.history),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Historial de avisos',
                      style: estiloTexto(20, FontWeight.w800, c.ink),
                    ),
                    Text(
                      'Avisos recientes',
                      style: estiloTexto(16, FontWeight.w400, c.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (historial.isEmpty)
            Text(
              'Aún no hay avisos. Aparecerán aquí a medida que Lumina los diga.',
              style: estiloTexto(
                18,
                FontWeight.w600,
                c.inkMuted,
                altura: 1.5,
              ),
            ),
          for (var i = 0; i < historial.length; i++) ...[
            if (i > 0) Container(height: 1, color: c.border),
            Padding(
              padding: EdgeInsets.only(
                top: i == 0 ? 0 : 16,
                bottom: i == historial.length - 1 ? 0 : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _hace(historial[i].hora),
                    style: estiloTexto(
                      14,
                      FontWeight.w700,
                      i == 0 ? c.brand : c.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    historial[i].texto,
                    style: estiloTexto(
                      18,
                      FontWeight.w600,
                      c.ink,
                      altura: 1.6,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    return _HojaBase(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Ajustes',
                        style: estiloTexto(30, FontWeight.w800, c.ink),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Personaliza la aplicación para ti.',
                      style: estiloTexto(18, FontWeight.w400, c.inkMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              const _BotonCerrar(etiqueta: 'Cerrar ajustes'),
            ],
          ),
          const SizedBox(height: 24),

          // Modo oscuro
          _TarjetaAjuste(
            icono: Icons.dark_mode,
            titulo: 'Modo oscuro',
            descripcion: 'Reduce el brillo de la pantalla.',
            interruptor: ValueListenableBuilder<bool>(
              valueListenable: modoOscuro,
              builder: (context, activo, _) {
                return LuminaToggle(
                  activo: activo,
                  etiqueta: 'Activar modo oscuro',
                  onCambio: () => modoOscuro.value = !activo,
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Ver la cámara
          _TarjetaAjuste(
            icono: Icons.photo_camera,
            titulo: 'Ver la cámara',
            descripcion: 'Muestra lo que está observando.',
            nota: 'Al activarla, la imagen aparecerá en la pantalla principal.',
            interruptor: ValueListenableBuilder<bool>(
              valueListenable: camaraVisible,
              builder: (context, activa, _) {
                return LuminaToggle(
                  activo: activa,
                  etiqueta: 'Mostrar lo que ve la cámara',
                  onCambio: () {
                    if (!activa) {
                      camaraVisible.value = true;
                      Navigator.of(context).pop();
                      alActivarCamara();
                    } else {
                      camaraVisible.value = false;
                    }
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Qué cámara usar: teléfono o Lumina Cam
          _TarjetaCamara(asistente: asistente),
          const SizedBox(height: 16),

          // Remedios
          const _TarjetaRemedios(),
          const SizedBox(height: 16),

          // Velocidad de la voz
          _TarjetaVelocidadVoz(asistente: asistente),
          const SizedBox(height: 16),

          // Activar con el nombre
          _TarjetaAjuste(
            icono: Icons.record_voice_over,
            titulo: 'Responder a “Lumina”',
            descripcion: 'Di “Lumina” o “Lumi” para hablar sin tocar la '
                'pantalla.',
            nota: 'Escucha solo con la aplicación abierta. Reconoce el nombre '
                'dentro del teléfono: ese audio no se guarda ni se envía. '
                'Gasta algo más de batería.',
            interruptor: ValueListenableBuilder<bool>(
              valueListenable: activarConNombre,
              builder: (context, activo, _) {
                return LuminaToggle(
                  activo: activo,
                  etiqueta: 'Responder al nombre Lumina',
                  onCambio: () => activarConNombre.value = !activo,
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Descripción con IA
          _TarjetaAjuste(
            icono: Icons.auto_awesome,
            titulo: 'Descripción con IA',
            descripcion: 'Con “descríbeme con detalle”, describe la escena '
                'de forma más completa.',
            nota: 'Envía la foto por internet a Supabase y a Anthropic (Claude) '
                'para analizarla. No se guarda en la aplicación. Necesita '
                'internet y haber iniciado sesión.',
            interruptor: ValueListenableBuilder<bool>(
              valueListenable: usarDescripcionIa,
              builder: (context, activo, _) {
                return LuminaToggle(
                  activo: activo,
                  etiqueta: 'Usar descripción con IA',
                  onCambio: () => usarDescripcionIa.value = !activo,
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Contacto de emergencia (SOS y caídas)
          const _TarjetaEmergencia(),
          const SizedBox(height: 16),

          // Detección de caídas
          _TarjetaAjuste(
            icono: Icons.personal_injury,
            titulo: 'Detectar caídas',
            descripcion: 'Si te caes, pregunta si estás bien y, si no '
                'respondes, avisa a tu contacto.',
            nota: 'Funciona con la aplicación abierta. Si el teléfono se cae '
                'solo, también puede preguntar: responde “estoy bien”.',
            interruptor: ValueListenableBuilder<bool>(
              valueListenable: detectarCaidas,
              builder: (context, activo, _) {
                return LuminaToggle(
                  activo: activo,
                  etiqueta: 'Detectar caídas',
                  onCambio: () => detectarCaidas.value = !activo,
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Vibración con los avisos de peligro
          _TarjetaAjuste(
            icono: Icons.edgesensor_high,
            titulo: 'Vibrar con los avisos',
            descripcion: 'Cada aviso vibra distinto, para sentirlo aunque '
                'haya ruido. Escalera: tres largas. Vehículo cerca: cinco '
                'rápidas. Obstáculo: dos cortas. Puerta: una corta. '
                'Semáforo en rojo: dos largas. En verde: una larga.',
            interruptor: ValueListenableBuilder<bool>(
              valueListenable: vibracionAvisos,
              builder: (context, activo, _) {
                return LuminaToggle(
                  activo: activo,
                  etiqueta: 'Vibrar con los avisos de peligro',
                  onCambio: () => vibracionAvisos.value = !activo,
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Vibración al buscar
          _TarjetaAjuste(
            icono: Icons.vibration,
            titulo: 'Vibrar al buscar',
            descripcion: 'Vibra más rápido mientras más cerca estés del objeto.',
            interruptor: ValueListenableBuilder<bool>(
              valueListenable: vibracionBusqueda,
              builder: (context, activo, _) {
                return LuminaToggle(
                  activo: activo,
                  etiqueta: 'Vibrar al buscar un objeto',
                  onCambio: () => vibracionBusqueda.value = !activo,
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Pitido al buscar
          _TarjetaAjuste(
            icono: Icons.graphic_eq,
            titulo: 'Pitido al buscar',
            descripcion: 'Suena más rápido al acercarte. '
                'Agudo si está al frente, grave si está a un lado.',
            interruptor: ValueListenableBuilder<bool>(
              valueListenable: pitidoBusqueda,
              builder: (context, activo, _) {
                return LuminaToggle(
                  activo: activo,
                  etiqueta: 'Pitido al buscar un objeto',
                  onCambio: () => pitidoBusqueda.value = !activo,
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Historial
          _tarjetaHistorial(context, c),
          const SizedBox(height: 16),

          // Comparar modelos de detección (herramienta de desarrollo)
          const _TarjetaBanco(),
          const SizedBox(height: 16),

          // Avisos marcados como falsos en las pruebas en la calle
          const _TarjetaRegistroAvisos(),
          const SizedBox(height: 16),

          // Cuenta
          const _TarjetaCuenta(),
        ],
      ),
    );
  }
}

/// Muestra con qué correo se entró y permite cerrar la sesión.
/// Velocidad de la voz: dos botones grandes en vez de un deslizador, que con
/// TalkBack es difícil de mover. Cada cambio se confirma con la voz nueva.
class _TarjetaVelocidadVoz extends StatelessWidget {
  const _TarjetaVelocidadVoz({required this.asistente});

  final Asistente asistente;

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    Widget boton(String texto, IconData icono, int paso, bool habilitado) {
      return Expanded(
        child: OutlinedButton.icon(
          onPressed: habilitado ? () => asistente.cambiarVoz(paso) : null,
          icon: Icon(icono, size: 26),
          label: Text(texto, style: estiloTexto(18, FontWeight.w800, c.brandStrong)),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(64),
            foregroundColor: c.brandStrong,
            side: BorderSide(color: c.brandBorder, width: 2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: ValueListenableBuilder<int>(
        valueListenable: nivelVoz,
        builder: (context, nivel, _) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _IconoCaja(Icons.speed),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            'Velocidad de la voz',
                            style: estiloTexto(20, FontWeight.w800, c.ink),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Ahora: ${nivelVozActual.nombre}',
                          style: estiloTexto(16, FontWeight.w600, c.inkMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  boton('Más lenta', Icons.remove, -1, nivel > 0),
                  const SizedBox(width: 12),
                  boton('Más rápida', Icons.add, 1,
                      nivel < nivelesVoz.length - 1),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'También puedes decir: “habla más rápido”, “más lento” o '
                '“velocidad normal”.',
                style: estiloTexto(16, FontWeight.w600, c.inkMuted, altura: 1.5),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TarjetaCuenta extends StatefulWidget {
  const _TarjetaCuenta();

  @override
  State<_TarjetaCuenta> createState() => _TarjetaCuentaState();
}

class _TarjetaCuentaState extends State<_TarjetaCuenta> {
  bool _saliendo = false;

  Future<void> _cerrarSesion() async {
    setState(() => _saliendo = true);
    final navegador = Navigator.of(context);
    final avisos = ScaffoldMessenger.of(context);
    try {
      // La raíz de la app escucha el cierre de sesión y vuelve al login.
      await CuentaService.cerrarSesion();
      navegador.pop();
    } on ErrorCuenta catch (e) {
      avisos.showSnackBar(SnackBar(content: Text(e.mensaje)));
      if (mounted) setState(() => _saliendo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);
    final colorSalir = Theme.of(context).colorScheme.error;
    final correo = CuentaService.usuario?.email;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconoCaja(Icons.person),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tu cuenta',
                      style: estiloTexto(20, FontWeight.w800, c.ink),
                    ),
                    if (correo != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        correo,
                        style: estiloTexto(16, FontWeight.w400, c.inkMuted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _saliendo ? null : _cerrarSesion,
            icon: const Icon(Icons.logout),
            label: Text(_saliendo ? 'Cerrando sesión…' : 'Cerrar sesión'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              foregroundColor: colorSalir,
              side: BorderSide(color: colorSalir, width: 2),
              textStyle: estiloTexto(18, FontWeight.w700, colorSalir),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Banco de pruebas: elegir modelo y acelerador, y ver tiempos y temperatura.
/// Es una herramienta de desarrollo para comparar modelos en el teléfono real.
class _TarjetaBanco extends StatelessWidget {
  const _TarjetaBanco();

  Widget _opcion<T>(
    LuminaColors c, {
    required String texto,
    required T valor,
    required T actual,
    required ValueChanged<T> alElegir,
  }) {
    final elegido = valor == actual;
    return Semantics(
      button: true,
      selected: elegido,
      child: Material(
        color: elegido ? c.brand : c.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => alElegir(valor),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: elegido ? c.brand : c.border),
            ),
            child: Text(
              texto,
              style: estiloTexto(
                16,
                FontWeight.w700,
                elegido ? c.onBrand : c.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);
    final banco = BancoPruebas.instancia;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: ValueListenableBuilder<ConfigDeteccion>(
        valueListenable: configDeteccion,
        builder: (context, config, _) {
          void cambiar(ConfigDeteccion nueva) {
            if (nueva == configDeteccion.value) return;
            configDeteccion.value = nueva;
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _IconoCaja(Icons.speed),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Banco de pruebas',
                          style: estiloTexto(20, FontWeight.w800, c.ink),
                        ),
                        Text(
                          'Compara modelos de detección.',
                          style: estiloTexto(16, FontWeight.w400, c.inkMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Modelo', style: estiloTexto(16, FontWeight.w700, c.inkMuted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in ModeloDeteccion.values)
                    _opcion<ModeloDeteccion>(
                      c,
                      texto: m.nombre,
                      valor: m,
                      actual: config.modelo,
                      alElegir: (v) =>
                          cambiar(ConfigDeteccion(v, config.acelerador)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Acelerador',
                  style: estiloTexto(16, FontWeight.w700, c.inkMuted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in Acelerador.values)
                    _opcion<Acelerador>(
                      c,
                      texto: a.nombre,
                      valor: a,
                      actual: config.acelerador,
                      alElegir: (v) => cambiar(ConfigDeteccion(config.modelo, v)),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Container(height: 1, color: c.border),
              const SizedBox(height: 16),
              ValueListenableBuilder<ResumenBanco?>(
                valueListenable: banco.resumen,
                builder: (context, r, _) {
                  return Text(
                    r?.texto ??
                        'Sin mediciones todavía. Activa el modo guía y espera '
                            'unos segundos.',
                    style: estiloTexto(16, FontWeight.w600, c.ink, altura: 1.5),
                  );
                },
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: banco.reiniciar,
                child: Text(
                  'Reiniciar mediciones',
                  style: estiloTexto(16, FontWeight.w700, c.brand),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Elegir la cámara: la del teléfono o Lumina Cam (XIAO ESP32S3 Sense).
class _TarjetaCamara extends StatefulWidget {
  const _TarjetaCamara({required this.asistente});

  final Asistente asistente;

  @override
  State<_TarjetaCamara> createState() => _TarjetaCamaraState();
}

class _TarjetaCamaraState extends State<_TarjetaCamara> {
  final TextEditingController _ip = TextEditingController();
  String? _errorIp;

  static final RegExp _formatoIp = RegExp(
    r'^((25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(25[0-5]|2[0-4]\d|1?\d?\d)$',
  );

  @override
  void initState() {
    super.initState();
    _ip.text = ipCamaraEsp32.value ?? '';
  }

  @override
  void dispose() {
    _ip.dispose();
    super.dispose();
  }

  void _elegir(bool esp32) {
    unawaited(widget.asistente.usarCamara(esp32: esp32));
  }

  void _conectarIpEscrita() {
    final ip = _ip.text.trim();
    if (!_formatoIp.hasMatch(ip)) {
      setState(
        () => _errorIp = 'Revisa la dirección. Debe verse así: 192.168.4.1',
      );
      return;
    }
    setState(() => _errorIp = null);
    ipCamaraEsp32.value = ip;
    _elegir(true);
  }

  String _estado(bool prefiereEsp32) {
    final a = widget.asistente;
    if (a.cambiandoCamara) {
      return prefiereEsp32 ? 'Buscando Lumina Cam…' : 'Abriendo la cámara…';
    }
    final esp = a.camaraEsp32;
    if (esp != null) return 'Lumina Cam conectada (${esp.ip}).';
    if (prefiereEsp32) {
      return 'No encontré Lumina Cam. Estoy usando la cámara del teléfono.';
    }
    return 'Usando la cámara del teléfono.';
  }

  Widget _opcion(LuminaColors c, String texto, bool valor, bool actual) {
    final elegido = valor == actual;
    return Expanded(
      child: Semantics(
        button: true,
        selected: elegido,
        child: Material(
          color: elegido ? c.brand : c.surface,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.asistente.cambiandoCamara
                ? null
                : () => _elegir(valor),
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: elegido ? c.brand : c.border,
                  width: 2,
                ),
              ),
              child: Text(
                texto,
                textAlign: TextAlign.center,
                style: estiloTexto(
                  18,
                  FontWeight.w800,
                  elegido ? c.onBrand : c.ink,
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
    final c = LuminaColors.of(context);

    return ListenableBuilder(
      listenable: Listenable.merge([widget.asistente, usarCamaraEsp32]),
      builder: (context, _) {
        final prefiereEsp32 = usarCamaraEsp32.value;
        final sinConectar = prefiereEsp32 &&
            widget.asistente.camaraEsp32 == null &&
            !widget.asistente.cambiandoCamara;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: c.surfaceMuted,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _IconoCaja(Icons.videocam),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cámara',
                          style: estiloTexto(20, FontWeight.w800, c.ink),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Elige con qué cámara mira Lumina.',
                          style: estiloTexto(
                            16,
                            FontWeight.w400,
                            c.inkMuted,
                            altura: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _opcion(c, 'Teléfono', false, prefiereEsp32),
                  const SizedBox(width: 12),
                  _opcion(c, 'Lumina Cam', true, prefiereEsp32),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _estado(prefiereEsp32),
                  style: estiloTexto(
                    16,
                    FontWeight.w700,
                    c.inkMuted,
                    altura: 1.3,
                  ),
                ),
              ),
              if (sinConectar) ...[
                const SizedBox(height: 12),
                BotonPrimario(
                  texto: 'Buscar de nuevo',
                  altura: 56,
                  tamanoTexto: 18,
                  onPressed: () => _elegir(true),
                ),
                const SizedBox(height: 20),
                CampoLumina(
                  etiqueta: 'O escribe su dirección IP',
                  controlador: _ip,
                  pista: '192.168.4.1',
                  teclado:
                      const TextInputType.numberWithOptions(decimal: true),
                  accionTeclado: TextInputAction.done,
                  error: _errorIp,
                ),
                const SizedBox(height: 12),
                BotonPrimario(
                  texto: 'Conectar',
                  altura: 56,
                  tamanoTexto: 18,
                  onPressed: _conectarIpEscrita,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}


/// Contacto de emergencia: a quién avisar con "auxilio", el botón SOS o una caída.
class _TarjetaEmergencia extends StatefulWidget {
  const _TarjetaEmergencia();

  @override
  State<_TarjetaEmergencia> createState() => _TarjetaEmergenciaState();
}

class _TarjetaEmergenciaState extends State<_TarjetaEmergencia> {
  final TextEditingController _nombre =
      TextEditingController(text: nombreContactoEmergencia.value);
  final TextEditingController _telefono =
      TextEditingController(text: telefonoContactoEmergencia.value);
  String? _errorTelefono;
  String? _resultado;
  bool _exito = false;
  bool _guardando = false;

  @override
  void dispose() {
    _nombre.dispose();
    _telefono.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final numero = normalizarTelefono(_telefono.text);
    if (numero == null) {
      setState(() {
        _errorTelefono = 'Revisa el número. Por ejemplo: 9 1234 5678';
        _resultado = null;
      });
      return;
    }
    setState(() {
      _errorTelefono = null;
      _guardando = true;
    });
    nombreContactoEmergencia.value = _nombre.text.trim();
    telefonoContactoEmergencia.value = numero;
    _telefono.text = numero;

    // Los permisos se piden ahora, con calma, y no en plena emergencia
    final faltan = await ServiciosTelefonoAndroid.pedirPermisos();
    if (!mounted) return;
    setState(() {
      _guardando = false;
      _exito = faltan.isEmpty;
      _resultado = faltan.isEmpty
          ? 'Guardado. En una emergencia enviaré un mensaje con tu ubicación '
              'y llamaré a este número.'
          : 'Guardado, pero sin permiso de ${faltan.join(' ni ')}. En una '
              'emergencia tendrás que tocar Enviar o Llamar tú.';
    });
  }

  void _borrar() {
    nombreContactoEmergencia.value = '';
    telefonoContactoEmergencia.value = '';
    _nombre.clear();
    _telefono.clear();
    setState(() {
      _resultado = 'Contacto borrado.';
      _exito = false;
      _errorTelefono = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconoCaja(Icons.sos),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Contacto de emergencia',
                      style: estiloTexto(20, FontWeight.w800, c.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'A quién aviso si dices “auxilio”, tocas SOS o te caes.',
                      style: estiloTexto(16, FontWeight.w400, c.inkMuted,
                          altura: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          CampoLumina(
            etiqueta: 'Nombre',
            controlador: _nombre,
            pista: 'Por ejemplo: María',
            capitalizacion: TextCapitalization.words,
            accionTeclado: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          CampoLumina(
            etiqueta: 'Teléfono',
            controlador: _telefono,
            pista: '9 1234 5678',
            teclado: TextInputType.phone,
            accionTeclado: TextInputAction.done,
            error: _errorTelefono,
          ),
          const SizedBox(height: 12),
          BotonPrimario(
            texto: _guardando ? 'Guardando…' : 'Guardar contacto',
            altura: 56,
            tamanoTexto: 18,
            onPressed: _guardando ? () {} : _guardar,
          ),
          if (telefonoContactoEmergencia.value.isNotEmpty) ...[
            const SizedBox(height: 8),
            Center(child: EnlaceLumina(texto: 'Borrar contacto', onPressed: _borrar)),
          ],
          if (_resultado != null) ...[
            const SizedBox(height: 12),
            MensajeFormulario(texto: _resultado!, exito: _exito),
          ],
        ],
      ),
    );
  }
}


/// Recordatorios de remedios: lista, borrar y agregar a mano.
class _TarjetaRemedios extends StatefulWidget {
  const _TarjetaRemedios();

  @override
  State<_TarjetaRemedios> createState() => _TarjetaRemediosState();
}

class _TarjetaRemediosState extends State<_TarjetaRemedios> {
  final TextEditingController _nombre = TextEditingController();
  final List<HoraToma> _horas = [];
  String? _error;
  bool? _exacto;

  @override
  void initState() {
    super.initState();
    unawaited(_revisarExacto());
  }

  Future<void> _revisarExacto() async {
    final exacto = await RecordatoriosService.horarioExacto();
    if (mounted) setState(() => _exacto = exacto);
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _agregarHora() async {
    final elegida = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
      helpText: '¿A qué hora lo tomas?',
      cancelText: 'Cancelar',
      confirmText: 'Listo',
    );
    if (elegida == null) return;
    final h = HoraToma(elegida.hour, elegida.minute);
    if (_horas.contains(h)) return;
    setState(() => _horas
      ..add(h)
      ..sort());
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    if (nombre.isEmpty || _horas.isEmpty) {
      setState(() => _error = nombre.isEmpty
          ? 'Escribe el nombre del remedio.'
          : 'Agrega al menos una hora.');
      return;
    }
    final primero = medicamentos.value.isEmpty;
    await RecordatoriosService.agregar(nombre, List.of(_horas));
    if (primero) await RecordatoriosService.pedirPermiso();
    if (!mounted) return;
    setState(() {
      _error = null;
      _nombre.clear();
      _horas.clear();
    });
  }

  Widget _filaRemedio(LuminaColors c, Medicamento m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(m.nombre, style: estiloTexto(18, FontWeight.w800, c.ink)),
                  const SizedBox(height: 2),
                  Text(
                    _mayuscula(describirHoras(m.horas)),
                    style: estiloTexto(16, FontWeight.w500, c.inkMuted,
                        altura: 1.3),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            iconSize: 28,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: 'Borrar ${m.nombre}',
            icon: Icon(Icons.delete_outline, color: c.inkMuted),
            onPressed: () => RecordatoriosService.borrar(m.id),
          ),
        ],
      ),
    );
  }

  static String _mayuscula(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: ValueListenableBuilder<List<Medicamento>>(
        valueListenable: medicamentos,
        builder: (context, lista, _) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _IconoCaja(Icons.medication),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Remedios',
                          style: estiloTexto(20, FontWeight.w800, c.ink),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Te aviso a la hora de cada uno, todos los días.',
                          style: estiloTexto(16, FontWeight.w400, c.inkMuted,
                              altura: 1.3),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (lista.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Todavía no hay remedios. También puedes mostrar la caja '
                    'y decir: “recuérdame tomar esto a las 8”.',
                    style: estiloTexto(16, FontWeight.w500, c.inkMuted,
                        altura: 1.4),
                  ),
                )
              else
                for (final m in lista) _filaRemedio(c, m),
              const SizedBox(height: 8),
              CampoLumina(
                etiqueta: 'Agregar remedio',
                controlador: _nombre,
                pista: 'Por ejemplo: Paracetamol 500 mg',
                capitalizacion: TextCapitalization.words,
                accionTeclado: TextInputAction.done,
                error: _error,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final h in _horas)
                    InputChip(
                      label: Text(h.toString(),
                          style: estiloTexto(16, FontWeight.w700, c.ink)),
                      onDeleted: () => setState(() => _horas.remove(h)),
                      deleteButtonTooltipMessage: 'Quitar ${h.hablada}',
                    ),
                  ActionChip(
                    avatar: Icon(Icons.add_alarm, color: c.brand),
                    label: Text('Agregar hora',
                        style: estiloTexto(16, FontWeight.w700, c.brand)),
                    onPressed: _agregarHora,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              BotonPrimario(
                texto: 'Guardar remedio',
                altura: 56,
                tamanoTexto: 18,
                onPressed: _guardar,
              ),
              if (_exacto == false && lista.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Android puede atrasar los avisos unos minutos. Para que '
                  'suenen a la hora exacta, dale el permiso de alarmas.',
                  style: estiloTexto(16, FontWeight.w600, c.inkMuted,
                      altura: 1.4),
                ),
                const SizedBox(height: 8),
                Center(
                  child: EnlaceLumina(
                    texto: 'Permitir hora exacta',
                    onPressed: () async {
                      await RecordatoriosService.pedirHorarioExacto();
                      await _revisarExacto();
                    },
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Registro de avisos para las pruebas en la calle: cuántos hubo de cada tipo
/// y cuántos se marcaron como falsos ("falso aviso"). Se copia como tabla.
class _TarjetaRegistroAvisos extends StatelessWidget {
  const _TarjetaRegistroAvisos();

  Future<void> _copiar(BuildContext context) async {
    final avisos = ScaffoldMessenger.of(context);
    final registro = RegistroAvisosService.instancia.registro;
    if (registro.entradas.isEmpty) {
      avisos.showSnackBar(const SnackBar(content: Text('No hay avisos para copiar.')));
      return;
    }
    await Clipboard.setData(ClipboardData(text: registro.aCsv()));
    avisos.showSnackBar(const SnackBar(
      content: Text('Registro copiado. Pégalo en un correo o en una planilla.'),
    ));
  }

  Future<void> _borrar(BuildContext context) async {
    final seguro = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar el registro de avisos?'),
        content: const Text('Se borran todos los avisos anotados. No se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (seguro == true) RegistroAvisosService.instancia.borrar();
  }

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _IconoCaja(Icons.fact_check),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Registro de avisos',
                        style: estiloTexto(20, FontWeight.w800, c.ink),
                      ),
                    ),
                    Text(
                      'Para probar el modo guía. Di “falso aviso” justo '
                      'después de un aviso equivocado.',
                      style: estiloTexto(16, FontWeight.w400, c.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ValueListenableBuilder<int>(
            valueListenable: RegistroAvisosService.instancia.version,
            builder: (context, _, _) => Text(
              RegistroAvisosService.instancia.registro.resumen(),
              style: estiloTexto(16, FontWeight.w600, c.ink, altura: 1.5),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => _copiar(context),
                child: Text('Copiar registro',
                    style: estiloTexto(16, FontWeight.w700, c.brand)),
              ),
              TextButton(
                onPressed: () => _borrar(context),
                child: Text('Borrar registro',
                    style: estiloTexto(16, FontWeight.w700, c.inkMuted)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
