/// Un bloque de texto encontrado en la foto (un párrafo, una etiqueta...).
///
/// Las coordenadas van de 0 a 1 respecto a la foto, así esta lógica no depende
/// del tamaño de la imagen ni del motor de lectura (hoy: ML Kit).
class BloqueTexto {
  const BloqueTexto({
    required this.lineas,
    required this.izquierda,
    required this.arriba,
    required this.derecha,
    required this.abajo,
  });

  /// Líneas del bloque, en orden.
  final List<String> lineas;
  final double izquierda;
  final double arriba;
  final double derecha;
  final double abajo;

  double get alto => abajo - arriba;
}

/// Lados de la foto donde el texto puede quedar cortado.
enum Borde { izquierda, derecha, arriba, abajo }

/// Margen (fracción de la foto) en que un bloque se considera "pegado al borde".
const double _margenBorde = 0.02;

/// Si la letra más grande ocupa menos que esto del alto de la foto, está lejos.
const double letraPequena = 0.025;

/// Desde cuántos caracteres se avisa que el texto es largo.
const int largoTextoLargo = 500;

/// Arma lo que Lumina dice después de leer una foto.
/// Con [avisarEncuadre] agrega si falta texto en un borde o si la letra es chica.
String armarLectura(List<BloqueTexto> bloques, {bool avisarEncuadre = true}) {
  final utiles = bloquesConTexto(bloques);
  if (utiles.isEmpty) {
    return 'No encuentro texto. Pon el texto frente a la cámara, '
        'a unos 20 centímetros y con buena luz, y vuelve a pedirme que lea.';
  }

  final texto = _unirBloques(ordenarParaLeer(utiles));
  final partes = <String>[];

  if (texto.length >= largoTextoLargo) {
    partes.add('Es un texto largo. Toca el círculo para detenerme.');
  }
  partes.add('Dice: $texto');

  if (avisarEncuadre) {
    final bordes = bordesCortados(utiles);
    if (bordes.isNotEmpty) {
      partes.add('Puede que falte texto ${describirBordes(bordes)}. '
          'Aleja un poco el teléfono y pídeme que lea otra vez.');
    } else if (letraMasGrande(utiles) < letraPequena) {
      partes.add('La letra se ve pequeña. Si algo no se entiende, '
          'acerca un poco el teléfono.');
    }
  }

  return partes.join(' ');
}

/// Solo los bloques con al menos 2 letras o números (descarta manchas que el
/// lector confunde con texto).
List<BloqueTexto> bloquesConTexto(List<BloqueTexto> bloques) {
  final letra = RegExp(r'[\p{L}\p{N}]', unicode: true);
  return bloques
      .where((b) => letra.allMatches(b.lineas.join()).length >= 2)
      .toList();
}

/// De arriba hacia abajo; si dos bloques están a la misma altura (columnas,
/// etiquetas lado a lado), primero el de la izquierda.
List<BloqueTexto> ordenarParaLeer(List<BloqueTexto> bloques) {
  final ordenados = [...bloques];
  ordenados.sort((a, b) {
    final mismaFila = (a.arriba - b.arriba).abs() < 0.5 * _min(a.alto, b.alto);
    if (mismaFila) return a.izquierda.compareTo(b.izquierda);
    return a.arriba.compareTo(b.arriba);
  });
  return ordenados;
}

/// Todas las líneas en orden de lectura (para buscar fechas, precios...).
List<String> lineasEnOrden(List<BloqueTexto> bloques) => [
      for (final b in ordenarParaLeer(bloquesConTexto(bloques)))
        for (final l in b.lineas)
          if (l.trim().isNotEmpty) l.trim(),
    ];

double _min(double a, double b) => a < b ? a : b;

String _unirBloques(List<BloqueTexto> bloques) {
  final frases = <String>[];
  for (final b in bloques) {
    var frase = '';
    for (final linea in b.lineas) {
      final l = linea.trim();
      if (l.isEmpty) continue;
      if (frase.endsWith('-')) {
        // Palabra cortada al final de la línea: "medi-" + "camento"
        frase = frase.substring(0, frase.length - 1) + l;
      } else {
        frase = frase.isEmpty ? l : '$frase $l';
      }
    }
    frase = frase.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (frase.isEmpty) continue;
    // Una pausa entre bloques: la voz lee mejor con puntos
    if (!RegExp(r'[.!?:;,]$').hasMatch(frase)) frase = '$frase.';
    frases.add(frase);
  }
  return frases.join(' ');
}

/// Lados de la foto que el texto toca (probablemente sigue más allá).
Set<Borde> bordesCortados(List<BloqueTexto> bloques) => {
      if (bloques.any((b) => b.izquierda <= _margenBorde)) Borde.izquierda,
      if (bloques.any((b) => b.derecha >= 1 - _margenBorde)) Borde.derecha,
      if (bloques.any((b) => b.arriba <= _margenBorde)) Borde.arriba,
      if (bloques.any((b) => b.abajo >= 1 - _margenBorde)) Borde.abajo,
    };

/// "a la izquierda", "a la derecha y abajo"...
String describirBordes(Set<Borde> bordes) {
  const nombres = {
    Borde.izquierda: 'a la izquierda',
    Borde.derecha: 'a la derecha',
    Borde.arriba: 'arriba',
    Borde.abajo: 'abajo',
  };
  final partes = [for (final b in Borde.values) if (bordes.contains(b)) nombres[b]!];
  if (partes.length == 1) return partes.first;
  return '${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}';
}

/// Alto de una línea en el bloque de letra más grande.
double letraMasGrande(List<BloqueTexto> bloques) {
  var mayor = 0.0;
  for (final b in bloques) {
    final porLinea = b.alto / (b.lineas.isEmpty ? 1 : b.lineas.length);
    if (porLinea > mayor) mayor = porLinea;
  }
  return mayor;
}
