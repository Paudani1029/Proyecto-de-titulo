import 'lector_textos.dart';

// Lee precios con su contexto, como en las etiquetas y los carteles de feria:
// "1 X $1.000  3 X $2.500", "3x2", "ANTES / AHORA", "con tarjeta", "x kg"...
//
// 1. Se ubican los montos de cada línea y se mira qué hay antes y después de
//    cada uno ([leerPrecios]). Lo que falta se busca en las líneas vecinas.
// 2. Se arma la respuesta, haciendo las cuentas que ayudan a decidir: cuánto
//    sale cada uno y cuánto se ahorra ([responderPrecio]).

enum TipoPrecio {
  normal,
  oferta,

  /// Precio por kilo, por litro, por 100 gramos... (ver [PrecioEncontrado.medida]).
  porMedida,

  /// "AHORRA $500": no es un precio, es una rebaja.
  ahorro,

  /// "12 cuotas de $9.990".
  cuota,
  sinEtiqueta,
}

class PrecioEncontrado {
  const PrecioEncontrado({
    required this.pesos,
    this.centavos,
    required this.tipo,
    this.cantidad = 1,
    this.medida,
    this.cadaUno = false,
    this.condicion,
    this.sinSigno = false,
  });

  final int pesos;
  final int? centavos;
  final TipoPrecio tipo;

  /// 3 en "3 x $2.500". Con [cadaUno], es cuántos hay que llevar.
  final int cantidad;

  /// "kilo", "litro", "100 gramos"... En "2 kilos x $3.000" es "kilo".
  final String? medida;

  /// true si [pesos] es por cada uno ("llevando 3, $890 c/u").
  final bool cadaUno;

  /// "con tarjeta", "para socios"... null si es para todos.
  final String? condicion;

  /// true si no se vio el signo $ ni otra señal de que es un precio.
  final bool sinSigno;

  /// Sin puntos de miles: la voz lee "1990" como "mil novecientos noventa".
  String get hablado =>
      centavos == null ? '$pesos pesos' : '$pesos coma $centavos';

  /// Lo que se paga en total por llevar [cantidad].
  int get total => cadaUno ? pesos * cantidad : pesos;

  PrecioEncontrado conTipo(TipoPrecio t) => PrecioEncontrado(
        pesos: pesos,
        centavos: centavos,
        tipo: t,
        cantidad: cantidad,
        medida: medida,
        cadaUno: cadaUno,
        condicion: condicion,
        sinSigno: sinSigno,
      );

  @override
  bool operator ==(Object other) =>
      other is PrecioEncontrado &&
      other.pesos == pesos &&
      other.centavos == centavos &&
      other.tipo == tipo &&
      other.cantidad == cantidad &&
      other.medida == medida &&
      other.condicion == condicion;

  @override
  int get hashCode =>
      Object.hash(pesos, centavos, tipo, cantidad, medida, condicion);

  @override
  String toString() => '$cantidad x $pesos ${tipo.name}'
      '${medida == null ? '' : ' /$medida'}'
      '${cadaUno ? ' c/u' : ''}${condicion == null ? '' : ' $condicion'}';
}

/// Una promoción que no dice cuánto se paga.
sealed class Promocion {
  const Promocion();
}

/// "3x2", "lleva 3 paga 2".
class LlevaPaga extends Promocion {
  const LlevaPaga(this.lleva, this.paga);
  final int lleva, paga;

  @override
  bool operator ==(Object other) =>
      other is LlevaPaga && other.lleva == lleva && other.paga == paga;
  @override
  int get hashCode => Object.hash(lleva, paga);
  @override
  String toString() => '${lleva}x$paga';
}

/// "30% de descuento" o, con [segundaUnidad], "50% en la segunda unidad".
class Descuento extends Promocion {
  const Descuento(this.porcentaje, {this.segundaUnidad = false, this.hasta = false});
  final int porcentaje;
  final bool segundaUnidad;

  /// "HASTA 40%": puede ser menos para este producto.
  final bool hasta;

  @override
  bool operator ==(Object other) =>
      other is Descuento &&
      other.porcentaje == porcentaje &&
      other.segundaUnidad == segundaUnidad;
  @override
  int get hashCode => Object.hash(porcentaje, segundaUnidad);
  @override
  String toString() => '-$porcentaje%${segundaUnidad ? ' 2da' : ''}';
}

/// Todo lo que se entendió de una etiqueta.
class LecturaPrecios {
  const LecturaPrecios(this.precios, this.promociones);
  final List<PrecioEncontrado> precios;
  final List<Promocion> promociones;
}

// ---------------------------------------------------------------------------
// Limpieza
// ---------------------------------------------------------------------------

