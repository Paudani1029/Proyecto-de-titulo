/// Código de barras → producto: "Es Coca-Cola, 350 mililitros."
///
/// Todo lo de aquí es lógica pura (no toca la cámara, la red ni la voz), para
/// poder probarlo sin teléfono.
library;

// ---------------------------------------------------------------------------
// Validar el código
// ---------------------------------------------------------------------------

/// true si [codigo] es un EAN-8, UPC-A (12) o EAN-13 con su dígito verificador
/// correcto. Los productos de supermercado usan estos formatos.
bool codigoProductoValido(String codigo) {
  if (!RegExp(r'^\d+$').hasMatch(codigo)) return false;
  if (![8, 12, 13].contains(codigo.length)) return false;
  final digitos = codigo.split('').map(int.parse).toList();
  final verificador = digitos.removeLast();
  // Desde la derecha, los dígitos se multiplican por 3, 1, 3, 1...
  var suma = 0;
  for (var i = 0; i < digitos.length; i++) {
    final desdeLaDerecha = digitos.length - 1 - i;
    suma += digitos[i] * (desdeLaDerecha.isEven ? 3 : 1);
  }
  return (10 - suma % 10) % 10 == verificador;
}

/// Convierte un UPC-E (8 dígitos, el código "corto" de productos pequeños)
/// a UPC-A (12), que es como lo guardan las bases de datos. null si no es UPC-E.
String? upcEaUpcA(String upcE) {
  if (!RegExp(r'^[01]\d{7}$').hasMatch(upcE)) return null;
  final s = upcE.substring(0, 1);
  final d = upcE.substring(1, 7);
  final control = upcE.substring(7);
  final ultimo = d[5];
  final String cuerpo;
  switch (ultimo) {
    case '0':
    case '1':
    case '2':
      cuerpo = '${d.substring(0, 2)}${ultimo}0000${d.substring(2, 5)}';
    case '3':
      cuerpo = '${d.substring(0, 3)}00000${d.substring(3, 5)}';
    case '4':
      cuerpo = '${d.substring(0, 4)}00000${d[4]}';
    default:
      cuerpo = '${d.substring(0, 5)}0000$ultimo';
  }
  final upcA = '$s$cuerpo$control';
  return codigoProductoValido(upcA) ? upcA : null;
}

// ---------------------------------------------------------------------------
// El producto
// ---------------------------------------------------------------------------

class Producto {
  const Producto({
    required this.codigo,
    this.nombre = '',
    this.marca = '',
    this.cantidad = '',
    this.descripcion = '',
  });

