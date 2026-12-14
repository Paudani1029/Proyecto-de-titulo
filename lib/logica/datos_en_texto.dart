import 'lector_textos.dart';

export 'fechas_vencimiento.dart';

/// Qué quiere saber el usuario del texto.
enum QueLeer {
  /// "Lee esto": todo el texto.
  todo,

  /// "¿Cuándo vence?": solo la fecha de vencimiento.
  vencimiento,

  /// "¿Cuánto cuesta?": solo el precio.
  precio,

  /// "¿Qué billete es?": el valor de un billete chileno.
  billete,

  /// "¿Qué remedio es?" / "Recuérdame tomar esto": el nombre en la caja.
  medicamento,
}

// ===========================================================================
// Precios
// ===========================================================================

/// Mayúsculas, sin tildes, y corrige letras que el lector confunde con números
/// dentro de un precio: "$1.9O0" -> "$1.900".
String _prepararLinea(String linea) {
  var t = linea.toUpperCase();
  const conTilde = 'ÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛ';
  const sinTilde = 'AAAAEEEEIIIIOOOOUUUU';
  for (var i = 0; i < conTilde.length; i++) {
    t = t.replaceAll(conTilde[i], sinTilde[i]);
  }
  t = t.replaceAllMapped(
    RegExp(r'(?<=[\d/.\-])[OQD](?=[\d/.\-])|(?<=[\d/.\-])[OQD]$'),
    (_) => '0',
  );
  t = t.replaceAllMapped(RegExp(r'(?<=[\d/.\-])[IL|](?=[\d/.\-])'), (_) => '1');
  return t;
}

enum TipoPrecio { normal, oferta, porKilo, porLitro, sinEtiqueta }

class PrecioEncontrado {
  const PrecioEncontrado({
    required this.pesos,
    this.centavos,
    required this.tipo,
  });

  final int pesos;
  final int? centavos;
  final TipoPrecio tipo;

  /// Sin puntos de miles: la voz lee "1990" como "mil novecientos noventa".
  String get hablado =>
      centavos == null ? '$pesos pesos' : '$pesos coma $centavos';

  @override
  bool operator ==(Object other) =>
      other is PrecioEncontrado &&
      other.pesos == pesos &&
      other.centavos == centavos &&
      other.tipo == tipo;

  @override
  int get hashCode => Object.hash(pesos, centavos, tipo);
}

// $1.990 · $ 12.490 · $990 · $1,99
final RegExp _patronPrecio = RegExp(
  r'\$ ?(\d{1,3}(?:[.,]\d{3})+|\d+)(?:,(\d{1,2}))?(?![\d.,]*\d)',
);
// "PRECIO 1.990" (sin el signo $)
final RegExp _patronPrecioSinSigno = RegExp(
  r'\bPRECIO\b[^\d$]{0,15}(\d{1,3}(?:\.\d{3})+|\d{3,})\b',
);

TipoPrecio? _tipoPrecio(String texto) {
  if (RegExp(r'\b(OFERTA|AHORA|PROMO\w*|LIQUIDACION)\b').hasMatch(texto)) {
    return TipoPrecio.oferta;
  }
  if (RegExp(r'\b(ANTES|NORMAL|REF\w*)\b').hasMatch(texto)) {
    return TipoPrecio.normal;
  }
  // "x kg", "por kilo", "/kg"; NO "Arroz 1 kg" (eso es el tamaño del envase)
  if (RegExp(r'(\bX|\bPOR|/) ?(KG|KILO\w*)\b').hasMatch(texto)) {
    return TipoPrecio.porKilo;
  }
  if (RegExp(r'(\bX|\bPOR|/) ?(LITRO\w*|LT)\b').hasMatch(texto)) {
    return TipoPrecio.porLitro;
  }
  return null;
}

/// Solo "OFERTA" o "ANTES" se heredan de la línea de arriba
/// (en las etiquetas suelen ir solas sobre el precio).
TipoPrecio? _tipoPrecioArriba(String texto) {
  final tipo = _tipoPrecio(texto);
  return (tipo == TipoPrecio.oferta || tipo == TipoPrecio.normal) ? tipo : null;
}

/// Todos los precios de las líneas, con su tipo (oferta, normal, por kilo...).
List<PrecioEncontrado> buscarPrecios(List<String> lineas) {
  final resultado = <PrecioEncontrado>[];
  var lineaAnteriorSinPrecio = '';

  for (final original in lineas) {
    final linea = _prepararLinea(original);
    final enEstaLinea = <PrecioEncontrado>[];
    final tipo = _tipoPrecio(linea) ??
        _tipoPrecioArriba(lineaAnteriorSinPrecio) ??
        TipoPrecio.sinEtiqueta;

    final conSigno = _patronPrecio.allMatches(linea).toList();
    if (conSigno.isNotEmpty) {
      for (final m in conSigno) {
        final pesos = int.parse(m[1]!.replaceAll(RegExp(r'[.,]'), ''));
        final centavos = m[2] == null ? null : int.parse(m[2]!);
        if (pesos == 0 && centavos == null) continue;
        enEstaLinea.add(
          PrecioEncontrado(pesos: pesos, centavos: centavos, tipo: tipo),
        );
      }
    } else {
      for (final m in _patronPrecioSinSigno.allMatches(linea)) {
        final pesos = int.parse(m[1]!.replaceAll('.', ''));
        enEstaLinea.add(PrecioEncontrado(pesos: pesos, tipo: tipo));
      }
    }

    resultado.addAll(enEstaLinea);
    lineaAnteriorSinPrecio = enEstaLinea.isEmpty ? linea : '';
  }

  // Sin repetidos, en el orden en que aparecen
  final unicos = <PrecioEncontrado>[];
  for (final p in resultado) {
    if (!unicos.contains(p)) unicos.add(p);
  }
  return unicos;
}

/// Respuesta a "¿cuánto cuesta?", o null si no hay precios.
String? responderPrecio(List<BloqueTexto> bloques) {
  final precios = buscarPrecios(lineasEnOrden(bloques));
  if (precios.isEmpty) return null;

  if (precios.length == 1) {
    final p = precios.first;
    final unidad = switch (p.tipo) {
      TipoPrecio.porKilo => ' el kilo',
      TipoPrecio.porLitro => ' el litro',
      _ => '',
    };
    final oferta = p.tipo == TipoPrecio.oferta ? ', en oferta' : '';
    return 'Cuesta ${p.hablado}$unidad$oferta.';
  }

  final conEtiqueta = precios.any((p) => p.tipo != TipoPrecio.sinEtiqueta);
  if (!conEtiqueta) {
    final montos = precios.map((p) => p.hablado).toList();
    final lista =
        '${montos.sublist(0, montos.length - 1).join(', ')} y ${montos.last}';
    return 'Veo varios precios: $lista.';
  }

  const nombres = {
    TipoPrecio.oferta: 'Precio oferta',
    TipoPrecio.normal: 'Precio normal',
    TipoPrecio.porKilo: 'Precio por kilo',
    TipoPrecio.porLitro: 'Precio por litro',
    TipoPrecio.sinEtiqueta: 'Otro precio',
  };
  // La oferta primero: es lo que se paga
  final ordenados = [...precios]..sort(
      (a, b) => (a.tipo == TipoPrecio.oferta ? 0 : 1)
          .compareTo(b.tipo == TipoPrecio.oferta ? 0 : 1),
    );
  return ordenados.map((p) => '${nombres[p.tipo]}: ${p.hablado}.').join(' ');
}
