import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/interprete_comandos.dart';
import 'package:lumina/logica/velocidad_voz.dart';
import 'package:lumina/main.dart';
import 'package:lumina/screens/pantalla_bienvenida.dart';
import 'package:lumina/screens/pantalla_guia.dart';
import 'package:lumina/screens/pantalla_nueva_clave.dart';
import 'package:lumina/theme/lumina_tema.dart';
import 'package:lumina/widgets/lumina_widgets.dart';

import 'ayuda_supabase.dart';

Widget _app(Widget pantalla) =>
    MaterialApp(theme: construirTema(oscuro: false), home: pantalla);

/// Pautas automáticas de Flutter: áreas táctiles de 48x48 (Android), todo lo
/// que se toca tiene nombre, y contraste de texto suficiente.
Future<void> _cumplePautas(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  setUpAll(iniciarSupabaseDePrueba);

  group('TalkBack', () {
    testWidgets('el campo se anuncia con su nombre, no con la pista gris',
        (tester) async {
      final h = tester.ensureSemantics();
      await tester.pumpWidget(_app(Scaffold(
        body: CampoLumina(
          etiqueta: 'Correo electrónico',
          controlador: TextEditingController(),
          pista: 'nombre@correo.com',
        ),
      )));
      final nodo = tester.getSemantics(find.byType(TextField));
      expect(nodo.label, startsWith('Correo electrónico'));
      h.dispose();
    });

    testWidgets('el error se anuncia junto con el campo', (tester) async {
      final h = tester.ensureSemantics();
      await tester.pumpWidget(_app(Scaffold(
        body: CampoLumina(
          etiqueta: 'Contraseña',
          controlador: TextEditingController(),
          pista: 'Escribe tu contraseña',
          oculto: true,
          error: 'Debe tener al menos 8 caracteres.',
        ),
      )));
      final nodo = tester.getSemantics(find.byType(TextField));
      expect(nodo.label,
          startsWith('Contraseña. Error: Debe tener al menos 8 caracteres.'));
      // El botón del ojo sigue siendo un botón aparte
      expect(find.byTooltip('Mostrar contraseña'), findsOneWidget);
      h.dispose();
    });

    testWidgets('el login marca su título como encabezado y cumple las pautas',
        (tester) async {
      final h = tester.ensureSemantics();
      await tester.pumpWidget(const LuminaApp());
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('Bienvenido')),
        matchesSemantics(label: 'Bienvenido', isHeader: true),
      );
      await _cumplePautas(tester);
      h.dispose();
    });

    testWidgets('el registro cumple las pautas', (tester) async {
      final h = tester.ensureSemantics();
      await tester.pumpWidget(const LuminaApp());
      await tester.pumpAndSettle();
      final ir = find.widgetWithText(TextButton, 'Regístrate');
      await tester.ensureVisible(ir);
      await tester.tap(ir);
      await tester.pumpAndSettle();
      expect(find.text('Crear cuenta'), findsWidgets);
      await _cumplePautas(tester);
      h.dispose();
    });

    testWidgets('la bienvenida oculta el dibujo y cumple las pautas',
        (tester) async {
      final h = tester.ensureSemantics();
      await tester.pumpWidget(_app(PantallaBienvenida(alContinuar: () {})));
      expect(
        tester.getSemantics(find.text('¡Bienvenido a Lumina!')),
        matchesSemantics(label: '¡Bienvenido a Lumina!', isHeader: true),
      );
      await _cumplePautas(tester);
      h.dispose();
    });

    testWidgets('la guía inicial no repite "Paso 1 de 3" y cumple las pautas',
        (tester) async {
      final h = tester.ensureSemantics();
      await tester.pumpWidget(
          _app(PantallaGuia(alTerminar: () {}, alVolver: () {})));
      expect(find.bySemanticsLabel('PASO 1 DE 3'), findsNothing);
      await _cumplePautas(tester);
      h.dispose();
    });

    testWidgets('en modo oscuro el contraste también alcanza', (tester) async {
      final h = tester.ensureSemantics();
      for (final pantalla in <Widget>[
        PantallaBienvenida(alContinuar: () {}),
        PantallaGuia(alTerminar: () {}, alVolver: () {}),
      ]) {
        await tester.pumpWidget(
            MaterialApp(theme: construirTema(oscuro: true), home: pantalla));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      h.dispose();
    });

    testWidgets('la pantalla de contraseña nueva cumple las pautas y valida',
        (tester) async {
      final h = tester.ensureSemantics();
      await tester.pumpWidget(_app(PantallaNuevaClave(alTerminar: () {})));
      await _cumplePautas(tester);
      final campos = find.byType(TextField);
      await tester.enterText(campos.at(0), 'clave1234');
      await tester.enterText(campos.at(1), 'otra1234');
      await tester.pump();
      final guardar = find.widgetWithText(FilledButton, 'Guardar contraseña');
      await tester.ensureVisible(guardar);
      await tester.tap(guardar);
      await tester.pump();
      expect(find.text('Las contraseñas no coinciden.'), findsOneWidget);
      h.dispose();
    });

    testWidgets('"¿Olvidaste tu contraseña?" sin correo explica qué hacer',
        (tester) async {
      await tester.pumpWidget(const LuminaApp());
      await tester.pumpAndSettle();
      final enlace = find.widgetWithText(TextButton, '¿Olvidaste tu contraseña?');
      await tester.ensureVisible(enlace);
      await tester.tap(enlace);
      await tester.pumpAndSettle();
      expect(find.textContaining('Escribe tu correo electrónico arriba'),
          findsOneWidget);
    });
  });

  group('Velocidad de la voz', () {
    setUp(() => nivelVoz.value = nivelVozNormal);

    test('sube y baja de a un nivel, y confirma', () {
      expect(cambiarVelocidadVoz(1), 'Voz rápida. Así hablo ahora.');
      expect(nivelVozActual.tasa, greaterThan(0.5));
      expect(cambiarVelocidadVoz(-1), 'Voz normal. Así hablo ahora.');
      expect(cambiarVelocidadVoz(-1), 'Voz lenta. Así hablo ahora.');
    });

    test('avisa al llegar al tope', () {
      nivelVoz.value = nivelesVoz.length - 1;
      expect(cambiarVelocidadVoz(1), contains('más rápida'));
      expect(nivelVoz.value, nivelesVoz.length - 1);
      nivelVoz.value = 0;
      expect(cambiarVelocidadVoz(-1), contains('más lenta'));
      expect(nivelVoz.value, 0);
    });

    test('vuelve a la normal', () {
      nivelVoz.value = 4;
      expect(restablecerVelocidadVoz(), 'Voz normal. Así hablo ahora.');
      expect(nivelVoz.value, nivelVozNormal);
      expect(restablecerVelocidadVoz(), contains('Ya estoy'));
    });

    test('las velocidades van de menor a mayor', () {
      for (var i = 1; i < nivelesVoz.length; i++) {
        expect(nivelesVoz[i].tasa, greaterThan(nivelesVoz[i - 1].tasa));
      }
      expect(nivelesVoz[nivelVozNormal].tasa, 0.5);
    });

    for (final (frase, tipo) in [
      ('habla más rápido', TipoComando.vozMasRapida),
      ('más rápido por favor', TipoComando.vozMasRapida),
      ('habla más lento', TipoComando.vozMasLenta),
      ('más despacio', TipoComando.vozMasLenta),
      ('velocidad normal', TipoComando.vozNormal),
      ('vuelve a la voz normal', TipoComando.vozNormal),
    ]) {
      test('"$frase"', () => expect(interpretarComando(frase).tipo, tipo));
    }
  });
}
