import '../models/catalogo_clases.dart';
import '../models/clases_coco.dart' show NombreClase;
import '../models/deteccion.dart';
import 'puertas_y_escaleras.dart';
import 'seguimiento_vehiculos.dart';

// ---------------------------------------------------------------------------
// Umbrales. Son una APROXIMACIÓN: sin sensor de distancia, "cerca" se estima
// por el tamaño del objeto en la foto. Hay que calibrarlos con pruebas reales.
// ---------------------------------------------------------------------------

/// Un objeto "muy cerca" ocupa al menos esta fracción de la altura de la foto.
const double umbralMuyCerca = 0.35;

/// Vehículos y animales: alerta si el alto del recuadro supera esto.
const double umbralVehiculoVigilancia = 0.20;
const double umbralVehiculoGuia = 0.20;

// PERSONAS 
/// Persona muy cerca (solo en modo guía).
const double umbralPersonaGuia = 0.40;

// Rel cerca = 0.25
const double umbralPersonaCerca = 0.25;

// Lejos = 0.2
const double umbralPersonaLejos = 0.20;

// Muy Lejos = 0.15
const double umbralPersonaMuyLejos = 0.15;


// OBJETOS
/// Obstáculo fijo (banca, silla...) adelante (solo en modo guía).
const double umbralObstaculoGuia = 0.40;

// 1.5 metros = 12%
// 2 metros = 10%
const double umbralCerca = 0.10;

// 4.5 metros = 6.75%
// unos 5 metros = 5% aprox
const double umbralLejos = 0.05; 


/// Lo que se mueve y puede atropellar o empujar: avisa aunque no esté en modo guía.
const Set<String> vehiculosYAnimales = {
  // COCO
  'car',
  'truck',
  'bus',
  'motorcycle',
  'bicycle',
  'train',
  'dog',
  'horse',
  // Objects365
  'suv',
  'van',
  'pickup truck',
  'sports car',
  'heavy truck',
  'fire truck',
  'ambulance',
  'machinery vehicle',
  'formula 1',
  'scooter',
  'hoverboard',
  'tricycle',
  'rickshaw',
  'carriage',
  'crane',
};

/// Obstáculos para el modo guía. Solo sirven nombres que el modelo activo de
/// verdad entrega (ver clases_coco.dart y clases_obj365.dart).
///
/// Las puertas y escaleras van aparte (ver puertas_y_escaleras.dart).
///
/// Las demás clases propias de Lumina (soleras, postes, hoyos...) solo aparecen con
/// el modelo entrenado en herramientas/entrenamiento/. Hasta entonces nunca llegan.
const Set<String> _obstaculosFijos = {
  // Propias de Lumina (modelo entrenado)
  'escalator',
  'curb',
  'pole',
  'bollard',
  'pothole',
  'manhole',
  'barrier',
  'ramp',
  'scaffolding',
  'wet floor sign',
  // Muebles
  'bench',
  'chair',
  'stool',
  'couch',
  'dining table',
  'desk',
  'coffee table',
  'side table',
  'nightstand',
  'cabinet/shelf',
  'bed',
  'piano',
  // Calle
  'fire hydrant',
  'parking meter',
  'trash bin can',
  'traffic cone',
  'street lights',
  'traffic sign',
  'stop sign',
  'speed limit sign',
  'crosswalk sign',
  'hurdle',
  'barrel/bucket',
  'potted plant',
  'awning',
  'tent',
  // Cosas en el camino
  'ladder',
  'wheelchair',
  'stroller',
  'trolley',
  'suitcase',
  'storage box',
  'tripod',
  'swing',
  'slide',
  'fan',
  'radiator',
  // Cocina y baño
  'refrigerator',
  'oven',
  'gas stove',
  'washing machine/drying machine',
  'toilet',
  'sink',
  'bathtub',
  // Objetos chicos (solo avisan cuando están muy cerca)
  'sports ball',
  'pen/pencil',
  'bottle',
  'cup',
  'wine glass',
  'plate',
  'bowl',
  'fork',
  'knife',
  'spoon',
  'glasses',
  'teddy bear',
};

/// Tamaño desde el que algo está muy cerca, cerca o lejos. Las puertas y escaleras
/// tienen los suyos porque son mucho más grandes que el resto.
double muyCercaDe(String clase) =>
    cercaniaGrandes[clase]?.muyCerca ?? umbralMuyCerca;
double cercaDe(String clase) => cercaniaGrandes[clase]?.cerca ?? umbralCerca;
double lejosDe(String clase) => cercaniaGrandes[clase]?.lejos ?? umbralLejos;

/// Dónde está algo respecto al usuario.
String posicionTexto(double? centroX) {
  if (centroX == null) return '';
  if (centroX < 0.33) return 'a tu izquierda';
  if (centroX > 0.66) return 'a tu derecha';
  return 'frente a ti';
}

