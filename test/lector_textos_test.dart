import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/lector_textos.dart';

BloqueTexto bloque(
  List<String> lineas, {
  double izquierda = 0.2,
  double arriba = 0.3,
  double derecha = 0.8,
  double? abajo,
}) =>
    BloqueTexto(
      lineas: lineas,
      izquierda: izquierda,
      arriba: arriba,
      derecha: derecha,
      abajo: abajo ?? arriba + 0.06 * lineas.length,
    );

void main() {
  test('Sin texto, explica cómo poner la hoja', () {
    expect(armarLectura([]), startsWith('No encuentro texto.'));
  });

  test('Descarta manchas que no son texto', () {
    expect(armarLectura([bloque(['|'])]), startsWith('No encuentro texto.'));
  });

  test('Lee las líneas de un bloque como una frase', () {
    expect(
      armarLectura([bloque(['Paracetamol', '500 mg'])]),
      'Dice: Paracetamol 500 mg.',
    );
  });

  test('Une palabras cortadas con guion al final de la línea', () {
    expect(
      armarLectura([bloque(['Tomar con ali-', 'mentos'])]),
      'Dice: Tomar con alimentos.',
    );
  });

  test('Lee de arriba hacia abajo y, en la misma fila, de izquierda a derecha',
      () {
    final texto = armarLectura([
      bloque(['Vence: 12/2027'], arriba: 0.7),
      bloque(['Precio'], izquierda: 0.55, arriba: 0.3),
      bloque(['Leche'], izquierda: 0.1, derecha: 0.4, arriba: 0.31),
    ]);
    expect(texto, 'Dice: Leche. Precio. Vence: 12/2027.');
  });

  test('Avisa si el texto se corta en un borde', () {
    final texto = armarLectura([bloque(['Salida de emergencia'], derecha: 1.0)]);
    expect(texto, contains('Puede que falte texto a la derecha'));
  });

  test('Avisa varios bordes a la vez', () {
    final texto = armarLectura([
      bloque(['Texto'], izquierda: 0.0, arriba: 0.0),
    ]);
    expect(texto, contains('a la izquierda y arriba'));
  });

  test('Avisa si la letra es muy pequeña', () {
    final texto = armarLectura([
      bloque(['letra chica'], arriba: 0.5, abajo: 0.51),
    ]);
    expect(texto, contains('La letra se ve pequeña'));
  });

  test('Con texto largo, avisa cómo detenerla', () {
    final largo = List.filled(60, 'palabra larga').join(' ');
    final texto = armarLectura([bloque([largo])]);
    expect(texto, startsWith('Es un texto largo.'));
    expect(texto, contains('Dice: palabra larga'));
  });
}