/// Mayúsculas, sin tildes, y corrige lo que el lector suele confundir dentro
/// de un precio: "$1.9O0" -> "$1.900", "S2.990" -> "$2.990".
String _limpiar(String linea) {
  var t = linea.toUpperCase();
  const raros = 'ÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛ×*＄–—';
  const comunes = r'AAAAEEEEIIIIOOOOUUUUXX$--';
  for (var i = 0; i < raros.length; i++) {
    t = t.replaceAll(raros[i], comunes[i]);
  }
  t = t.replaceAllMapped(
    RegExp(r'(?<=[\d/.\-])[OQD](?=[\d/.\-])|(?<=[\d/.\-])[OQD]$'),
    (_) => '0',
  );
  t = t.replaceAllMapped(RegExp(r'(?<=[\d/.\-])[IL|](?=[\d/.\-])'), (_) => '1');
  t = t.replaceAllMapped(
    RegExp(r'(?<![A-Z\d])S(?= ?\d{1,3}[.,]\d{3}(?!\d))'),
    (_) => r'$',
  );
  // "2 lucas" -> "$2000", "a luca" -> "a $1000"
  t = t.replaceAllMapped(RegExp('(?<![A-Z\\d.,])($_cantidad) ?LU[CK]AS?(?![A-Z])'),
      (m) => '\$${_numero(m[1]!)}000');
  t = t.replaceAllMapped(
      RegExp(r'(?<![A-Z])(X|POR|A) LU[CK]A(?![A-Z])'), (m) => '${m[1]} \$1000');
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

// ---------------------------------------------------------------------------
// Vocabulario de las etiquetas
// ---------------------------------------------------------------------------

const Map<String, int> _numeros = {
  'UNO': 1, 'UNA': 1, 'UN': 1, 'DOS': 2, 'TRES': 3, 'CUATRO': 4, 'CINCO': 5,
  'SEIS': 6, 'SIETE': 7, 'OCHO': 8, 'NUEVE': 9, 'DIEZ': 10, 'ONCE': 11,
  'DOCE': 12, 'MEDIA DOCENA': 6, 'DOCENA': 12,
};
final String _cantidad = '(?:\\d{1,2}|${_numeros.keys.join('|')})';

int _numero(String t) => _numeros[t] ?? int.parse(t);

/// Tamaños de envase: en "6 X 330 ML" el 330 no es un precio.
const String _noEsTamano = r'(?! ?(?:G|GR|GRS|GRAMOS|KGS?|MG|ML|CC|CL|L|LTS?|'
    r'LITROS?|CM|MM|MTS?|M|OZ|W|V|HOJAS|TABLETAS|COMPRIMIDOS|CAPSULAS|SOBRES|'
    r'ROLLOS|PORCIONES)(?![A-Z]))';

const String _unidades = r'(?:UNIDADES|UNIDAD|UNIDS?|UNDS?|UNS?|U)(?![A-Z])\.?';
const String _envases = r'(?:BANDEJAS?|PAQUETES?|MALLAS?|BOLSAS?|CAJAS?|LATAS?|'
    r'BOTELLAS?|FRASCOS?|PARES|PAR)(?![A-Z])';
const String _kilos = r'(?:KILOS?|KGS?|LITROS?|LTS?)(?![A-Z])';
const String _llevando = r'(?:LLEVA(?:NDO|R)?|LLEVE|COMPRA(?:NDO)?|PACK|'
    r'PROMO(?:CION)?|OFERTA|DESDE)(?: DE)?:?';

/// Cantidad justo antes del monto: "3 X", "LLEVA 3", "TRES POR", "2 KILOS A".
/// Grupos: 1 = "lleva", 2 = cantidad, 3 = qué cosa, 4 = "x", "por", "a".
final RegExp _cantidadAntes = RegExp(
  '(?:^|[^A-Z\\d.,])($_llevando )?($_cantidad)(?![\\d.,]) ?'
  '($_unidades|$_envases|$_kilos)? ?((?:X|POR|A)(?![A-Z])|=)?'
  r' ?(?:SOLO |SOLAMENTE )?$',
);

/// Cantidad justo después del monto: "$2.500 X 3", "$2.500 LOS 3".
final RegExp _cantidadDespues = RegExp(
  '^(?:\\.?-)? ?(?:X|POR|LOS|LAS|LLEVANDO) ?($_cantidad)(?![\\d.,A-Z])'
  '(?: ?(?:$_unidades|$_envases))?(?! ?[X%])$_noEsTamano',
);

// "$2.500 3 UNIDADES", al final de la línea
final RegExp _cantidadAlFinal =
    RegExp('^ ?($_cantidad) ?(?:$_unidades|$_envases)\$');

final RegExp _cadaUnoDespues = RegExp(
  r'^(?:\.?-)? ?(?:PESOS )?(?:C ?/ ?U|CU|C\. ?U\.?|CADA UN[OA]|CADA|LA UNIDAD|'
  r'(?:X|POR|/) ?UNIDAD|(?:X|POR|/) ?UND?|UNIDAD)(?![A-Z])',
);

const String _cualMedida = r'(100 ?(?:GRAMOS|GRS?|G)|100 ?(?:ML|CC)|KILO|KGS?|'
    r'LITRO|LTS?|L|METRO|MTS?)(?![A-Z])';
final RegExp _medidaDespues = RegExp(
  '^(?:\\.?-)? ?(?:PESOS )?(?:(?:X|POR|/|EL|CADA|C/) ?(?:1 )?$_cualMedida'
  r'|(KILO|KG)(?![A-Z]))',
);
// "x kg", "por kilo", "/kg"; NO "Arroz 1 kg" (eso es el tamaño del envase)
final RegExp _medidaAntes =
    RegExp('(?:(?<![A-Z\\d])(?<!\\d )(?:X|POR|EL)|/) ?(?:1 )?$_cualMedida');

String _nombreMedida(String t) {
  if (t.startsWith('100')) return t.contains('G') ? '100 gramos' : '100 mililitros';
  if (t.startsWith('K')) return 'kilo';
  return t.startsWith('M') ? 'metro' : 'litro';
}

final RegExp _palabraOferta = RegExp(
    r'(?<![A-Z])(?:OFERTA|OFERTON|AHORA|PROMO\w*|LIQUIDACION|REBAJAD[OA])(?![A-Z])');
final RegExp _palabraNormal =
    RegExp(r'(?<![A-Z])(?:ANTES|NORMAL|REGULAR|REF|REFERENCIA)(?![A-Z])');
final RegExp _palabraAhorro =
    RegExp(r'(?<![A-Z])(?:AHORR[AEO]S?|DCTO|DESCUENTO|MENOS)(?![A-Z])');
final RegExp _palabraCuota = RegExp(r'(?<![A-Z])CUOTAS?(?![A-Z])');
final RegExp _cuotasAntes = RegExp(r'(\d{1,2}) ?(?:X ?)?CUOTAS?(?![A-Z])');

/// La última etiqueta del texto es la que está más cerca del monto.
TipoPrecio? _tipoEn(String texto) {
  var lugar = -1;
  TipoPrecio? tipo;
  for (final (t, patron) in [
    (TipoPrecio.oferta, _palabraOferta),
    (TipoPrecio.normal, _palabraNormal),
    (TipoPrecio.ahorro, _palabraAhorro),
    (TipoPrecio.cuota, _palabraCuota),
  ]) {
    final m = patron.allMatches(texto).lastOrNull;
    if (m != null && m.start > lugar) {
      lugar = m.start;
      tipo = t;
    }
  }
  return tipo;
}

final List<(RegExp, String)> _condiciones = [
  (RegExp(r'(?<![A-Z])(?:TARJETA|CMR)(?![A-Z])'), 'con tarjeta'),
  (RegExp(r'(?<![A-Z])(?:SOCIOS?|PRECIO CLUB)(?![A-Z])'), 'para socios'),
  (RegExp(r'(?<![A-Z])EFECTIVO(?![A-Z])'), 'en efectivo'),
  (RegExp(r'(?<![A-Z])TRANSFERENCIA(?![A-Z])'), 'con transferencia'),
  (RegExp(r'(?<![A-Z])(?:INTERNET|ONLINE)(?![A-Z])'), 'por internet'),
  (RegExp(r'(?<![A-Z])APP(?![A-Z])'), 'con la aplicación de la tienda'),
];

String? _condicionEn(String texto) {
  for (final (patron, dicho) in _condiciones) {
    if (patron.hasMatch(texto)) return dicho;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Promociones sin monto
// ---------------------------------------------------------------------------

final RegExp _llevaPaga = RegExp(
  '(?:LLEVA|LLEVE|LLEVANDO) ($_cantidad)(?![A-Z\\d]) ?(?:$_unidades)? ?[,Y]? ?'
  '(?:PAGA|PAGUE|PAGAS|PAGANDO)(?: SOLO)? ($_cantidad)(?![A-Z\\d])',
);
final RegExp _nxm = RegExp(
    '(?<![\\d.,A-Z/\$])(\\d{1,2}) ?(?:X|POR) ?(\\d{1,2})(?![\\d%]|[.,]\\d| ?X ?\\d)$_noEsTamano');
const String _segunda = r'(?:2 ?D?[AO]\.?|SEGUND[AO]) ?(?:UNIDAD|UNID?\.?|UN\.?|PRODUCTO)';
final RegExp _segundaPorcentaje = RegExp(
    '$_segunda[A-Z ]{0,12}?-? ?(\\d{1,2}) ?%|(\\d{1,2}) ?%[A-Z. ]{0,18}$_segunda');
final RegExp _segundaMitad = RegExp('$_segunda[A-Z ]{0,6} MITAD(?: DE PRECIO)?');
final RegExp _porcentaje = RegExp(
    r'(HASTA (?:UN )?)?(?:-|MENOS )? ?(?<!\d)(\d{1,2}) ?% ?(?:DE )?(?:DCTOS?|DESCUENTO|DESC|DTO|OFF|MENOS)(?![A-Z])'
    r'|(?<![\d])-(\d{1,2}) ?%'
    r'|(?:DCTO|DESCUENTO|DESC)\.? ?(?:DE )?(\d{1,2}) ?%');

/// Saca las promociones de la línea y deja espacios en su lugar, para que sus
/// números no se confundan con cantidades ni precios.
String _sacarPromociones(String linea, List<Promocion> promos) {
  var t = linea;
  void sacar(RegExp patron, Promocion? Function(RegExpMatch) leer) {
    t = t.replaceAllMapped(patron, (match) {
      final m = match as RegExpMatch;
      final promo = leer(m);
      if (promo == null) return m[0]!;
      if (!promos.contains(promo)) promos.add(promo);
      return ' ' * m[0]!.length;
    });
  }

  LlevaPaga? llevaPaga(RegExpMatch m) {
    final lleva = _numero(m[1]!), paga = _numero(m[2]!);
    return lleva > paga && paga > 0 && lleva <= 12 ? LlevaPaga(lleva, paga) : null;
  }

  sacar(_llevaPaga, llevaPaga);
  sacar(_nxm, llevaPaga);
  sacar(_segundaMitad, (_) => const Descuento(50, segundaUnidad: true));
  sacar(_segundaPorcentaje,
      (m) => Descuento(int.parse(m[1] ?? m[2]!), segundaUnidad: true));
  sacar(_porcentaje, (m) {
    final n = int.parse(m[2] ?? m[3] ?? m[4]!);
    return n == 0 ? null : Descuento(n, hasta: m[1] != null);
  });
  return t;
}

// ---------------------------------------------------------------------------
// Montos
// ---------------------------------------------------------------------------

const String _monto = r'\d{1,3}(?:[.,]\d{3})+(?!\d)|\d{1,7}(?!\d)';

// $1.990 · $ 12.490 · $990 · $1 990 · $1,99
final RegExp _conSigno = RegExp(
  '\\\$ ?(\\d{1,2} \\d{3}(?![\\d.,])$_noEsTamano|$_monto)(?:,(\\d{1,2})(?!\\d))?(?![.,]?\\d)',
);

/// Sin el signo $, pero con otra señal de que es un precio.
final List<RegExp> _sinSignoPeroClaro = [
  // "PRECIO 1.990"
  RegExp(r'(?<![A-Z])(?:PRECIO|VALOR|OFERTA|AHORA|ANTES|NORMAL)(?![A-Z])[^\d$%]{0,15}'
      '(\\d{1,3}(?:\\.\\d{3})+|\\d{3,6})(?![.,]?\\d)$_noEsTamano'),
  // "3 POR 2500", "UNO A 1000"
  RegExp('(?<![A-Z\\d.,/])$_cantidad ?(?:$_unidades|$_envases|$_kilos)? ?(?:X|POR|A|=) ?'
      '(\\d{1,3}\\.\\d{3}|\\d{2,5}0)(?![.,]?\\d)(?! ?%)$_noEsTamano'),
  // "3 PARES 2.500", "TRES 2500", si no hay nada más en la línea
  RegExp('^(?:\\d{1,2} ?(?:$_unidades|$_envases)|(?:${_numeros.keys.join('|')})'
      '(?: ?(?:$_unidades|$_envases))?) ?(\\d{1,3}\\.\\d{3}|\\d{2,5}0)\$'),
  // "1.000 C/U", "1000 PESOS", "1.000.-"
  RegExp(r'(?<![\d.,A-Z])(\d{1,3}\.\d{3}|\d{2,5}0)'
      r'(?=\.-| ?PESOS(?![A-Z])| ?C ?/ ?U(?![A-Z])| ?CADA UN[OA](?![A-Z]))'),
];
// "1.990" solo en su línea: seguramente el lector se saltó el signo
final RegExp _montoSolo = RegExp(r'^(\d{1,3}\.\d{3})(?:\.?-)?$');

class _Monto {
  const _Monto(this.inicio, this.fin, this.pesos, this.centavos);

  /// [inicio] incluye el signo $.
  final int inicio, fin, pesos;
  final int? centavos;
}

int _aPesos(String t) => int.parse(t.replaceAll(RegExp(r'[., ]'), ''));

List<_Monto> _montosEn(String linea) {
  final montos = [
    for (final m in _conSigno.allMatches(linea))
      if (_aPesos(m[1]!) > 0 || m[2] != null)
        _Monto(m.start, m.end, _aPesos(m[1]!),
            m[2] == null ? null : int.parse(m[2]!)),
  ];
  for (final patron in _sinSignoPeroClaro) {
    for (final m in patron.allMatches(linea)) {
      final fin = m.end;
      final inicio = fin - m[1]!.length;
      if (montos.any((x) => inicio < x.fin && fin > x.inicio)) continue;
      montos.add(_Monto(inicio, fin, _aPesos(m[1]!), null));
    }
  }
  return montos..sort((a, b) => a.inicio.compareTo(b.inicio));
}

// ---------------------------------------------------------------------------
// Unir cada monto con su contexto
// ---------------------------------------------------------------------------

/// "3 X": cuántos y, si es por peso, de qué medida.
typedef _Cuantos = ({int cantidad, String? medida});

_Cuantos? _cuantosAntes(String texto) {
  final m = _cantidadAntes.firstMatch(texto);
  if (m == null) return null;
  final cosa = m[3];
  final esPeso = cosa != null && RegExp('^$_kilos').hasMatch(cosa);
  final esPalabra = _numeros.containsKey(m[2]);
  // "3" a secas no basta: podría ser "GRADO 2 $1.990". "2 KG $3.000" tampoco
  // (es el tamaño del envase), pero "2 KILOS $3.000" sí.
  final claro = m[1] != null ||
      m[4] != null ||
      (esPeso ? cosa.startsWith('KILO') : cosa != null || esPalabra);
  if (!claro) return null;
  final cantidad = _numero(m[2]!);
  if (cantidad < 1 || cantidad > 48) return null;
  return (cantidad: cantidad, medida: esPeso ? _nombreMedida(cosa) : null);
}

/// Lo que dicen las líneas sin monto que están sobre un precio.
class _Arriba {
  final List<(_Cuantos, int)> cuantos = [];
  final List<(TipoPrecio, int)> tipos = [];
  (String, int)? condicion;
  bool variosCuantos = false, variosTipos = false;

  void agregar(String linea, int numero, {required bool conCondicion}) {
    final c = _cuantosAntes(linea);
    if (c != null) cuantos.add((c, numero));
    final t = _tipoEn(linea);
    if (t != null) tipos.add((t, numero));
    final cond = conCondicion ? _condicionEn(linea) : null;
    if (cond != null) condicion = (cond, numero);
    variosCuantos = cuantos.length > 1;
    variosTipos = tipos.length > 1;
  }

  /// Una sola etiqueta vale para el precio que sigue. Si hay varias seguidas
  /// ("1 X", "3 X" y luego los dos precios), se reparten en orden.
  static T? _tomar<T>(List<(T, int)> lista, bool varios, int linea) {
    if (lista.isEmpty) return null;
    if (varios) return lista.removeAt(0).$1;
    final (valor, donde) = lista.removeLast();
    return linea - donde <= 2 ? valor : null;
  }

  _Cuantos? tomarCuantos(int linea) => _tomar(cuantos, variosCuantos, linea);
  TipoPrecio? tomarTipo(int linea) => _tomar(tipos, variosTipos, linea);

  String? tomarCondicion(int linea) {
    final c = condicion;
    condicion = null;
    return c != null && linea - c.$2 <= 2 ? c.$1 : null;
  }
}

/// Precios y promociones de las líneas, en el orden en que aparecen.
LecturaPrecios leerPrecios(List<String> lineas) {
  final promos = <Promocion>[];
  final textos = [
    for (final l in lineas) _sacarPromociones(_limpiar(l), promos),
  ];
  final montos = textos.map(_montosEn).toList();
  final precios = <PrecioEncontrado>[];
  final arriba = _Arriba();

  // ¿La línea [i] es solo una nota del precio de arriba? ("C/U", "CON TARJETA")
  bool esNota(int i, bool Function(String) condicion) =>
      i < textos.length &&
      montos[i].isEmpty &&
      condicion(textos[i]) &&
      (i + 1 >= textos.length || montos[i + 1].isEmpty);

  for (var i = 0; i < textos.length; i++) {
    final texto = textos[i];
    final enLinea = montos[i];
    if (enLinea.isEmpty) {
      final yaUsada = i > 0 &&
          montos[i - 1].isNotEmpty &&
          esNota(i, (t) => _condicionEn(t) != null);
      arriba.agregar(texto, i, conCondicion: !yaUsada);
      continue;
    }

    // "$2.990 NORMAL  $1.990 OFERTA": las etiquetas van después de cada precio
    final etiquetaDespues = texto.substring(0, enLinea.first.inicio).trim().isEmpty &&
        _tipoEn(texto.substring(enLinea.last.fin)) != null;

    var desde = 0;
    for (var k = 0; k < enLinea.length; k++) {
      final m = enLinea[k];
      final ultimo = k == enLinea.length - 1;
      final antes = texto.substring(desde, m.inicio);
      final despues =
          texto.substring(m.fin, ultimo ? texto.length : enLinea[k + 1].inicio);
      desde = m.fin;

      // --- Lo que va pegado después: "c/u", "x kg", "los 3" ---
      var cadaUno = false;
      String? medida;
      int? cantidad;
      final cu = _cadaUnoDespues.firstMatch(despues);
      final med = _medidaDespues.firstMatch(despues);
      final cant = _cantidadDespues.firstMatch(despues) ??
          (ultimo ? _cantidadAlFinal.firstMatch(despues) : null);
      if (cu != null) {
        cadaUno = true;
        desde += cu.end;
      } else if (med != null) {
        medida = _nombreMedida(med[1] ?? med[2]!);
        desde += med.end;
      } else if (cant != null) {
        cantidad = _numero(cant[1]!);
        desde += cant.end;
      }

      // --- Lo que va antes: "3 x", "x kg", "cuotas de" ---
      var cuantos = cantidad == null ? _cuantosAntes(antes) : null;
      medida ??= switch (_medidaAntes.allMatches(antes).lastOrNull) {
        final x? when cuantos == null => _nombreMedida(x[1]!),
        _ => null,
      };
      if (cuantos == null && cantidad == null && medida == null) {
        cuantos = arriba.tomarCuantos(i);
      }

      // --- La línea de abajo: "C/U" o "X KG" en letra chica ---
      if (ultimo && !cadaUno && medida == null && i + 1 < textos.length) {
        final abajo = textos[i + 1];
        if (montos[i + 1].isEmpty) {
          final cuAbajo = _cadaUnoDespues.firstMatch(abajo);
          final medAbajo = _medidaDespues.firstMatch(abajo);
          // En "4 X $1.000", "C/U", "$300" el "c/u" es del precio que sigue
          final esDelSiguiente = (cuantos?.cantidad ?? cantidad ?? 1) > 1 &&
              i + 2 < textos.length &&
              montos[i + 2].isNotEmpty;
          if (cuAbajo != null && cuAbajo.end == abajo.length && !esDelSiguiente) {
            cadaUno = true;
          } else if (medAbajo != null && medAbajo.end == abajo.length) {
            medida = _nombreMedida(medAbajo[1] ?? medAbajo[2]!);
          }
        }
      }

      // --- Oferta, normal, ahorro... ---
      final tipo = (etiquetaDespues
              ? _tipoEn(despues)
              : _tipoEn(antes) ?? (ultimo ? _tipoEn(despues) : null)) ??
          arriba.tomarTipo(i);
      final cuotas = _cuotasAntes.firstMatch(antes);

      // --- Con tarjeta, para socios... ---
      var condicion = _condicionEn(antes) ?? (ultimo ? _condicionEn(despues) : null);
      if (condicion == null && ultimo && esNota(i + 1, (t) => _condicionEn(t) != null)) {
        condicion = _condicionEn(textos[i + 1]);
      }
      condicion ??= arriba.tomarCondicion(i);

      final esCuota = tipo == TipoPrecio.cuota || cuotas != null;
      final n = cuotas != null ? int.parse(cuotas[1]!) : cantidad ?? cuantos?.cantidad ?? 1;
      final esMedida = !esCuota && medida != null;
      // "1 KILO A $1.990" también es un precio por kilo
      final unKilo = !esCuota && n == 1 && cuantos?.medida != null;
      precios.add(PrecioEncontrado(
        pesos: m.pesos,
        centavos: m.centavos,
        cantidad: esMedida ? 1 : n,
        medida: medida ?? cuantos?.medida,
        cadaUno: cadaUno,
        condicion: condicion,
        tipo: esCuota
            ? TipoPrecio.cuota
            : tipo == TipoPrecio.ahorro
                ? TipoPrecio.ahorro
                : esMedida || unKilo
                    ? TipoPrecio.porMedida
                    : tipo ?? TipoPrecio.sinEtiqueta,
      ));
    }
  }

  if (precios.isEmpty) {
    for (final t in textos) {
      final m = _montoSolo.firstMatch(t);
      if (m == null) continue;
      precios.add(PrecioEncontrado(
        pesos: _aPesos(m[1]!),
        tipo: TipoPrecio.sinEtiqueta,
        sinSigno: true,
      ));
    }
  }

  _deducirOferta(precios, promos);

  // Sin repetidos. Una oferta más cara que lo normal es una etiqueta mal leída
  final unicos = <PrecioEncontrado>[];
  for (final p in precios) {
    if (!unicos.contains(p)) unicos.add(p);
  }
  final normal = _unico(unicos, TipoPrecio.normal);
  final oferta = _unico(unicos, TipoPrecio.oferta);
  final alReves = normal != null && oferta != null && oferta.pesos > normal.pesos;
  return LecturaPrecios([
    for (final p in unicos)
      alReves && (identical(p, normal) || identical(p, oferta))
          ? p.conTipo(TipoPrecio.sinEtiqueta)
          : p,
  ], promos);
}

/// "-25%  $7.490  $9.990": si el descuento calza con los dos precios, el menor
/// es la oferta y el mayor el normal.
void _deducirOferta(List<PrecioEncontrado> precios, List<Promocion> promos) {
  final porcentajes = promos.whereType<Descuento>().where((d) => !d.segundaUnidad);
  if (precios.length != 2 || porcentajes.length != 1) return;
  if (precios.any((p) =>
      p.tipo != TipoPrecio.sinEtiqueta || p.cantidad > 1 || p.condicion != null)) {
    return;
  }
  final menor = precios[0].pesos < precios[1].pesos ? 0 : 1;
  final normal = precios[1 - menor].pesos;
  final rebaja = (normal - precios[menor].pesos) * 100 / normal;
  if ((rebaja - porcentajes.single.porcentaje).abs() > 1.5) return;
  precios[menor] = precios[menor].conTipo(TipoPrecio.oferta);
  precios[1 - menor] = precios[1 - menor].conTipo(TipoPrecio.normal);
}

/// El precio de una unidad con ese tipo, si hay uno solo.
PrecioEncontrado? _unico(List<PrecioEncontrado> precios, TipoPrecio tipo) {
  final lista = precios
      .where((p) => p.tipo == tipo && p.cantidad == 1 && p.condicion == null)
      .toList();
  return lista.length == 1 ? lista.single : null;
}

// ---------------------------------------------------------------------------
// Respuesta
// ---------------------------------------------------------------------------

String _enumerar(List<String> cosas) => cosas.length == 1
    ? cosas.single
    : '${cosas.sublist(0, cosas.length - 1).join(', ')} y ${cosas.last}';

/// 2500 entre 3 -> "a unos 833 pesos"; 2000 entre 2 -> "a 1000 pesos".
String _saleA(int total, int cantidad) {
  final cada = (total / cantidad).round();
  return total % cantidad == 0 ? 'a $cada pesos' : 'a unos $cada pesos';
}

/// "3 x $2.500": cuánto sale cada uno y si conviene frente a [unidad].
String _decirPack(PrecioEncontrado p, int? unidad) {
  final n = p.cantidad;
  final cond = p.condicion == null ? '' : ', ${p.condicion}';
  final medida = p.medida;
  final String inicio;
  if (p.cadaUno) {
    inicio = 'Llevando $n, cada uno sale a ${p.pesos} pesos$cond: '
        '${p.total} en total';
  } else if (medida != null) {
    inicio = '$n ${medida}s por ${p.pesos} pesos$cond: '
        'el $medida sale ${_saleA(p.total, n)}';
  } else {
    inicio = '$n por ${p.pesos} pesos$cond: cada uno sale ${_saleA(p.total, n)}';
  }
  if (unidad == null) return '$inicio.';
  final ahorro = unidad * n - p.total;
  if (ahorro > 0) return '$inicio, y ahorras $ahorro pesos.';
  if (ahorro == 0) return '$inicio, lo mismo que comprando de a uno.';
  return '$inicio. Ojo: sale más caro que comprar de a uno.';
}

String _decirPromocion(Promocion promo, int? unidad, {required bool hayNormal}) {
  switch (promo) {
    case LlevaPaga(:final lleva, :final paga):
      final inicio = 'Promoción: llevas $lleva y pagas $paga';
      return unidad == null
          ? '$inicio.'
          : '$inicio. Los $lleva salen ${unidad * paga} pesos, '
              'cada uno ${_saleA(unidad * paga, lleva)}.';
    case Descuento(:final porcentaje, segundaUnidad: true):
      final inicio =
          'Promoción: la segunda unidad tiene $porcentaje por ciento de descuento';
      if (unidad == null) return '$inicio.';
      final dos = (unidad * (200 - porcentaje) / 100).round();
      return '$inicio. Llevando dos pagas $dos pesos.';
    case Descuento(:final porcentaje, :final hasta):
      final cuanto = hasta ? 'hasta $porcentaje' : '$porcentaje';
      // Con "antes" y "ahora" ya se sabe que el precio trae el descuento
      final duda = unidad == null || hayNormal
          ? ''
          : ' No sé si el precio ya lo incluye.';
      return 'Tiene $cuanto por ciento de descuento.$duda';
  }
}

/// Respuesta a "¿cuánto cuesta?", o null si no hay precios ni promociones.
String? responderPrecio(List<BloqueTexto> bloques) {
  final lectura = leerPrecios(lineasEnOrden(bloques));
  final precios = lectura.precios;
  if (precios.isEmpty && lectura.promociones.isEmpty) return null;

  if (precios.length == 1 && precios.single.sinSigno) {
    return 'Creo que cuesta ${precios.single.hablado}, '
        'pero no veo bien el signo peso.';
  }

  List<PrecioEncontrado> de(TipoPrecio t) => [
        for (final p in precios)
          if (p.tipo == t && p.cantidad == 1 && p.condicion == null) p,
      ];
  final ofertas = de(TipoPrecio.oferta);
  final normales = de(TipoPrecio.normal);
  final sueltos = de(TipoPrecio.sinEtiqueta);
  final packs = [
    for (final p in precios)
      if (p.cantidad > 1 && p.tipo != TipoPrecio.cuota && p.tipo != TipoPrecio.ahorro) p,
  ]..sort((a, b) => a.cantidad.compareTo(b.cantidad));
  final condicionados = [
    for (final p in precios)
      if (p.cantidad == 1 &&
          p.condicion != null &&
          p.tipo != TipoPrecio.porMedida &&
          p.tipo != TipoPrecio.cuota &&
          p.tipo != TipoPrecio.ahorro)
        p,
  ];
  final porMedida = precios.where((p) => p.tipo == TipoPrecio.porMedida).toList();

  // Lo que se paga hoy por uno. Si hay varios candidatos, no se adivina
  final actual = ofertas.length == 1
      ? ofertas.single
      : ofertas.isEmpty && sueltos.length == 1
          ? sueltos.single
          : null;
  final base = actual ??
      (ofertas.isEmpty && sueltos.isEmpty && normales.length == 1
          ? normales.single
          : null);
  final unidad = base == null || base.centavos != null ? null : base.pesos;
  final normal = normales.length == 1 ? normales.single : null;

  final partes = <String>[];

  // --- El precio de uno ---
  if (packs.any((p) => p.medida == null) && base != null) {
    partes.add('Uno cuesta ${base.hablado}.');
  } else if (normal != null && ofertas.length == 1) {
    partes.add('Precio oferta: ${ofertas.single.hablado}.');
  } else if (base != null) {
    final oferta = base.tipo == TipoPrecio.oferta ? ', en oferta' : '';
    partes.add('Cuesta ${base.hablado}$oferta.');
  } else if (ofertas.isEmpty && sueltos.length > 1) {
    partes.add('Veo varios precios: '
        '${_enumerar(sueltos.map((p) => p.hablado).toList())}.');
  } else {
    partes.addAll([
      for (final p in ofertas) 'Precio oferta: ${p.hablado}.',
      for (final p in sueltos) 'Otro precio: ${p.hablado}.',
    ]);
  }
  if (ofertas.length == 1) {
    partes.addAll([for (final p in sueltos) 'Otro precio: ${p.hablado}.']);
  }
  for (final p in normales) {
    if (identical(p, base)) continue;
    partes.add('Precio normal: ${p.hablado}.');
  }
  if (normal != null && actual != null && unidad != null) {
    final ahorro = normal.pesos - unidad;
    if (ahorro > 0) partes.add('Ahorras $ahorro pesos.');
  }

  // --- Llevando más, y con condiciones ---
  partes.addAll([for (final p in packs) _decirPack(p, _unidadPara(p, unidad, porMedida))]);
  for (final p in condicionados) {
    partes.add(partes.isEmpty
        ? 'Cuesta ${p.hablado}, ${p.condicion}.'
        : 'Cuesta ${p.hablado} si es ${p.condicion}.'
            .replaceFirst('si es con', 'pagando con')
            .replaceFirst('si es en', 'pagando en')
            .replaceFirst('si es por', 'comprando por')
            .replaceFirst('si es para', 'para'));
  }
  partes.addAll([
    for (final promo in lectura.promociones)
      _decirPromocion(promo, unidad, hayNormal: normal != null && actual != null),
  ]);

  // --- Datos para comparar ---
  for (final p in porMedida) {
    final cond = p.condicion == null ? '' : ', ${p.condicion}';
    final porCien = p.medida!.startsWith('100');
    if (partes.isEmpty) {
      partes.add(porCien
          ? 'Cuesta ${p.hablado} cada ${p.medida}$cond.'
          : 'Cuesta ${p.hablado} el ${p.medida}$cond.');
    } else {
      partes.add(porCien
          ? 'Precio cada ${p.medida}: ${p.hablado}$cond.'
          : 'Precio por ${p.medida}: ${p.hablado}$cond.');
    }
  }
  for (final p in precios) {
    if (p.tipo == TipoPrecio.cuota) {
      partes.add(p.cantidad > 1
          ? '${p.cantidad} cuotas de ${p.hablado}.'
          : 'Cuotas de ${p.hablado}.');
    } else if (p.tipo == TipoPrecio.ahorro && normal == null) {
      partes.add('Tiene ${p.hablado} de descuento.');
    }
  }
  return partes.isEmpty ? null : partes.join(' ');
}

/// Con qué comparar un pack: los kilos, con el precio de un kilo.
int? _unidadPara(PrecioEncontrado pack, int? unidad, List<PrecioEncontrado> porMedida) {
  if (pack.medida == null) return unidad;
  final iguales = porMedida.where((p) => p.medida == pack.medida).toList();
  return iguales.length == 1 ? iguales.single.pesos : null;
}