String _unir(List<String> partes) {
  if (partes.length == 1) return partes.first;
  if (partes.length == 2) return '${partes[0]} y ${partes[1]}';
  final inicio = partes.sublist(0, partes.length - 1).join(', ');
  return '$inicio y ${partes.last}';
}

/// Plural de un nombre en español: "silla" → "sillas", "avión" → "aviones",
/// "control remoto" → "controles remotos", "silla de ruedas" → "sillas de ruedas".
String pluralDe(String nombre) {
  final palabras = nombre.split(' ');
  for (var i = 0; i < palabras.length; i++) {
    // Lo que va después de "de", "para"... no cambia ("cepillos de dientes")
    if (const {'de', 'del', 'para', 'con', 'a', 'al'}.contains(palabras[i])) break;
    palabras[i] = _pluralPalabra(palabras[i]);
  }
  return palabras.join(' ');
}

String _pluralPalabra(String p) {
  if (p.isEmpty) return p;
  const sinTilde = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u'};
  final ultima = p[p.length - 1];
  if ('aeiouáéó'.contains(ultima)) return '${p}s';
  if (ultima == 'z') return '${p.substring(0, p.length - 1)}ces';
  // "avión" → "aviones", "francés" → "franceses": la tilde se va
  if (p.length >= 2 && 'ns'.contains(ultima) && sinTilde.containsKey(p[p.length - 2])) {
    return '${p.substring(0, p.length - 2)}${sinTilde[p[p.length - 2]]}${ultima}es';
  }
  if (ultima == 's' || ultima == 'x') {
    // "bus" → "buses", pero "lavamanos" y "paraguas" no cambian
    final silabas = RegExp(r'[aeiouáéíóú]+').allMatches(p).length;
    return silabas <= 1 ? '${p}es' : p;
  }
  return '${p}es';
}

const List<String> _numeros = [
  '', 'un', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez',
];

/// "una silla", "dos sillas", "varios autos".
String _cuantos(NombreClase? nombre, String clase, int cantidad) {
  if (nombre == null) return cantidad == 1 ? clase : '$cantidad $clase';
  // "unos lentes", "unas llaves": ya es plural, contar suena raro
  if (cantidad == 1 || nombre.esPlural) return nombre.conIndefinido;
  final femenino = nombre.articulo == 'la';
  final numero = cantidad < _numeros.length
      ? _numeros[cantidad]
      : (femenino ? 'varias' : 'varios');
  return '$numero ${pluralDe(nombre.nombre)}';
}

/// Al describir, desde qué tamaño se dice "muy cerca". Es más exigente que
/// [umbralMuyCerca] (que usa la búsqueda): una persona de pie que ocupa el 35 %
/// de la foto está a unos 3 o 4 metros, y decir "muy cerca" de todo cansa.
/// Al 70 % está a unos 2 metros. Puertas y escaleras usan sus propios umbrales.
const double umbralMuyCercaEscena = 0.70;

/// Cuántos grupos de objetos se nombran como máximo. El resto se resume.
const int maximoEnDescripcion = 5;

class _Grupo {
  _Grupo(this.clase, this.zona);
  final String clase;
  final String zona;
  int cantidad = 0;
  double mayorArea = 0;
  bool muyCerca = false;
}

/// "¿Qué tengo enfrente?"
///
/// Agrupa por zona (frente, izquierda, derecha) y cuenta los repetidos:
/// "Frente a ti hay una silla muy cerca y dos mesas. A tu izquierda, una persona."
/// Solo dice "muy cerca" de lo que está muy cerca, y como mucho nombra
/// [maximoEnDescripcion] cosas, las más grandes (las más cercanas).
String describirEscena(List<Deteccion> detecciones) {
  const nada = 'No detecto objetos conocidos frente a ti.';

  // Agrupar por clase y zona
  final grupos = <String, _Grupo>{};
  for (final d in detecciones) {
    // Zapatillas, cinturones... que lleva puestos alguien: solo meten ruido
    if (prendasYAccesorios.contains(d.clase)) continue;
    final zona = posicionTexto(d.centroX);
    final g = grupos.putIfAbsent('${d.clase}|$zona', () => _Grupo(d.clase, zona));
    g.cantidad++;
    if (d.area > g.mayorArea) g.mayorArea = d.area;
    final umbral = muyCercaDe(d.clase) > umbralMuyCercaEscena
        ? muyCercaDe(d.clase)
        : umbralMuyCercaEscena;
    if (d.alto >= umbral) g.muyCerca = true;
  }
  if (grupos.isEmpty) return nada;

  // Lo más grande primero (lo más cercano o importante)
  final ordenados = grupos.values.toList()
    ..sort((a, b) => b.mayorArea.compareTo(a.mayorArea));
  final nombrados = ordenados.take(maximoEnDescripcion).toList();
  final restantes = ordenados
      .skip(maximoEnDescripcion)
      .fold<int>(0, (suma, g) => suma + g.cantidad);

  // Frente primero, después izquierda y derecha
  const ordenZonas = ['frente a ti', '', 'a tu izquierda', 'a tu derecha'];
  final frases = <String>[];
  for (final zona in ordenZonas) {
    final aqui = nombrados.where((g) => g.zona == zona).toList();
    if (aqui.isEmpty) continue;
    final cosas = [
      for (final g in aqui)
        '${_cuantos(nombreDeClase(g.clase), g.clase, g.cantidad)}'
            '${g.muyCerca ? ' muy cerca' : ''}',
    ];
    final lugar = zona.isEmpty ? 'frente a ti' : zona;
    final mayuscula = lugar[0].toUpperCase() + lugar.substring(1);
    // La primera frase lleva "hay"; las siguientes, solo una coma
    frases.add(frases.isEmpty
        ? '$mayuscula hay ${_unir(cosas)}.'
        : '$mayuscula, ${_unir(cosas)}.');
  }
  if (restantes > 0) {
    frases.add(restantes == 1 ? 'Y una cosa más.' : 'Y otras $restantes cosas más.');
  }
  return frases.join(' ');
}

