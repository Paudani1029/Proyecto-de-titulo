import 'lector_textos.dart';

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
// Fechas de vencimiento
// ===========================================================================

enum TipoFecha { vencimiento, elaboracion, sinEtiqueta }

class FechaEncontrada {
  const FechaEncontrada({
    required this.anio,
    required this.mes,
    this.dia,
    required this.tipo,
  });

  final int anio;
  final int mes;

  /// null si el envase solo trae mes y año ("MAR 2027").
  final int? dia;
  final TipoFecha tipo;

  /// Último día en que el producto sigue vigente.
  DateTime get ultimoDia =>
      dia != null ? DateTime(anio, mes, dia!) : DateTime(anio, mes + 1, 0);

  @override
  String toString() => '${dia ?? '-'}/$mes/$anio ($tipo)';
}

const Map<String, int> _mesesEtiqueta = {
  'ENE': 1, 'JAN': 1, 'FEB': 2, 'MAR': 3, 'ABR': 4, 'APR': 4,
  'MAY': 5, 'JUN': 6, 'JUL': 7, 'AGO': 8, 'AUG': 8, 'SEP': 9,
  'SET': 9, 'OCT': 10, 'NOV': 11, 'DIC': 12, 'DEC': 12,
};

const List<String> _mesesHablados = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

const String _mes =
    r'(ENE|JAN|FEB|MAR|ABR|APR|MAY|JUN|JUL|AGO|AUG|SEP|SET|OCT|NOV|DIC|DEC)[A-Z]*\.?';

// Del más específico al más general; un trozo de texto se usa una sola vez.
final List<(RegExp, String)> _patronesFecha = [
  // 2027-03-12
  (RegExp(r'\b(20\d{2})[/.\-](\d{1,2})[/.\-](\d{1,2})\b'), 'amd'),
  // 12/03/2027 · 12-03-27 · 12.03.2027
  (RegExp(r'\b(\d{1,2}) ?[/.\-] ?(\d{1,2}) ?[/.\-] ?(\d{4}|\d{2})\b'), 'dma'),
  // 12 MAR 2027 · 12/DIC/27
  (RegExp('\\b(\\d{1,2})[ /.\\-]*$_mes[ /.\\-]*(\\d{4}|\\d{2})\\b'), 'dMa'),
  // MAR 2027 · DIC/27
  (RegExp('\\b$_mes[ /.\\-]*(\\d{4}|\\d{2})\\b'), 'Ma'),
  // 03/2027 (solo con año de 4 cifras: "12/03" sería ambiguo)
  (RegExp(r'\b(\d{1,2}) ?[/.\-] ?(\d{4})\b'), 'ma'),
];

final RegExp _claveVencimiento = RegExp(
  r'\b(VENC\w*|VTO|VCTO|VENCE|F\. ?V\.?|FV|CAD\w*|EXP\w*|CONSUMIR|BEST|BB|USE BY)\b',
);
final RegExp _claveElaboracion = RegExp(
  r'\b(ELAB\w*|FAB\w*|F\. ?E\.?|FE|MFG|MFD|PROD\w*|ENVAS\w*|LOTE|LOT)\b',
);

/// Mayúsculas, sin tildes, y corrige letras que el lector confunde con números
/// dentro de una fecha: "12/O3/2O27" -> "12/03/2027".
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

int? _anio(String texto) {
  final n = int.tryParse(texto);
  if (n == null) return null;
  if (texto.length == 2) return 2000 + n;
  return (n >= 2000 && n <= 2099) ? n : null;
}