  /// Lee la respuesta de Open Food Facts (y sus bases hermanas).
  /// Prefiere los textos en español.
  factory Producto.desdeOpenFoodFacts(String codigo, Map<String, dynamic> p) {
    String texto(List<String> claves) {
      for (final c in claves) {
        final v = p[c];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    return Producto(
      codigo: codigo,
      nombre: texto(['product_name_es', 'product_name']),
      marca: texto(['brands']),
      cantidad: texto(['quantity']),
      descripcion: texto(['generic_name_es', 'generic_name']),
    );
  }

  final String codigo;
  final String nombre;
  final String marca;
  final String cantidad;
  final String descripcion;

  /// true si hay algo que decir además del número.
  bool get tieneDatos => nombre.isNotEmpty || descripcion.isNotEmpty;

  Map<String, dynamic> aJson() => {
        'product_name': nombre,
        'brands': marca,
        'quantity': cantidad,
        'generic_name': descripcion,
      };
}

String _comparable(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9áéíóúñü ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// La primera marca, sin razones sociales ("COCA-COLA SERVICES SA/NV" → "Coca-Cola").
String _marcaPrincipal(String marcas) {
  var m = marcas.split(',').first.trim();
  m = m.replaceAll(
      RegExp(r'\b(services|s\.?a\.?|s\.?a\.?/n\.?v\.?|ltda\.?|spa|inc\.?|'
          r'chile|nv)\b', caseSensitive: false),
      '');
  m = m.replaceAll(RegExp(r'[\s/]+$'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  // Marcas en MAYÚSCULAS se leen mejor como nombre propio
  if (m.length > 3 && m == m.toUpperCase()) {
    m = m
        .toLowerCase()
        .split(RegExp(r'(?<=[\s-])'))
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
        .join();
  }
  return m;
}

const Map<String, (String, String)> _unidades = {
  // unidad: (singular, plural)
  'ml': ('mililitro', 'mililitros'),
  'cc': ('centímetro cúbico', 'centímetros cúbicos'),
  'cl': ('centilitro', 'centilitros'),
  'l': ('litro', 'litros'),
  'lt': ('litro', 'litros'),
  'lts': ('litro', 'litros'),
  'g': ('gramo', 'gramos'),
  'gr': ('gramo', 'gramos'),
  'grs': ('gramo', 'gramos'),
  'kg': ('kilo', 'kilos'),
  'mg': ('miligramo', 'miligramos'),
  'un': ('unidad', 'unidades'),
  'u': ('unidad', 'unidades'),
};

/// "330 ml" → "330 mililitros", "1,5 L" → "1,5 litros", "1 kg" → "1 kilo".
String cantidadHablada(String cantidad) {
  // En Europa se marca "400 g ℮" (cantidad estimada): el ℮ no se lee
  final limpia = cantidad.replaceAll(RegExp(r'\s*(℮|\be)\s*$'), '');
  final m = RegExp(r'^\s*(\d+(?:[.,]\d+)?)\s*([a-zA-Z]+)\.?\s*$')
      .firstMatch(limpia);
  if (m == null) return cantidad.trim();
  final numero = m.group(1)!.replaceAll('.', ',');
  final unidad = _unidades[m.group(2)!.toLowerCase()];
  if (unidad == null) return cantidad.trim();
  final esUno = numero == '1';
  return '$numero ${esUno ? unidad.$1 : unidad.$2}';
}

/// Lo que dice Lumina al reconocer el producto.
String describirProducto(Producto p) {
  final nombre = p.nombre.isNotEmpty ? p.nombre : p.descripcion;
  final partes = <String>['Es $nombre'];

  final marca = _marcaPrincipal(p.marca);
  // La marca sobra si ya va en el nombre ("Coca-Cola" de "Coca-Cola")
  final primeraPalabra = _comparable(marca).split(' ').first;
  if (marca.isNotEmpty &&
      primeraPalabra.isNotEmpty &&
      !_comparable(nombre).contains(primeraPalabra)) {
    partes.add('marca $marca');
  }

  if (p.cantidad.isNotEmpty) {
    // "Coca-Cola 350 ml": no repetir la cantidad si el nombre ya la trae
    final numero = RegExp(r'\d+(?:[.,]\d+)?').firstMatch(p.cantidad)?.group(0);
    if (numero == null || !nombre.contains(numero)) {
      partes.add(cantidadHablada(p.cantidad));
    }
  }
  return '${partes.join(', ')}.';
}

const String textoProductoNoEncontrado =
    'Leí el código de barras, pero ese producto no está en la base de datos. '
    'Si quieres, gira el producto hacia la parte de adelante y di: lee esto.';

const String textoProductoSinInternet =
    'Leí el código de barras, pero necesito internet para saber qué producto es. '
    'Si quieres, gira el producto hacia la parte de adelante y di: lee esto.';

// ---------------------------------------------------------------------------
// Guía mientras busca el código
// ---------------------------------------------------------------------------

/// Lo que la guía quiere hacer después de mirar una foto.
class PasoCodigo {
  const PasoCodigo({this.mensaje, this.codigo, this.rendirse = false});

  /// Texto a decir, o null para quedarse callada.
  final String? mensaje;

  /// El código leído (ya validado). Cuando llega, se busca el producto.
  final String? codigo;

  /// true si no encontró el código a tiempo.
  final bool rendirse;

  bool get terminada => codigo != null || rendirse;
}

/// Ayuda a encontrar el código de barras: suele estar atrás o abajo del
/// producto, y la persona no sabe dónde. Da pistas cada pocos segundos.
class GuiaCodigo {
  GuiaCodigo({required DateTime inicio})
      : _inicio = inicio,
        _ultimaPista = inicio;

  static const Duration cadaPista = Duration(seconds: 7);
  static const Duration tiempoMaximo = Duration(seconds: 40);

  static const String mensajeInicial =
      'Busquemos el código de barras. Sostén el producto frente a la cámara, '
      'a un palmo de distancia, y gíralo despacio. Suele estar atrás o abajo.';

  static const List<String> pistas = [
    'Sigue girando el producto despacio.',
    'Prueba con la base del producto, o con la tapa.',
    'Aleja un poco el producto, a un palmo de la cámara.',
    'Si es una bolsa, estírala para que el código quede liso.',
  ];

  static const String mensajeRendirse =
      'No encontré un código de barras. Si quieres, di: lee esto, '
      'y te leo lo que dice la etiqueta.';

  final DateTime _inicio;
  DateTime _ultimaPista;
  int _pista = 0;

  /// [codigos] son los números que leyó el lector en la foto.
  PasoCodigo procesar(List<String> codigos, DateTime ahora) {
    for (final c in codigos) {
      if (codigoProductoValido(c)) return PasoCodigo(codigo: c);
      final largo = upcEaUpcA(c);
      if (largo != null) return PasoCodigo(codigo: largo);
    }

    if (ahora.difference(_inicio) >= tiempoMaximo) {
      return const PasoCodigo(mensaje: mensajeRendirse, rendirse: true);
    }
    if (ahora.difference(_ultimaPista) >= cadaPista) {
      _ultimaPista = ahora;
      final pista = pistas[_pista % pistas.length];
      _pista++;
      return PasoCodigo(mensaje: pista);
    }
    return const PasoCodigo();
  }
}