/// "¿Dónde está la botella?"
String responderBusqueda({
  required String? clase,
  required String? objetoPedido,
  required List<Deteccion> detecciones,
}) {
  if (objetoPedido == null) {
    return '¿Qué objeto quieres que busque? Por ejemplo: dónde está la botella.';
  }

  final nombre = clase == null ? null : nombreDeClase(clase);
  if (clase == null || nombre == null) {
    return 'Todavía no sé buscar $objetoPedido. '
        'Puedo buscar objetos comunes, como botella, silla, celular o taza.';
  }

  final encontradas = detecciones.where((d) => d.clase == clase).toList()
    ..sort((a, b) => b.area.compareTo(a.area));

  if (encontradas.isEmpty) {
    return 'No veo ${nombre.conArticulo} en este momento. '
        'Mueve la cámara despacio y vuelve a preguntarme.';
  }

  final mejor = encontradas.first;
  final pos = posicionTexto(mejor.centroX);
  final lugar = pos.isEmpty ? 'delante de ti' : pos;
  final cerca = mejor.alto >= muyCercaDe(clase) ? ' Está muy cerca.' : '';
  final verbo = nombre.esPlural ? 'están' : 'está';

  if (encontradas.length > 1) {
    final grande = nombre.articulo[0].toUpperCase() + nombre.articulo.substring(1);
    return 'Veo más de uno. $grande de mayor tamaño $verbo $lugar.$cerca';
  }

  final articulo = nombre.articulo[0].toUpperCase() + nombre.articulo.substring(1);
  return '$articulo ${nombre.nombre} $verbo $lugar.$cerca';
}

/// Un aviso de peligro.
class Alerta {
  const Alerta(
    this.clave,
    this.mensaje, {
    this.urgente = false,
    this.repetirCada = repetirAvisoNormal,
    this.deteccion,
  });

  /// Identifica el aviso para no repetirlo seguido (ej. 'car:a tu derecha').
  final String clave;
  final String mensaje;
  final bool urgente;

  /// Tiempo mínimo antes de repetir el mismo aviso.
  final Duration repetirCada;

  /// Lo que lo provocó (para el registro de avisos de prueba).
  final Deteccion? deteccion;
}

/// Un mismo aviso no se repite antes de esto.
const Duration repetirAvisoNormal = Duration(seconds: 8);

/// Algo que se acerca se vuelve a avisar antes: la situación cambia rápido.
const Duration repetirAvisoAcercandose = Duration(seconds: 4);

/// Un vehículo detenido (estacionado) se avisa una vez y no se repite seguido.
const Duration repetirAvisoDetenido = Duration(seconds: 45);

/// Si algo viene hacia la persona, se avisa aunque todavía se vea más chico.
const double umbralVehiculoAcercandose = 0.12;

/// "detenido", "detenida" o "quieto" (los animales no están detenidos).
String _quieto(String clase, String? articulo) {
  final femenino = articulo == 'la';
  if (const {'dog', 'horse'}.contains(clase)) return femenino ? 'quieta' : 'quieto';
  return femenino ? 'detenida' : 'detenido';
}

