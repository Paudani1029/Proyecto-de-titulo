import '../models/catalogo_clases.dart';
import 'datos_en_texto.dart';

/// Qué quiso decir el usuario.
enum TipoComando {
  queHayEnfrente,
  dondeEsta,
  leerTexto,
  guiarCamino,
  detenerGuia,
  repetir,
  ayuda,
  irADestino,
  color,
  luz,
  linterna,
  lupa,
  hora,
  fecha,
  bateria,
  emergencia,
  cancelar,
  recordarMedicamento,
  cualMedicamento,
  listarMedicamentos,
  borrarMedicamento,
  describirIa,
  vozMasRapida,
  vozMasLenta,
  vozNormal,
  producto,
  falsoAviso,
  desconocido,
}

class Comando {
  const Comando(
    this.tipo, {
    this.clase,
    this.objetoPedido,
    this.queLeer = QueLeer.todo,
    this.encender = true,
    this.texto = '',
  });

  final TipoComando tipo;

  /// Clase de YOLO que se pidió buscar (ej. 'bottle'), si se pudo identificar.
  final String? clase;

  /// Lo que dijo el usuario ("botella"), para poder responder si no lo conocemos.
  final String? objetoPedido;

  /// Para leerTexto: todo el texto, o solo el vencimiento o el precio.
  final QueLeer queLeer;

  /// Para linterna: true = prender, false = apagar.
  final bool encender;

  /// La frase normalizada, para los comandos que necesitan más detalle
  /// (las horas de un recordatorio, qué remedio borrar).
  final String texto;
}

const List<String> _palabrasRemedio = [
  'remedio', 'remedios', 'medicamento', 'medicamentos', 'pastilla',
  'pastillas', 'medicina', 'medicinas', 'capsula', 'capsulas',
];

/// Pasa a minúsculas, quita tildes y signos: "¿Dónde está?" -> "donde esta".
String normalizar(String texto) {
  var t = texto.toLowerCase();
  const conTilde = 'áàäâéèëêíìïîóòöôúùüûñ';
  const sinTilde = 'aaaaeeeeiiiioooouuuun';
  for (var i = 0; i < conTilde.length; i++) {
    t = t.replaceAll(conTilde[i], sinTilde[i]);
  }
  t = t.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  return t.replaceAll(RegExp(r'\s+'), ' ').trim();
}

// El reconocedor puede escribir "Lumina" de formas raras, así que se aceptan variantes.
const Set<String> _activacion = {
  'lumina',
  'lumi',
  'lumia',
  'numina',
  'lumin',
  'oye',
  'hola',
  'hey',
  'ey',
};

const Set<String> _relleno = {
  'el', 'la', 'los', 'las', 'un', 'una', 'unos', 'unas',
  'mi', 'mis', 'tu', 'su', 'ese', 'esa', 'esos', 'esas',
  'este', 'esta', 'estos', 'estas', 'algun', 'alguna',
  'de', 'por', 'favor', 'que', 'en', 'aqui', 'ahi', 'donde', 'estan',
};

String _quitarActivacion(String t) {
  final palabras = t.split(' ');
  while (palabras.isNotEmpty && _activacion.contains(palabras.first)) {
    palabras.removeAt(0);
  }
  return palabras.join(' ');
}

String? _buscarClase(List<String> palabras) {
  // Primero lo más largo: tríos ("silla de ruedas"), luego pares ("control
  // remoto") y al final palabras sueltas.
  for (var largo = 3; largo >= 1; largo--) {
    for (var i = 0; i + largo <= palabras.length; i++) {
      final clase = claseDeSinonimo(palabras.sublist(i, i + largo).join(' '));
      if (clase != null) return clase;
    }
  }
  return null;
}

/// true si el texto trae el nombre de la app. Sirve para no reaccionar cuando la
/// que dice "Lumina" es la propia voz de la aplicación.
bool nombraALumina(String texto) =>
    RegExp(r'\bi?lumi(na)?\b').hasMatch(normalizar(texto));