/// Todas las fechas que aparecen en las líneas, con su tipo según la etiqueta
/// que las acompaña (en la misma línea, o en la anterior si esa no tiene fecha).
List<FechaEncontrada> buscarFechas(List<String> lineas) {
  final preparadas = lineas.map(_prepararLinea).toList();
  final resultado = <FechaEncontrada>[];
  var lineaAnteriorSinFecha = '';

  for (final linea in preparadas) {
    final usados = <(int, int)>[];
    final enEstaLinea = <FechaEncontrada>[];

    for (final (patron, forma) in _patronesFecha) {
      for (final m in patron.allMatches(linea)) {
        if (usados.any((u) => m.start < u.$2 && m.end > u.$1)) continue;
        // Se marca como usado aunque resulte inválido: si "31/02/2027" no es
        // fecha, tampoco debe leerse "02/2027" dentro de él
        usados.add((m.start, m.end));

        int? dia, mes, anio;
        switch (forma) {
          case 'amd':
            anio = _anio(m[1]!);
            mes = int.parse(m[2]!);
            dia = int.parse(m[3]!);
          case 'dma':
            dia = int.parse(m[1]!);
            mes = int.parse(m[2]!);
            anio = _anio(m[3]!);
          case 'dMa':
            dia = int.parse(m[1]!);
            mes = _mesesEtiqueta[m[2]!];
            anio = _anio(m[3]!);
          case 'Ma':
            mes = _mesesEtiqueta[m[1]!];
            anio = _anio(m[2]!);
          case 'ma':
            mes = int.parse(m[1]!);
            anio = _anio(m[2]!);
        }
        if (anio == null || mes == null || mes < 1 || mes > 12) continue;
        if (dia != null) {
          final fecha = DateTime(anio, mes, dia);
          if (dia < 1 || fecha.month != mes) continue; // ej. 31/02
        }

        final antes = linea.substring(0, m.start);
        enEstaLinea.add(FechaEncontrada(
          anio: anio,
          mes: mes,
          dia: dia,
          tipo: _tipoSegunEtiqueta(antes, lineaAnteriorSinFecha),
        ));
      }
    }

    resultado.addAll(enEstaLinea);
    lineaAnteriorSinFecha = enEstaLinea.isEmpty ? linea : '';
  }
  return resultado;
}

/// La etiqueta más cercana antes de la fecha decide; si no hay ninguna en la
/// línea, se mira la línea anterior ("VENCIMIENTO:" arriba, la fecha abajo).
TipoFecha _tipoSegunEtiqueta(String antes, String lineaAnterior) {
  for (final texto in [antes, lineaAnterior]) {
    final venc = _claveVencimiento.allMatches(texto).lastOrNull;
    final elab = _claveElaboracion.allMatches(texto).lastOrNull;
    if (venc == null && elab == null) continue;
    if (elab == null) return TipoFecha.vencimiento;
    if (venc == null) return TipoFecha.elaboracion;
    return venc.start > elab.start ? TipoFecha.vencimiento : TipoFecha.elaboracion;
  }
  return TipoFecha.sinEtiqueta;
}

String _fechaHablada(FechaEncontrada f) {
  final mes = _mesesHablados[f.mes - 1];
  return f.dia != null
      ? 'el ${f.dia} de $mes de ${f.anio}'
      : 'en $mes de ${f.anio}';
}

/// "Ya venció", "Faltan 3 días"... o '' si falta más de una semana.
String _cuantoFalta(FechaEncontrada f, DateTime hoy) {
  final dia = DateTime(hoy.year, hoy.month, hoy.day);
  final dias = f.ultimoDia.difference(dia).inDays;
  if (dias < 0) return 'ya venció';
  if (dias == 0) return 'vence hoy';
  if (dias == 1) return 'falta 1 día';
  if (dias <= 7) return 'faltan $dias días';
  return '';
}

/// Respuesta a "¿cuándo vence?", o null si no hay una fecha que sirva.
String? responderVencimiento(List<BloqueTexto> bloques, DateTime hoy) {
  final fechas = buscarFechas(lineasEnOrden(bloques));

  final conEtiqueta =
      fechas.where((f) => f.tipo == TipoFecha.vencimiento).toList();
  if (conEtiqueta.isNotEmpty) {
    final f = conEtiqueta.first;
    final falta = _cuantoFalta(f, hoy);
    final extra = falta.isEmpty ? '' : ' ${_mayuscula(falta)}.';
    return 'Vence ${_fechaHablada(f)}.$extra';
  }

  // Sin etiqueta: se dice con cuidado. Si solo hay fechas de elaboración, no
  // se responde (sería engañoso) y la guía sigue buscando.
  final sueltas =
      fechas.where((f) => f.tipo == TipoFecha.sinEtiqueta).toList();
  if (sueltas.isEmpty) return null;

  sueltas.sort((a, b) => a.ultimoDia.compareTo(b.ultimoDia));
  final f = sueltas.last; // el vencimiento suele ser la fecha más lejana
  final inicio = sueltas.length == 1
      ? 'La única fecha que veo es ${_sinArticulo(f)}. Probablemente es el vencimiento.'
      : 'Veo varias fechas. La más lejana, que suele ser el vencimiento, '
          'es ${_sinArticulo(f)}.';
  final falta = _cuantoFalta(f, hoy);
  return falta.isEmpty ? inicio : '$inicio Si lo es, $falta.';
}

String _sinArticulo(FechaEncontrada f) {
  final mes = _mesesHablados[f.mes - 1];
  return f.dia != null ? 'el ${f.dia} de $mes de ${f.anio}' : '$mes de ${f.anio}';
}

String _mayuscula(String s) => s[0].toUpperCase() + s.substring(1);

// ===========================================================================
// Precios
// ===========================================================================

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
