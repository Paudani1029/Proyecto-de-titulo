import 'package:flutter/material.dart';

import '../logica/validaciones.dart';
import '../services/cuenta_service.dart';
import '../theme/lumina_tema.dart';
import '../widgets/lumina_widgets.dart';

/// Se abre desde el enlace del correo "¿Olvidaste tu contraseña?": Supabase ya
/// dejó la sesión iniciada y aquí se elige la contraseña nueva.
class PantallaNuevaClave extends StatefulWidget {
  const PantallaNuevaClave({super.key, required this.alTerminar});

  final VoidCallback alTerminar;

  @override
  State<PantallaNuevaClave> createState() => _PantallaNuevaClaveState();
}

class _PantallaNuevaClaveState extends State<PantallaNuevaClave> {
  final TextEditingController _clave = TextEditingController();
  final TextEditingController _repetir = TextEditingController();

  bool _intentoEnviar = false;
  bool _cargando = false;
  String? _errorServidor;

  bool get _completo => _clave.text.isNotEmpty && _repetir.text.isNotEmpty;
  String? get _errorClave => validarClave(_clave.text);
  String? get _errorRepetir =>
      _repetir.text == _clave.text ? null : 'Las contraseñas no coinciden.';

  @override
  void dispose() {
    _clave.dispose();
    _repetir.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() {
      _intentoEnviar = true;
      _errorServidor = null;
    });
    if (!_completo || _errorClave != null || _errorRepetir != null) return;

    setState(() => _cargando = true);
    try {
      await CuentaService.cambiarClave(_clave.text);
      widget.alTerminar();
    } on ErrorCuenta catch (e) {
      if (mounted) setState(() => _errorServidor = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _actualizar(String _) => setState(() {});

  @override
  Widget build(BuildContext context) {
    final c = LuminaColors.of(context);

    return ContenedorPantalla(
      padding: const EdgeInsets.fromLTRB(24, 40, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LuminaLogo(),
          const SizedBox(height: 40),
          Semantics(
            header: true,
            child: Text(
              'Contraseña nueva',
              style: estiloTexto(
                36,
                FontWeight.w800,
                c.ink,
                altura: 1.15,
                espaciado: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Escribe la contraseña que usarás desde ahora.',
            style: estiloTexto(20, FontWeight.w500, c.inkMuted, altura: 1.5),
          ),
          const SizedBox(height: 32),
          CampoLumina(
            etiqueta: 'Contraseña nueva',
            controlador: _clave,
            pista: 'Mínimo $largoMinimoClave caracteres',
            oculto: true,
            autocompletar: const [AutofillHints.newPassword],
            accionTeclado: TextInputAction.next,
            error: _intentoEnviar ? _errorClave : null,
            alCambiar: _actualizar,
          ),
          const SizedBox(height: 20),
          CampoLumina(
            etiqueta: 'Repite la contraseña',
            controlador: _repetir,
            pista: 'Escríbela otra vez',
            oculto: true,
            autocompletar: const [AutofillHints.newPassword],
            accionTeclado: TextInputAction.done,
            error: _intentoEnviar ? _errorRepetir : null,
            alCambiar: _actualizar,
          ),
          if (_errorServidor != null) ...[
            const SizedBox(height: 24),
            MensajeFormulario(texto: _errorServidor!),
          ],
          const SizedBox(height: 24),
          BotonPrimario(
            texto: _cargando ? 'Guardando…' : 'Guardar contraseña',
            onPressed: _completo && !_cargando ? _guardar : null,
          ),
        ],
      ),
    );
  }
}