/// La orden dicha en la misma frase que el nombre ("Lumina, ¿qué hora es?"), o
/// null si conviene abrir el micrófono y preguntar.
///
/// [oido] viene del reconocedor sin internet, que se equivoca más que el de
/// Google: por eso no se aceptan órdenes a medias ni las que guardan o borran
/// recordatorios de remedios.
Comando? ordenDeCorrido(String oido) {
  if (oido.trim().isEmpty) return null;
  final c = interpretarComando(oido);
  return switch (c.tipo) {
    TipoComando.desconocido ||
    TipoComando.recordarMedicamento ||
    TipoComando.borrarMedicamento =>
      null,
    TipoComando.dondeEsta when c.clase == null => null,
    _ => c,
  };
}

final RegExp _patronDonde = RegExp(
  r'(?:^| )(?:donde (?:esta|estan|queda|quedan|hay)|buscame|busca|buscar|encuentrame|encuentra|encontrar|ubicame|ubica|ubicar|localiza|localizar)(?:\s+(.+))?$',
);

final RegExp _patronDestino = RegExp(r'\bguia(?:me)? (?:a|hasta|hacia) ');

/// Convierte lo que dijo el usuario en un comando.
Comando interpretarComando(String frase) {
  final t = _quitarActivacion(normalizar(frase));
  if (t.isEmpty) return const Comando(TipoComando.desconocido);

  final palabras = t.split(' ');
  bool contiene(String trozo) => t.contains(trozo);
  bool tiene(List<String> claves) => palabras.any((p) => claves.contains(p));

  // 0) Emergencias, antes que todo. Primero "cancelar" / "estoy bien",
  // porque "cancela la emergencia" también dice "emergencia".
  // ¡Ojo! "No estoy bien" es lo contrario de "estoy bien".
  if (contiene('no estoy bien') || contiene('no me siento bien')) {
    return const Comando(TipoComando.emergencia);
  }
  final hablaDeRemedio = tiene(_palabrasRemedio) ||
      tiene(['recordatorio', 'recordatorios']);
  // "Cancela el recordatorio del paracetamol" no es cancelar una emergencia
  if (hablaDeRemedio &&
      tiene(['borra', 'borrar', 'borres', 'elimina', 'eliminar', 'quita',
          'quitar', 'cancela', 'cancelar', 'saca'])) {
    return Comando(TipoComando.borrarMedicamento, texto: t);
  }
  if (tiene(['cancela', 'cancelar', 'cancelalo', 'cancelala']) ||
      contiene('estoy bien') ||
      contiene('falsa alarma')) {
    return const Comando(TipoComando.cancelar);
  }
  if (tiene(['auxilio', 'socorro', 'emergencia']) ||
      contiene('me cai') ||
      contiene('me caigo') ||
      contiene('pide ayuda') ||
      contiene('pedir ayuda') ||
      contiene('necesito ayuda urgente') ||
      contiene('llama a mi contacto')) {
    return const Comando(TipoComando.emergencia);
  }

  // 0.5) Remedios ("¿dónde están mis pastillas?" es buscar, no listar)
  if (!_patronDonde.hasMatch(t) && (contiene('mis remedios') ||
      contiene('mis medicamentos') ||
      contiene('mis pastillas') ||
      contiene('mis recordatorios') ||
      contiene('cuando tomo') ||
      contiene('a que hora tomo') ||
      (hablaDeRemedio && tiene(['tengo', 'tomo']) && tiene(['que', 'cuales'])))) {
    return const Comando(TipoComando.listarMedicamentos);
  }
  if (tiene(['recuerdame', 'recordar', 'recordarme', 'avisame', 'anota',
          'agrega', 'agregar', 'programa']) &&
      (hablaDeRemedio || tiene(['tomar', 'tome', 'tomarme', 'esto', 'este']))) {
    return Comando(TipoComando.recordarMedicamento, texto: t);
  }
  if (tiene(_palabrasRemedio) &&
      tiene(['que', 'cual', 'reconoce', 'identifica']) &&
      !_patronDonde.hasMatch(t)) {
    return const Comando(TipoComando.cualMedicamento);
  }

  // 0.8) Registro de pruebas: "falso aviso" (no confundir con "falsa alarma",
  // que cancela una emergencia)
  if (contiene('falso aviso') ||
      contiene('aviso falso') ||
      contiene('aviso equivocado') ||
      contiene('aviso incorrecto') ||
      contiene('te equivocaste')) {
    return const Comando(TipoComando.falsoAviso);
  }

  // 1) Detener la guía ("para", "silencio", "detente")
  if (tiene(['detente', 'detener', 'silencio', 'basta', 'callate', 'parar', 'termina']) ||
      t == 'para' ||
      t.startsWith('para de ') ||
      contiene('deja de')) {
    return const Comando(TipoComando.detenerGuia);
  }

  // 1.1) Velocidad de la voz ("habla más rápido", "más despacio")
  if (contiene('mas rapido') ||
      contiene('mas rapida') ||
      contiene('mas ligero') ||
      contiene('mas ligera')) {
    return const Comando(TipoComando.vozMasRapida);
  }
  if (contiene('mas lento') ||
      contiene('mas lenta') ||
      contiene('mas despacio') ||
      contiene('mas pausado')) {
    return const Comando(TipoComando.vozMasLenta);
  }
  if (contiene('velocidad normal') ||
      contiene('voz normal') ||
      contiene('habla normal')) {
    return const Comando(TipoComando.vozNormal);
  }

  // 1.2) Linterna (antes de "luz": "prende la linterna" no pregunta por la luz)
  final pideBuscar = _patronDonde.hasMatch(t); // "¿dónde está la linterna?"
  if (!pideBuscar && tiene(['linterna', 'flash'])) {
    final apagar = tiene(['apaga', 'apagar', 'apagala', 'apagalo', 'quita', 'saca']);
    return Comando(TipoComando.linterna, encender: !apagar);
  }

  // 1.4) Billetes (antes del precio: "cuánta plata es")
  if (!pideBuscar && tiene(['billete', 'billetes', 'plata', 'dinero'])) {
    return const Comando(TipoComando.leerTexto, queLeer: QueLeer.billete);
  }

  // 1.5) Un dato puntual de un texto (antes de "dónde": "dónde está el precio")
  if (tiene(['vence', 'vencimiento', 'caduca', 'caducidad', 'expira',
      'vencio', 'vencido', 'vencida', 'caducado', 'caducada'])) {
    return const Comando(TipoComando.leerTexto, queLeer: QueLeer.vencimiento);
  }
  if (tiene(['precio', 'precios', 'cuesta', 'cuestan', 'valor', 'oferta',
          'ofertas', 'promocion', 'promociones', 'descuento']) ||
      contiene('cuanto vale') ||
      contiene('cuanto valen') ||
      contiene('cuanto sale')) {
    return const Comando(TipoComando.leerTexto, queLeer: QueLeer.precio);
  }

  // 1.6) Código de barras ("¿qué producto es?", "escanea esto")
  if (contiene('codigo de barra') ||
      contiene('que producto') ||
      contiene('cual producto') ||
      contiene('que marca') ||
      tiene(['escanea', 'escanear', 'escaneame', 'escanealo', 'escaneo'])) {
    return const Comando(TipoComando.producto);
  }

  // 2) "¿Dónde está la botella?"
  final m = _patronDonde.firstMatch(t);
  if (m != null) {
    final resto = m.group(1) ?? '';
    final tokens = resto
        .split(' ')
        .where((w) => w.isNotEmpty && !_relleno.contains(w))
        .toList();
    if (tokens.isEmpty) return const Comando(TipoComando.dondeEsta);
    // La clase se busca en la frase COMPLETA (con "de", "la"...), porque hay
    // nombres que las llevan: "silla de ruedas", "llave de agua".
    final todas = resto.split(' ').where((w) => w.isNotEmpty).toList();
    return Comando(
      TipoComando.dondeEsta,
      clase: _buscarClase(todas),
      objetoPedido: tokens.join(' '),
    );
  }

  // 2.2) Hora, fecha y batería (antes de "qué hay")
  if (contiene('que hora') || contiene('hora es') || contiene('dime la hora')) {
    return const Comando(TipoComando.hora);
  }
  if (contiene('que dia') ||
      contiene('que fecha') ||
      contiene('fecha de hoy') ||
      contiene('dia es hoy') ||
      contiene('dime la fecha')) {
    return const Comando(TipoComando.fecha);
  }
  if (tiene(['bateria', 'pila'])) return const Comando(TipoComando.bateria);

  // 2.3) Color y luz (antes de "qué hay": "qué color hay", "hay luz")
  if (tiene(['color', 'colores'])) return const Comando(TipoComando.color);
  if (tiene(['luz', 'luces', 'oscuro', 'oscura', 'iluminado', 'iluminada'])) {
    return const Comando(TipoComando.luz);
  }

  // 2.4) Lupa
  if (tiene(['lupa', 'agranda', 'agrandar', 'amplia', 'ampliar', 'zoom'])) {
    return const Comando(TipoComando.lupa);
  }

  // 2.45) Descripción detallada con IA (antes de "qué hay": "qué hay, con detalle")
  if (tiene(['detalle', 'detalles', 'detallado', 'detallada',
          'detalladamente']) ||
      contiene('describe todo') ||
      contiene('describeme todo') ||
      contiene('inteligencia artificial') ||
      contiene('con ia')) {
    return const Comando(TipoComando.describirIa);
  }

  // 2.5) "Lee esto", "¿qué dice aquí?" (antes de "qué hay": "qué hay escrito")
  // "le esto": así oye "lee esto" el reconocedor sin internet
  if (contiene('le esto') || tiene(['lee', 'leeme', 'leer', 'leelo', 'leemelo', 'leela', 'leemela',
          'lectura', 'escrito', 'escrita']) ||
      contiene('que dice') ||
      contiene('que pone') ||
      contiene('que texto')) {
    return const Comando(TipoComando.leerTexto);
  }

  // 3) Ir a un lugar (todavía no soportado) y guiar el camino
  if (tiene(['llevame']) || contiene('como llego') || _patronDestino.hasMatch(t)) {
    return const Comando(TipoComando.irADestino);
  }
  if (tiene(['guia', 'guiame', 'guiar', 'acompaname']) ||
      contiene('ayudame a caminar') ||
      contiene('ayudame a avanzar')) {
    return const Comando(TipoComando.guiarCamino);
  }

  // 4) "¿Qué tengo enfrente?"
  if ((tiene(['que']) && tiene(['tengo', 'hay', 'ves', 'veo', 'tienes'])) ||
      tiene(['describe', 'describeme', 'describir', 'descripcion']) ||
      contiene('enfrente') ||
      contiene('al frente')) {
    return const Comando(TipoComando.queHayEnfrente);
  }

  // 5) Repetir
  if (tiene(['repite', 'repetir', 'repitelo', 'repitemelo']) ||
      contiene('otra vez') ||
      contiene('de nuevo') ||
      contiene('no entendi')) {
    return const Comando(TipoComando.repetir);
  }

  // 6) Ayuda
  if (tiene(['ayuda', 'comandos']) ||
      contiene('que puedes hacer') ||
      contiene('que sabes hacer') ||
      contiene('como funcionas')) {
    return const Comando(TipoComando.ayuda);
  }

  return const Comando(TipoComando.desconocido);
}
