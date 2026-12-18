import 'lector_textos.dart';

// Lee fechas de vencimiento en los formatos que usan los envases.
//
// 1. Cada línea se limpia y se prueban varios formatos, del más claro al más
//    dudoso ([_fechasEnLinea]).
// 2. Cada fecha se une con su etiqueta: VENC, ELAB, LOTE... ([buscarFechas]).
// 3. Se arma la respuesta y se dice si es segura ([leerVencimiento]). Si no lo
//    es, la guía de lectura espera a verla en dos fotos.

enum TipoFecha { vencimiento, elaboracion, sinEtiqueta }

class FechaEncontrada {
  const FechaEncontrada({
    required this.anio,
    required this.mes,
    this.dia,
    required this.tipo,
    this.dudosa = false,
    this.ambigua = false,
    this.sinAnio = false,
    this.deducida = false,
  });

  /// Si [sinAnio] es true, es solo el año actual y no debe decirse.
  final int anio;
  final int mes;

  /// null si el envase solo trae mes y año ("MAR 2027").
  final int? dia;
  final TipoFecha tipo;

  /// Se corrigieron letras o el formato es fácil de confundir ("120327"):
  /// conviene verla dos veces antes de creerla.
  final bool dudosa;

  /// No se sabe con certeza qué número es el día y cuál el año ("27/03/12").
  final bool ambigua;

  /// El envase solo trae día y mes ("VENC 12/03").
  final bool sinAnio;

  /// El envase no dice cuál es cuál; se supo por el orden ("L0353 0426 0927").
  final bool deducida;

  /// Último día en que el producto sigue vigente.
  DateTime get ultimoDia =>
      dia != null ? DateTime(anio, mes, dia!) : DateTime(anio, mes + 1, 0);

  @override
  String toString() => '${dia ?? '-'}/$mes/$anio ($tipo)';
}

// ---------------------------------------------------------------------------
// Meses
// ---------------------------------------------------------------------------