/// Revisa las detecciones y devuelve los avisos de peligro.
///
/// - Modo vigilancia (por defecto): solo vehículos, bicicletas y perros cerca.
/// - Modo guía: además escaleras, puertas, personas muy cerca y obstáculos fijos.
///
/// Con [movimiento] (de SeguidorVehiculos), los vehículos que se acercan se
/// avisan antes y con urgencia, y los detenidos no se repiten seguido.
List<Alerta> evaluarRiesgos(
  List<Deteccion> detecciones, {
  required bool modoGuia,
  Movimiento Function(Deteccion)? movimiento,
}) {
  final alertas = <Alerta>[];

  for (final d in detecciones) {
    final x = d.centroX;
    if (x == null) continue;

    final nombre = nombreDeClase(d.clase);
    final sujeto = nombre?.conIndefinido ?? d.clase;
    final pos = posicionTexto(x);
    final enCentro = x > 0.25 && x < 0.75;

    if (vehiculosYAnimales.contains(d.clase)) {
      final amplio = x > 0.15 && x < 0.85;
      final umbral = modoGuia ? umbralVehiculoGuia : umbralVehiculoVigilancia;
      final mov = movimiento?.call(d) ?? Movimiento.desconocido;
      if (!amplio || mov == Movimiento.alejandose) {
        // Lejos del camino, o se está yendo: no hace falta avisar
      } else if (mov == Movimiento.acercandose &&
          d.alto >= umbralVehiculoAcercandose) {
        alertas.add(Alerta(
          '${d.clase}:acerca:$pos',
          'Cuidado, $sujeto cada vez más cerca, $pos.',
          urgente: true,
          repetirCada: repetirAvisoAcercandose,
          deteccion: d,
        ));
      } else if (d.alto >= umbral && mov == Movimiento.detenido) {
        // Misma clave que el aviso normal: si ya se dijo, espera más para repetir
        alertas.add(Alerta(
          '${d.clase}:$pos',
          'Hay $sujeto ${_quieto(d.clase, nombre?.articulo)}, $pos.',
          repetirCada: repetirAvisoDetenido,
          deteccion: d,
        ));
      } else if (d.alto >= umbral) {
        alertas.add(Alerta(
          '${d.clase}:$pos',
          'Cuidado, $sujeto muy cerca, $pos.',
          urgente: true,
          deteccion: d,
        ));
      }
    } else if (modoGuia && d.clase == 'person') {
      if (enCentro && d.alto >= umbralPersonaGuia) {
        alertas.add(Alerta('person:$pos', 'Persona muy cerca, $pos.', deteccion: d));
      }
      // AGREGAR MÁS CICLOS IF PARA UMBRALES CERCA, LEJOS Y MUY LEJOS
    } else if (modoGuia && d.clase == 'stairs') {
      // No se sabe si sube o baja: por eso pide detenerse y comprobar
      if (avisaEscalera(d)) {
        alertas.add(Alerta(
          'stairs',
          'Cuidado, hay una escalera $pos. Puede subir o bajar: '
              'detente y busca el primer peldaño con el bastón.',
          urgente: true,
          deteccion: d,
        ));
      }
    } else if (modoGuia && d.clase == 'door') {
      if (avisaPuerta(d)) {
        alertas.add(Alerta('door:$pos', 'Hay una puerta $pos.', deteccion: d));
      }
    } else if (modoGuia && _obstaculosFijos.contains(d.clase)) {
      if (enCentro && d.alto >= umbralObstaculoGuia) {
        alertas.add(Alerta('${d.clase}:$pos', 'Hay $sujeto $pos.', deteccion: d));
      }
    }
  }

  // Lo urgente primero
  alertas.sort((a, b) => (b.urgente ? 1 : 0).compareTo(a.urgente ? 1 : 0));
  return alertas;
}

const String textoAyudaVoz =
    'Di Lumina, o toca el círculo, y dime: qué tengo enfrente. O: dónde está la botella. '
    'O: lee esto, para leer un texto. O: cuándo vence, o cuánto cuesta. '
    'O: qué billete es. O: qué producto es, y busco su código de barras. '
    'O: de qué color es. O: está prendida la luz. '
    'O: prende la linterna, o abre la lupa. '
    'O: qué hora es, qué día es hoy, o cuánta batería queda. '
    'Para tus remedios: recuérdame tomar esto a las 8, qué remedio es este, '
    'o qué remedios tengo. '
    'Para una descripción más completa, di: descríbeme con detalle. '
    'O: guía mi camino. '
    'Si necesitas ayuda urgente, di: auxilio. '
    'Para cambiar mi velocidad, di: habla más rápido, o más lento. '
    'Para terminar, di: para.';

const String textoActivarGuia =
    'Modo guía activado. Te avisaré si detecto obstáculos, puertas, escaleras '
    'o semáforos en rojo o verde. '
    'Sostén el teléfono a la altura del pecho, con la cámara hacia adelante. '
    'Puedo no ver algunas, sobre todo las escaleras que bajan. '
    'Soy un apoyo, no reemplazo tu bastón. Di: para, cuando quieras terminar.';
