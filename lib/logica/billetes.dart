import 'lector_textos.dart';

/// Billetes chilenos en circulación.
const List<int> billetesChilenos = [1000, 2000, 5000, 10000, 20000];

/// Lo que se encontró en una foto.
class BilleteVisto {
  const BilleteVisto(this.valor, {required this.porPalabras});

  /// 1000, 2000, 5000, 10000 o 20000.
  final int valor;

  /// true si se leyó el valor escrito en palabras ("DIEZ MIL PESOS"), que es
  /// mucho más seguro que solo el número (al número se le puede "perder" un cero).
  final bool porPalabras;
}

// Valor en palabras, del más largo al más corto: "DOS MIL" antes que "MIL".
final List<(RegExp, int)> _palabras = [
  (RegExp(r'\bVEINTE\s*MIL\b'), 20000),
  (RegExp(r'\bDIEZ\s*MIL\b'), 10000),
  (RegExp(r'\bCINCO\s*MIL\b'), 5000),
  (RegExp(r'\bDOS\s*MIL\b'), 2000),
  (RegExp(r'\bMIL\s*PESOS\b'), 1000),
];

// "10000", "10.000", "10 000", "$10.000". Los límites (\b y que no siga
// otro dígito) evitan que "20000" cuente también como "2000".
final RegExp _numero =
    RegExp(r'(?<![\d.])\$?\s?(1|2|5|10|20)[.\s]?000(?![\d.]?\d)');

String _preparar(String linea) {
  var t = linea.toUpperCase();
  // El lector a veces confunde la O con el cero dentro de un número
  // ("10OOO" -> "10000"). Se repite porque cada O corregida habilita la siguiente.
  final letraTrasDigito = RegExp(r'(?<=\d)[OD](?=[\dOD]|\b)');
  while (true) {
    final corregida = t.replaceAll(letraTrasDigito, '0');
    if (corregida == t) return t;
    t = corregida;
  }
}

/// Qué billete aparece en estas líneas de texto, o null si no se reconoce.
///
/// Cada aparición suma votos: en palabras vale 3 y en números 1 (un billete
/// trae su valor varias veces). Si dos valores empatan (dos billetes distintos
/// en la foto, por ejemplo) no responde: mejor no decir nada que equivocarse.
BilleteVisto? buscarBillete(List<String> lineas) {
  final votos = <int, int>{};
  final enPalabras = <int>{};

  for (final original in lineas) {
    final linea = _preparar(original);
    var resto = linea;
    for (final (patron, valor) in _palabras) {
      if (patron.hasMatch(resto)) {
        votos[valor] = (votos[valor] ?? 0) + 3;
        enPalabras.add(valor);
        // "DOS MIL PESOS" no debe contar además como "MIL PESOS"
        resto = resto.replaceAll(patron, ' ');
      }
    }
    for (final m in _numero.allMatches(linea)) {
      final valor = int.parse(m.group(1)!) * 1000;
      votos[valor] = (votos[valor] ?? 0) + 1;
    }
  }
  if (votos.isEmpty) return null;

  final orden = votos.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final mejor = orden.first;
  if (orden.length > 1 && orden[1].value == mejor.value) return null;
  return BilleteVisto(mejor.key, porPalabras: enPalabras.contains(mejor.key));
}

/// "10 mil pesos", "mil pesos".
String billeteHablado(int valor) =>
    valor == 1000 ? 'mil pesos' : '${valor ~/ 1000} mil pesos';

/// Guía para reconocer un billete: responde cuando está segura.
///
/// Si el valor se leyó en palabras, basta una foto. Si solo se vio el número,
/// espera a que dos fotos seguidas coincidan.
class ReconocedorBillete {
  int? _anterior;

  String? procesar(List<BloqueTexto> bloques) {
    final visto = buscarBillete(lineasEnOrden(bloques));
    if (visto == null) {
      _anterior = null;
      return null;
    }
    if (visto.porPalabras || _anterior == visto.valor) {
      return 'Es un billete de ${billeteHablado(visto.valor)}.';
    }
    _anterior = visto.valor;
    return null;
  }
}