const List<String> _mesesHablados = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Español, inglés, portugués, francés, italiano y alemán (productos
/// importados). Sirve cualquier abreviatura de 3 letras o más.
const List<List<String>> _nombresMes = [
  ['ENERO', 'JANUARY', 'JANEIRO', 'JANVIER', 'GENNAIO'],
  ['FEBRERO', 'FEBRUARY', 'FEVEREIRO', 'FEVRIER', 'FEBBRAIO'],
  ['MARZO', 'MARCH', 'MARCO', 'MARS', 'MZO', 'MRZ'],
  ['ABRIL', 'APRIL', 'AVRIL'],
  ['MAYO', 'MAIO', 'MAGGIO'],
  ['JUNIO', 'JUNE', 'JUNHO', 'JUIN', 'GIUGNO'],
  ['JULIO', 'JULY', 'JULHO', 'JUILLET', 'LUGLIO'],
  ['AGOSTO', 'AGTO', 'AUGUST', 'AOUT'],
  ['SEPTIEMBRE', 'SETIEMBRE', 'SEPTEMBER', 'SETEMBRO', 'SETTEMBRE'],
  ['OCTUBRE', 'OCTOBER', 'OUTUBRO', 'OKTOBER', 'OTTOBRE'],
  ['NOVIEMBRE', 'NOVEMBER', 'NOVEMBRO'],
  ['DICIEMBRE', 'DECEMBER', 'DEZEMBRO', 'DICEMBRE'],
];

/// "DIC" -> 12, "DICI" -> 12... ("JUI" queda fuera: puede ser junio o julio.)
final Map<String, int> _mesPorTexto = {
  for (var i = 0; i < 12; i++)
    for (final nombre in _nombresMes[i])
      for (var largo = 3; largo <= nombre.length; largo++)
        if (nombre.substring(0, largo) != 'JUI')
          nombre.substring(0, largo): i + 1,
};

/// El mismo texto, aceptando números en lugar de letras: "D1C", "0CT", "A6O".
String _conConfusiones(String texto) => texto
    .split('')
    .map((c) => switch (c) {
          'O' => '[O0Q]',
          'I' => '[I1L]',
          'L' => '[L1I]',
          'S' => '[S5]',
          'B' => '[B8]',
          'G' => '[G6]',
          _ => c,
        })
    .join();

// Los largos primero, para que "MARZO" no se quede en "MAR"
final List<String> _textosMes = _mesPorTexto.keys.toList()
  ..sort((a, b) => b.length.compareTo(a.length));

final String _mes =
    '((?:${_textosMes.map(_conConfusiones).join('|')})(?![A-Z]))';

int? _numeroMes(String leido) {
  final exacto = _mesPorTexto[leido];
  if (exacto != null) return exacto;
  for (final t in _textosMes) {
    if (t.length == leido.length &&
        RegExp('^${_conConfusiones(t)}\$').hasMatch(leido)) {
      return _mesPorTexto[t];
    }
  }
  return null;
}

/// También son palabras comunes ("MAYO 20", "SET 24"): con año de 2 cifras
/// solo valen si hay una etiqueta de fecha.
const Set<String> _mesesQueSonPalabras = {
  'MAYO', 'SET', 'GEN', 'MARCO', 'MARCH', 'MARS',
};

// ---------------------------------------------------------------------------
// Etiquetas (VENC, ELAB, LOTE...)
// ---------------------------------------------------------------------------

/// [ajena]: fechas de resoluciones y leyes, que no son del producto.
enum _Clase { vencimiento, elaboracion, lote, ajena }

// Etiquetas muy cortas: solo valen junto a un número ("V: 12/03/27")
const String _antesDeNumero = r'(?=[ .:\-]*\d)';

final List<(_Clase, RegExp)> _etiquetas = [
  (
    _Clase.vencimiento,
    RegExp(
      r'(?<![A-Z])(?:VE[NM]C[A-Z]*|VC?M?T[O0]|EXP|EXPIR[A-Z]*|EXPY|CAD|'
      r'CADUC[A-Z]*|VAL|VALIDADE|VALIDEZ|VALID[OA] HASTA|VALID UNTIL|SCAD[A-Z]*|'
      r'CONSUMIR[A-Z .]{0,25}ANTES(?: DEL?)?|CONS[A-Z]*\.? ?PREF[A-Z]*|'
      r'PREFERENTEMENTE|USAR ANTES(?: DEL?)?|ANTES DEL?(?! ?[A-Z])|'
      r'BEST (?:BEFORE|BY|IF)[A-Z ]{0,16}|USE (?:BY|BEFORE)|BB[ED]?)(?![A-Z])'
      '|(?<![A-Z0-9])(?:F ?[./]? ?V|VEN|V)$_antesDeNumero',
    ),
  ),
  (
    _Clase.elaboracion,
    // "ELABORADO POR", "FABRICADO EN CHILE" no anuncian una fecha
    RegExp(
      r'(?<![A-Z])(?:ELAB[A-Z]*|ELB|FAB|FABRIC[A-Z]*|MFG|MFD|MANUFACTURED|PROD|'
      r'PRODUCCION|PRODUCED|ENVASAD[OA]|PACKED|PKD)(?![A-Z])'
      r'(?!\.? ?(?:POR|EN|CON|PARA|BY|IN|FOR)(?![A-Z]))'
      '|(?<![A-Z0-9])(?:F ?[./]? ?E|ENV|E)$_antesDeNumero',
    ),
  ),
  (
    _Clase.lote,
    RegExp(r'(?<![A-Z])(?:LOTE?|BATCH)(?![A-Z])|(?<![A-Z0-9])L(?=[ .:\-]*\d)'),
  ),
  (
    _Clase.ajena,
    RegExp(r'(?<![A-Z])(?:RES|RESOL[A-Z]*|SEREMI|DECRETO|LEY)(?![A-Z])'),
  ),
];

// Etiqueta pegada al número: "VENC12/03/27", "V120327"
final RegExp _etiquetaPegada = RegExp(
  r'(?<![A-Z0-9])(VE[NM]C[A-Z]*|VC?M?T[O0]|EXP|CAD|VAL|VEN|F ?[./]? ?[VE]|'
  r'BB[ED]?|ELAB?|ELB|FAB|MFG|MFD|PROD|ENV|LOTE?|[VEL])(?=\d)',
);

// ---------------------------------------------------------------------------
// Limpieza
// ---------------------------------------------------------------------------

/// Mayúsculas, sin tildes, con los signos raros cambiados por los comunes.
String _limpiar(String linea) {
  var t = linea.toUpperCase();
  const raros = 'ÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÇ–—−·•∙\\’`´';
  const comunes = "AAAAAEEEEIIIIOOOOOUUUUC---.../'''";
  for (var i = 0; i < raros.length; i++) {
    t = t.replaceAll(raros[i], comunes[i]);
  }
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.replaceAllMapped(_etiquetaPegada, (m) => '${m[1]} ');
}

final RegExp _terminaSinAnio = RegExp(
    '(?<![A-Z\\d])\\d{1,2}(?:[ /.\\-]*$_mes|([/.\\-])\\d{1,2}[/.\\-]?)\$');
final RegExp _empiezaConAnio = RegExp(r'^20\d{2}(?![\d/.\-])');

/// Une "12 MAR" con "2027" si el año quedó solo en la línea de abajo.
List<String> _unirAnioSuelto(List<String> lineas) {
  final salida = <String>[];
  for (final l in lineas) {
    final corte = salida.isEmpty ? null : _terminaSinAnio.firstMatch(salida.last);
    if (corte != null && _empiezaConAnio.hasMatch(l)) {
      // "12/03" necesita la barra que falta; "12/03/" y "12 MAR" no
      final falta = corte[2] != null && RegExp(r'\d$').hasMatch(salida.last);
      salida.last = '${salida.last}${falta ? '/' : ' '}$l';
    } else {
      salida.add(l);
    }
  }
  return salida;
}

// ---------------------------------------------------------------------------
// Formatos
// ---------------------------------------------------------------------------

// Un número, o una letra que el lector suele confundir con uno
const String _n = '[0-9OQDILZSBG|]';

int? _numero(String texto) {
  const letras = 'OQDIL|ZSBG';
  const numeros = '0001112586';
  var t = texto;
  for (var i = 0; i < letras.length; i++) {
    t = t.replaceAll(letras[i], numeros[i]);
  }
  return int.tryParse(t);
}

final RegExp _letraONumero = RegExp(r'[A-Z|]');

// Después de un número de 2 cifras: ni otro número ni una medida ("MAYO 20 G")
const String _finCorto = r'(?!\d| ?[/.\-:]\d| ?%| ?(?:G|GR|GRS|KG|MG|ML|CC|L|LT|'
    r'CM|MM|UN|UND|UNID[A-Z]*|PIEZAS|HRS?|HORAS|DIAS|MESES)(?![A-Z]))';
const String _entreMes = "(?:[ /.\\-,']|DEL? )*";
const String _suelto = r"(?: ?[/.\-,:;_'*]{1,2} ?| )";

/// Orden de los números: d = día, m = mes, M = mes escrito, a = año.
/// Los que terminan en "!" solo valen si hay una etiqueta de fecha.
/// Del más claro al más dudoso; cada trozo de texto se usa una sola vez.
final List<(String, RegExp)> _formatos = [
  // 2027-03-12 · 2027 03 12
  (
    'amd',
    RegExp('(?<![A-Z\\d])(2$_n{3})$_suelto($_n{1,2})$_suelto($_n{1,2})'
        '(?![A-Z\\d])')
  ),
  // 12/03/2027 · 12-03-27 · 12.03.27
  (
    'dma',
    RegExp('(?<![A-Z\\d])($_n{1,2}) ?[/.\\-]{1,2} ?($_n{1,2}) ?[/.\\-]{1,2} ?'
        '($_n{4}|$_n{2})(?!\\d)')
  ),
  // 12I03I27: la barra se leyó como letra
  (
    'dma?',
    RegExp(r'(?<![A-Z\d])(\d{2})[IL|](\d{2})[IL|](\d{4}|\d{2})(?!\d)')
  ),
  // 2027 MAR 12
  (
    'aMd',
    RegExp('(?<![A-Z\\d])(20\\d{2})$_entreMes$_mes$_entreMes(\\d{1,2})(?![\\d:])')
  ),
  // 12 MAR 2027 · 12DIC27 · 12 DE MARZO DE 2027
  (
    'dMa',
    RegExp('(?<![A-Z\\d])(\\d{1,2})$_entreMes$_mes$_entreMes'
        '(\\d{4}|\\d{2}(?!,? ?20\\d{2}(?!\\d)))(?!\\d)')
  ),
  // MAR 12 2027 · MAR 12, 27
  (
    'Mda',
    RegExp('(?<![A-Z\\d])$_mes$_entreMes(\\d{1,2})[ ,./\\-]+(\\d{4}|\\d{2})'
        '(?![\\d:])')
  ),
  // MAR 2027 · DIC/27 · DIC27
  (
    'Ma',
    RegExp('(?<![A-Z])$_mes$_entreMes(\\d{4}(?!\\d)|\\d{2}$_finCorto)')
  ),
  // 12 03 2027 · 12:03:2027
  (
    'dma',
    RegExp('(?<![A-Z\\d])(\\d{1,2})$_suelto(\\d{1,2})$_suelto(20\\d{2})(?!\\d)')
  ),
  // 03/2027 · 2027/03
  ('ma', RegExp(r'(?<![A-Z\d])(\d{1,2}) ?[/.\-] ?(20\d{2})(?!\d)')),
  ('am', RegExp(r'(?<![A-Z\d])(20\d{2}) ?[/.\-] ?(\d{1,2})(?![\d/.\-])')),

  // 12 03 27 · 12,03,27
  (
    'dma!',
    RegExp('(?<![A-Z\\d])(\\d{1,2})$_suelto(\\d{1,2})$_suelto(\\d{2})'
        '(?!\\d| ?[/.\\-:]\\d)')
  ),
  // 03 2027
  ('ma!', RegExp(r'(?<![A-Z\d])(\d{1,2}) (20\d{2})(?!\d)')),
  // 03/27 (mes y año) · 12/03 (día y mes, sin año)
  (
    'corta!',
    RegExp('(?<![A-Z\\d]|\\d[/.\\-:])(\\d{1,2})(?: ?[/.\\-] ?| )(\\d{2})'
        '$_finCorto')
  ),
  // 12 MAR (sin año)
  ('dM!', RegExp('(?<![A-Z\\d])(\\d{1,2})$_entreMes$_mes(?! ?\\d)')),
  // 12032027 · 20270312 · 120327 · 270312 · 0327
  (
    'pegada!',
    RegExp('(?<![A-Z\\d|]|\\d )($_n{8}|$_n{6}|\\d{4})'
        '(?![A-Z\\d|]| \\d{3}|[/.\\-:,]\\d)')
  ),
];

/// Una fecha en la línea, todavía sin unir con su etiqueta.
class _Candidata {
  _Candidata(
    this.anio,
    this.mes,
    this.dia, {
    this.ambigua = false,
    this.sinAnio = false,
  });

  final int anio;
  final int mes;
  final int? dia;
  final bool ambigua;
  final bool sinAnio;

  bool dudosa = false;

  /// Solo se acepta si una etiqueta dice que es una fecha.
  bool exigeEtiqueta = false;

  FechaEncontrada conTipo(TipoFecha tipo) => FechaEncontrada(
        anio: anio,
        mes: mes,
        dia: dia,
        tipo: tipo,
        dudosa: dudosa,
        ambigua: ambigua,
        sinAnio: sinAnio,
      );
}

/// null si la fecha no existe (31 de febrero, mes 14...).
_Candidata? _crear(int? anio, int? mes, int? dia, DateTime hoy,
    {bool ambigua = false}) {
  if (anio == null || mes == null || mes < 1 || mes > 12) return null;
  if (anio < 2000 || anio > hoy.year + 15) return null;
  if (dia != null && (dia < 1 || DateTime(anio, mes, dia).month != mes)) {
    return null;
  }
  return _Candidata(anio, mes, dia, ambigua: ambigua);
}

/// Día, mes y año en el orden chileno, o mes/día si no puede ser de otra forma.
///
/// Si el año de 2 cifras saldría muy antiguo, puede venir al revés
/// ("27/03/12" es 2027). Eso nunca se da por seguro.
_Candidata? _diaMesAnio(String a, int? mes, String c, DateTime hoy) {
  final primero = _numero(a);
  final ultimo = _numero(c);
  if (primero == null || ultimo == null) return null;
  final anio = c.length == 4 ? ultimo : 2000 + ultimo;

  final normal = _crear(anio, mes, primero, hoy);
  // 03/25/2027, al estilo de Estados Unidos
  if (normal == null) return _crear(anio, primero, mes, hoy);

  final alReves = 2000 + primero;
  if (c.length == 4 ||
      a.length < 2 ||
      anio >= hoy.year - 10 ||
      alReves < hoy.year - 10) {
    return normal;
  }
  return _crear(alReves, mes, ultimo, hoy, ambigua: true) ?? normal;
}

/// Con el mes escrito no hay duda de cuál es el mes: no se prueba mes/día.
_Candidata? _conMesEscrito(String dia, int? mes, String anio, DateTime hoy) {
  final c = _diaMesAnio(dia, mes, anio, hoy);
  return c?.mes == mes ? c : null;
}

/// Números sin separar: 12032027, 20270312, 120327, 0327.
_Candidata? _pegada(String t, DateTime hoy) {
  if (_letraONumero.allMatches(t).length > 2) return null; // es una palabra
  if (t.length == 4) {
    return _corta(_numero(t.substring(0, 2))!, _numero(t.substring(2))!, hoy,
        conDia: false);
  }
  final normal = _diaMesAnio(
      t.substring(0, 2), _numero(t.substring(2, 4)), t.substring(4), hoy);
  if (normal != null || t.length == 6) return normal;
  return _crear(_numero(t.substring(0, 4)), _numero(t.substring(4, 6)),
      _numero(t.substring(6)), hoy);
}

/// "03/27" es mes y año; "12/03", día y mes. No se confunden porque los años
/// posibles (hasta 10 atrás) son todos mayores que 12.
_Candidata? _corta(int a, int b, DateTime hoy, {bool conDia = true}) {
  if (b > 12) {
    return 2000 + b < hoy.year - 10 ? null : _crear(2000 + b, a, null, hoy);
  }
  return conDia ? _sinAnio(a, b, hoy) : null;
}

_Candidata? _sinAnio(int dia, int? mes, DateTime hoy) {
  if (mes == null || mes < 1 || mes > 12) return null;
  // 2028 es bisiesto: así "29/02" se acepta
  if (dia < 1 || DateTime(2028, mes, dia).month != mes) return null;
  return _Candidata(hoy.year, mes, dia, sinAnio: true);
}

/// "09/27" sin etiqueta también puede ser el vencimiento, si el mes trae sus dos
/// cifras y el año es cercano. Sin etiqueta nunca se da por seguro.
bool _esMesAnio(String texto, _Candidata c, DateTime hoy) =>
    !c.sinAnio &&
    RegExp(r'^\d{2} ?[/\-] ?\d{2}$').hasMatch(texto) &&
    c.anio >= hoy.year - 3 &&
    c.anio <= hoy.year + 8;

/// Fechas de la línea, con su inicio y su fin, de izquierda a derecha.
List<(int, int, _Candidata)> _fechasEnLinea(String linea, DateTime hoy) {
  final usados = <(int, int)>[];
  final halladas = <(int, int, _Candidata)>[];

  for (final (forma, patron) in _formatos) {
    final exige = forma.endsWith('!');
    for (final m in patron.allMatches(linea)) {
      if (usados.any((u) => m.start < u.$2 && m.end > u.$1)) continue;

      var corregida = forma == 'dma?';
      if (forma == 'amd' || forma == 'dma' || forma == 'pegada!') {
        final numeros = [for (var i = 1; i <= m.groupCount; i++) m[i]!].join();
        final letras = _letraONumero.allMatches(numeros).length;
        if (letras * 2 >= numeros.length) continue; // son palabras
        if (letras > 0) corregida = true;
      }

      // Se marca como usado aunque resulte inválido: si "31/02/2027" no es
      // fecha, tampoco debe leerse "02/2027" dentro de él
      if (!exige) usados.add((m.start, m.end));

      final c = switch (forma) {
        'amd' => _crear(_numero(m[1]!), _numero(m[2]!), _numero(m[3]!), hoy),
        'dma' || 'dma?' || 'dma!' =>
          _diaMesAnio(m[1]!, _numero(m[2]!), m[3]!, hoy),
        'aMd' =>
          _crear(int.parse(m[1]!), _numeroMes(m[2]!), int.parse(m[3]!), hoy),
        'dMa' => _conMesEscrito(m[1]!, _numeroMes(m[2]!), m[3]!, hoy),
        'Mda' => _conMesEscrito(m[2]!, _numeroMes(m[1]!), m[3]!, hoy),
        'Ma' => _crear(int.parse(m[2]!) + (m[2]!.length == 2 ? 2000 : 0),
            _numeroMes(m[1]!), null, hoy),
        'ma' || 'ma!' => _crear(int.parse(m[2]!), int.parse(m[1]!), null, hoy),
        'am' => _crear(int.parse(m[1]!), int.parse(m[2]!), null, hoy),
        'corta!' => _corta(int.parse(m[1]!), int.parse(m[2]!), hoy),
        'dM!' => _sinAnio(int.parse(m[1]!), _numeroMes(m[2]!), hoy),
        _ => _pegada(m[1]!, hoy),
      };
      if (c == null) continue;
      if (exige) usados.add((m.start, m.end));

      c.dudosa = exige || corregida;
      c.exigeEtiqueta = (exige && !(forma == 'corta!' &&
              !RegExp(r'[/.\-]$').hasMatch(linea.substring(0, m.start)) &&
              _esMesAnio(m[0]!, c, hoy))) ||
          (forma == 'Ma' &&
              m[2]!.length == 2 &&
              _mesesQueSonPalabras.contains(m[1]!));
      halladas.add((m.start, m.end, c));
    }
  }
  return halladas..sort((a, b) => a.$1.compareTo(b.$1));
}

// ---------------------------------------------------------------------------
// Lote, elaboración y vencimiento seguidos, sin etiquetas
// ---------------------------------------------------------------------------

const String _lote = r'(?:LOTE?|L)[ .:]*[A-Z0-9\-]{2,12}';
final String _corrida = '(?:$_n{8}|$_n{6}|$_n{4})';
const String _conBarra = r'(?:\d{2}[/.\-]\d{2})';

/// L0353 0426 0927 · 04/26 09/27 · 0426 0927 L0353.
/// Grupos: 1 y 4 = lote, 2 y 3 = las fechas.
final RegExp _dosSeguidas = RegExp(
    '(?<![A-Z\\d/.\\-])(?:($_lote) )?($_corrida|$_conBarra) ($_corrida|$_conBarra)'
    '(?: ($_lote)(?![A-Z\\d]))?'
    r'(?![A-Z\d]| ?[/.\-:]\d| \d)');

/// L0353 0927
final RegExp _loteYFecha =
    RegExp('(?<![A-Z\\d])$_lote ($_n{4})(?![A-Z\\d]| ?[/.\\-:]\\d| \\d)');

_Candidata? _sinSeparar(String t, DateTime hoy) {
  if (!RegExp(r'[/.\-]').hasMatch(t)) return _pegada(t, hoy);
  final partes = t.split(RegExp(r'[/.\-]')).map(int.parse).toList();
  return _corta(partes[0], partes[1], hoy, conDia: false);
}

/// Muchos envases imprimen el lote, la elaboración y el vencimiento uno tras
/// otro: "L0353 0426 0927" es lote 353, elaborado en abril de 2026 y vence en
/// septiembre de 2027. Se reconoce por el orden: la primera fecha ya pasó y la
/// segunda viene después. Lo leído se borra de [textos].
List<FechaEncontrada> _sacarSeguidas(List<String> textos, DateTime hoy) {
  final halladas = <FechaEncontrada>[];

  bool leer(String texto, RegExpMatch m) {
    final (lote, a, b) = (m[1] ?? m[4], m[2]!, m[3]!);
    if (a.length != b.length) return false;
    // Números pegados y sin lote: solo si no hay nada más en la línea
    final pegadas = !RegExp(r'[/.\-]').hasMatch(a);
    if (lote == null && pegadas && m[0]!.length != texto.length) return false;
    // "VENC 0927 ...": la etiqueta manda
    final antes = texto.substring(0, m.start);
    if (_etiquetas.first.$2.hasMatch(antes) && !_etiquetas[1].$2.hasMatch(antes)) {
      return false;
    }

    final elab = _sinSeparar(a, hoy), venc = _sinSeparar(b, hoy);
    if (elab == null || venc == null || elab.ambigua || venc.ambigua) return false;
    if ((elab.dia == null) != (venc.dia == null)) return false;
    final hecho = DateTime(elab.anio, elab.mes, elab.dia ?? 1);
    final vence = DateTime(venc.anio, venc.mes, venc.dia ?? 1);
    if (hecho.isAfter(hoy) || !vence.isAfter(hecho)) return false;
    if (venc.anio - elab.anio > 10) return false;

    for (final (c, tipo) in [
      (elab, TipoFecha.elaboracion),
      (venc, TipoFecha.vencimiento),
    ]) {
      halladas.add(FechaEncontrada(
        anio: c.anio,
        mes: c.mes,
        dia: c.dia,
        tipo: tipo,
        dudosa: true,
        deducida: true,
      ));
    }
    return true;
  }

  for (var i = 0; i < textos.length; i++) {
    // En una línea, o cada dato en la suya
    for (var largo = 1; largo <= 3 && i + largo <= textos.length; largo++) {
      final junto = textos.sublist(i, i + largo).join(' ');
      final m = _dosSeguidas.firstMatch(junto);
      if (m == null) continue;
      final entero = m[1] != null && m[0]!.length == junto.length;
      if (largo > 1 && !entero) continue;
      if (!leer(junto, m)) continue;
      textos[i] = junto.replaceRange(m.start, m.end, ' ');
      for (var k = 1; k < largo; k++) {
        textos[i + k] = '';
      }
      break;
    }
  }
  if (halladas.isNotEmpty) return halladas;

  // Lote y una sola fecha que aún no llega: no puede ser la elaboración, pero
  // sin la otra fecha no hay cómo comprobarlo
  for (var i = 0; i < textos.length; i++) {
    final m = _loteYFecha.firstMatch(textos[i]);
    final c = m == null ? null : _pegada(m[1]!, hoy);
    if (c == null || !DateTime(c.anio, c.mes + 1, 0).isAfter(hoy)) continue;
    if (c.anio > hoy.year + 8) continue;
    halladas.add(FechaEncontrada(
      anio: c.anio,
      mes: c.mes,
      tipo: TipoFecha.sinEtiqueta,
      dudosa: true,
    ));
    textos[i] = textos[i].replaceRange(m!.start, m.end, ' ');
  }
  return halladas;
}

// ---------------------------------------------------------------------------
// Unir cada fecha con su etiqueta
// ---------------------------------------------------------------------------

class _Etiqueta {
  const _Etiqueta(this.clase, this.linea, this.inicio, this.fin);
  final _Clase clase;
  final int linea, inicio, fin;

  /// Anuncia una fecha del producto (a diferencia del lote).
  bool get anunciaFecha =>
      clase == _Clase.vencimiento || clase == _Clase.elaboracion;

  TipoFecha get tipo => clase == _Clase.vencimiento
      ? TipoFecha.vencimiento
      : TipoFecha.elaboracion;
}

class _EnLinea {
  const _EnLinea(this.fecha, this.linea, this.inicio, this.fin);
  final _Candidata fecha;
  final int linea, inicio, fin;
}

/// Unas etiquetas seguidas y las fechas que vienen después de ellas.
class _Grupo {
  final List<_Etiqueta> etiquetas = [];
  final List<_EnLinea> fechas = [];
}

/// Todas las fechas que aparecen en las líneas, con su tipo según la etiqueta
/// que las acompaña: en la misma línea (antes o después) o en las de arriba.
///
/// [hoy] sirve para descartar años imposibles.
List<FechaEncontrada> buscarFechas(List<String> lineas, {DateTime? hoy}) {
  final ahora = hoy ?? DateTime.now();
  final textos = _unirAnioSuelto(lineas.map(_limpiar).toList());

  final seguidas = _sacarSeguidas(textos, ahora);

  // El texto se recorre como una fila de etiquetas y fechas
  final grupos = [_Grupo()];
  for (var i = 0; i < textos.length; i++) {
    final enLinea = [
      for (final (inicio, fin, f) in _fechasEnLinea(textos[i], ahora))
        _EnLinea(f, i, inicio, fin),
    ];
    final elementos = <(int, Object)>[
      for (final f in enLinea) (f.inicio, f),
      for (final (clase, patron) in _etiquetas)
        for (final m in patron.allMatches(textos[i]))
          if (!enLinea.any((f) => m.start < f.fin && m.end > f.inicio))
            (m.start, _Etiqueta(clase, i, m.start, m.end)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));

    for (final (_, e) in elementos) {
      if (e is _EnLinea) {
        grupos.last.fechas.add(e);
      } else {
        if (grupos.last.fechas.isNotEmpty) grupos.add(_Grupo());
        grupos.last.etiquetas.add(e as _Etiqueta);
      }
    }
  }

  final resultado = [
    ...seguidas,
    for (var g = 0; g < grupos.length; g++)
      ..._fechasDelGrupo(
          grupos[g], g + 1 < grupos.length ? grupos[g + 1] : null, textos),
  ];

  // Nada vence antes de fabricarse: si pasa, las etiquetas se leyeron mal
  final venc = resultado.where((f) => f.tipo == TipoFecha.vencimiento).toList();
  final elab = resultado.where((f) => f.tipo == TipoFecha.elaboracion).toList();
  final alReves = venc.length == 1 &&
      elab.length == 1 &&
      !venc.single.sinAnio &&
      !elab.single.sinAnio &&
      elab.single.ultimoDia.isAfter(venc.single.ultimoDia);
  if (!alReves) return resultado;
  return [
    for (final f in resultado)
      FechaEncontrada(
        anio: f.anio,
        mes: f.mes,
        dia: f.dia,
        tipo: TipoFecha.sinEtiqueta,
        dudosa: true,
        ambigua: f.ambigua,
      ),
  ];
}

List<FechaEncontrada> _fechasDelGrupo(
  _Grupo grupo,
  _Grupo? siguiente,
  List<String> textos,
) {
  if (grupo.fechas.isEmpty) return const [];

  // Si hay una fecha clara, los números dudosos alrededor son otra cosa
  final claras = grupo.fechas.where((f) => !f.fecha.exigeEtiqueta).toList();
  final fechas = claras.isEmpty ? grupo.fechas : claras;
  final primera = fechas.first;
  final exige = primera.fecha.exigeEtiqueta;

  // null = fecha que no es del producto
  var tipos = List<TipoFecha?>.filled(fechas.length, TipoFecha.sinEtiqueta);

  // Las etiquetas de la misma línea mandan; si no hay, las de arriba
  final mismaLinea =
      grupo.etiquetas.where((e) => e.linea == primera.linea).toList();
  var utiles = mismaLinea.where((e) => e.anunciaFecha).toList();
  if (utiles.isEmpty) {
    final otra = mismaLinea.lastOrNull;
    if (otra != null && otra.clase == _Clase.ajena) {
      tipos[0] = null; // "RES 1234 12/03/2024"
    } else if (otra != null &&
        !textos[otra.linea]
            .substring(otra.fin, primera.inicio)
            .contains(RegExp(r'\d'))) {
      // "LOTE 12/03/2026": esa fecha es el lote, no el vencimiento
      tipos[0] = exige ? null : TipoFecha.elaboracion;
    } else {
      utiles = grupo.etiquetas
          .where((e) => e.anunciaFecha && primera.linea - e.linea <= 4)
          .toList();
    }
  }

  // "VENCIMIENTO / EXP" es una sola etiqueta
  final distintas = <_Etiqueta>[];
  for (final e in utiles) {
    if (distintas.lastOrNull?.clase == e.clase) distintas.removeLast();
    distintas.add(e);
  }

  if (distintas.length >= 2 && distintas.length == fechas.length) {
    // "ELAB / VENC" y luego las dos fechas, en el mismo orden
    tipos = [for (final e in distintas) e.tipo];
  } else if (distintas.isNotEmpty) {
    final cercana = distintas.last;
    // "ELAB / VENC" con una sola fecha: no se sabe de cuál es
    final juntas = distintas.length >= 2 &&
        _sinNadaEntre(distintas[distintas.length - 2], cercana, textos);
    if (!juntas && primera.linea - cercana.linea <= (exige ? 1 : 2)) {
      tipos[0] = cercana.tipo;
    }
  } else if (grupo.etiquetas.isEmpty &&
      fechas.length == 1 &&
      siguiente != null &&
      siguiente.fechas.isEmpty) {
    // "12/03/2027 VENC": la etiqueta va después, y no anuncia otra fecha
    final despues = siguiente.etiquetas
        .where((e) => e.anunciaFecha && e.linea == primera.linea)
        .firstOrNull;
    if (despues != null) {
      tipos[0] = despues.tipo;
      primera.fecha.dudosa = true;
    }
  }

  final etiquetaAlLado = mismaLinea.any((e) => e.anunciaFecha);
  return [
    for (var i = 0; i < fechas.length; i++)
      if (tipos[i] case final tipo?)
        if (tipo != TipoFecha.sinEtiqueta || !fechas[i].fecha.exigeEtiqueta)
          // Sin año se confunde fácil: la etiqueta tiene que estar al lado
          if (!fechas[i].fecha.sinAnio || etiquetaAlLado)
            fechas[i].fecha.conTipo(tipo),
  ];
}

/// true si entre las dos etiquetas no hay más que "FECHA DE", "Y" o signos.
bool _sinNadaEntre(_Etiqueta a, _Etiqueta b, List<String> textos) {
  final entre = a.linea == b.linea
      ? textos[a.linea].substring(a.fin, b.inicio)
      : [
          textos[a.linea].substring(a.fin),
          for (var i = a.linea + 1; i < b.linea; i++) textos[i],
          textos[b.linea].substring(0, b.inicio),
        ].join(' ');
  final resto =
      entre.replaceAll(RegExp(r'\b(?:FECHA|FEC|F|DE|Y|AND|DATE)\b'), '');
  return !resto.contains(RegExp(r'[A-Z0-9]'));
}

// ---------------------------------------------------------------------------
// Respuesta
// ---------------------------------------------------------------------------

/// Lo que se entendió de una foto al buscar el vencimiento.
class LecturaVencimiento {
  const LecturaVencimiento(this.respuesta, {required this.segura});

  final String respuesta;

  /// false: conviene verla igual en otra foto antes de decirla.
  final bool segura;
}

String _fechaHablada(FechaEncontrada f) {
  final mes = _mesesHablados[f.mes - 1];
  if (f.sinAnio) return 'el ${f.dia} de $mes';
  return f.dia != null
      ? 'el ${f.dia} de $mes de ${f.anio}'
      : 'en $mes de ${f.anio}';
}

String _sinArticulo(FechaEncontrada f) => f.dia != null
    ? _fechaHablada(f)
    : '${_mesesHablados[f.mes - 1]} de ${f.anio}';

/// "Ya venció", "Faltan 3 días"... o '' si falta más de una semana.
String _cuantoFalta(FechaEncontrada f, DateTime hoy) {
  // En UTC: con el cambio de hora, un día puede durar 23 horas
  final fin = f.ultimoDia;
  final dias = DateTime.utc(fin.year, fin.month, fin.day)
      .difference(DateTime.utc(hoy.year, hoy.month, hoy.day))
      .inDays;
  if (dias < 0) return 'ya venció';
  if (dias == 0) return 'vence hoy';
  if (dias == 1) return 'falta 1 día';
  if (dias <= 7) return 'faltan $dias días';
  return '';
}

/// Busca el vencimiento, o devuelve null si no hay una fecha que sirva.
LecturaVencimiento? leerVencimiento(List<BloqueTexto> bloques, DateTime hoy) {
  final fechas = buscarFechas(lineasEnOrden(bloques), hoy: hoy);

  final conEtiqueta =
      fechas.where((f) => f.tipo == TipoFecha.vencimiento).toList();
  if (conEtiqueta.isNotEmpty) {
    final f = conEtiqueta.firstWhere(
      (f) => !f.dudosa && !f.ambigua && !f.sinAnio,
      orElse: () => conEtiqueta.first,
    );
    if (f.sinAnio) {
      return LecturaVencimiento(
        'Vence ${_fechaHablada(f)}. No veo el año en el envase.',
        segura: false,
      );
    }
    final falta = _cuantoFalta(f, hoy);
    if (f.ambigua) {
      final extra = falta.isEmpty ? '' : ' Si es así, $falta.';
      return LecturaVencimiento(
        'Creo que vence ${_fechaHablada(f)}, pero la fecha está escrita de una '
        'forma poco clara.$extra Confírmala con alguien.',
        segura: false,
      );
    }
    var extra = falta.isEmpty ? '' : ' ${_mayuscula(falta)}.';
    if (f.deducida) {
      // Se dicen las dos, para que se note si el orden era otro
      final elab = fechas
          .where((e) => e.deducida && e.tipo == TipoFecha.elaboracion)
          .first;
      extra += ' Elaborado ${_fechaHablada(elab)}.';
    }
    return LecturaVencimiento('Vence ${_fechaHablada(f)}.$extra',
        segura: !f.dudosa);
  }

  // Sin etiqueta: se dice con cuidado. Si solo hay fechas de elaboración, no
  // se responde (sería engañoso) y la guía sigue buscando.
  final elaboraciones = fechas.where((f) => f.tipo == TipoFecha.elaboracion);
  final sueltas = fechas
      .where((f) =>
          f.tipo == TipoFecha.sinEtiqueta &&
          elaboraciones.every((e) => f.ultimoDia.isAfter(e.ultimoDia)))
      .toList();
  if (sueltas.isEmpty) return null;

  sueltas.sort((a, b) => a.ultimoDia.compareTo(b.ultimoDia));
  final f = sueltas.last; // el vencimiento suele ser la fecha más lejana
  final inicio = sueltas.length == 1
      ? 'La única fecha que veo es ${_sinArticulo(f)}. Probablemente es el vencimiento.'
      : 'Veo varias fechas. La más lejana, que suele ser el vencimiento, '
          'es ${_sinArticulo(f)}.';
  final falta = _cuantoFalta(f, hoy);
  return LecturaVencimiento(
    falta.isEmpty ? inicio : '$inicio Si lo es, $falta.',
    segura: false,
  );
}

/// Respuesta a "¿cuándo vence?", o null si no hay una fecha que sirva.
String? responderVencimiento(List<BloqueTexto> bloques, DateTime hoy) =>
    leerVencimiento(bloques, hoy)?.respuesta;

String _mayuscula(String s) => s[0].toUpperCase() + s.substring(1);
