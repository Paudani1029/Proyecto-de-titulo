import 'billetes.dart';
import 'datos_en_texto.dart';
import 'lector_textos.dart';

/// Lo que la guía de lectura quiere hacer después de mirar una foto.
class PasoLectura {
  const PasoLectura({this.mensaje, this.terminada = false, this.exito = false});

  /// Texto a decir, o null para quedarse callada.
  final String? mensaje;

  /// true cuando ya leyó (o se rindió).
  final bool terminada;

  /// true si leyó el texto o encontró el dato pedido.
  final bool exito;
}

/// Guía para encuadrar un texto antes de leerlo: "mueve el teléfono a la
/// derecha", "aleja un poco"... y lo lee cuando cabe entero en la foto.
///
/// Con [que] = vencimiento o precio no espera a encuadrar todo: apenas ve
/// el dato pedido, responde.
///
/// No toca la cámara ni la voz (igual que GuiaBusqueda): se puede probar sin teléfono.
class GuiaLectura {
  GuiaLectura({
    this.que = QueLeer.todo,
    required DateTime inicio,
    this.buscarDato,
  })  : _inicio = inicio,
        _ultimoHablado = inicio;

  final QueLeer que;

  /// Para [QueLeer.medicamento]: quién decide qué responder al ver la caja
  /// (identificar el remedio o guardar un recordatorio). Devuelve el mensaje
  /// a decir, o null para seguir mirando.
  final String? Function(List<BloqueTexto>)? buscarDato;

  // --- Ajustes (calibrar con pruebas reales) ---

  /// Fotos seguidas bien encuadradas antes de leer (evita leer a medio mover).
  static const int fotosBienParaLeer = 2;

  /// Fotos en que una fecha dudosa debe verse igual antes de decirla.
  static const int fotosIgualesFecha = 2;

  /// Fotos en que un precio debe verse igual antes de decirlo: en la primera
  /// puede faltar la mitad de la promoción.
  static const int fotosIgualesPrecio = 2;

  /// Si ninguna lectura se repite, se dice la mejor pasado este tiempo.
  static const Duration esperaPrecio = Duration(seconds: 5);
  static const Duration pausaEntreMensajes = Duration(milliseconds: 2500);
  static const Duration repetirInstruccion = Duration(seconds: 5);
  static const Duration repetirPista = Duration(seconds: 7);

  /// Sin ver texto durante este tiempo, se rinde.
  static const Duration tiempoSinTexto = Duration(seconds: 30);

  /// Si ve texto pero no logra encuadrarlo, lo lee igual pasado este tiempo.
  static const Duration tiempoParaEncuadrar = Duration(seconds: 15);

  /// Buscando una fecha o un precio, se rinde pasado este tiempo.
  static const Duration tiempoBuscandoDato = Duration(seconds: 30);

  // --- Estado ---
  final DateTime _inicio;
  DateTime _ultimoHablado;
  DateTime? _primeraVezConTexto;
  String? _ultimaInstruccion;
  int _bienSeguidas = 0;
  int _pista = 0;
  final ReconocedorBillete _billete = ReconocedorBillete();

  /// En cuántas fotos se vio cada fecha que no era segura.
  final Map<String, int> _vencimientosVistos = {};

  /// En cuántas fotos se vio cada lectura de precios.
  final Map<String, int> _preciosVistos = {};
  DateTime? _primerPrecio;

  String get mensajeInicial => switch (que) {
        QueLeer.todo =>
          'Busco el texto. Apunta el teléfono hacia él, a unos 20 centímetros.',
        QueLeer.vencimiento => 'Busco la fecha de vencimiento. Apunta el '
            'teléfono al envase y gíralo despacio.',
        QueLeer.precio => 'Busco el precio. Apunta el teléfono a la etiqueta.',
        QueLeer.billete => 'Pon el billete frente a la cámara, a unos 20 '
            'centímetros, con buena luz.',
        QueLeer.medicamento => 'Muestra la caja del remedio a la cámara, con '
            'el nombre hacia el teléfono, a unos 20 centímetros.',
      };

  /// Cómo se nombra lo que se busca ("el precio"), para los mensajes.
  String get _dato => switch (que) {
        QueLeer.vencimiento => 'la fecha de vencimiento',
        QueLeer.precio => 'el precio',
        QueLeer.billete => 'el billete',
        QueLeer.medicamento => 'el nombre del remedio',
        QueLeer.todo => 'el texto',
      };

  PasoLectura procesar(List<BloqueTexto> bloques, DateTime ahora) {
    final utiles = bloquesConTexto(bloques);
    if (utiles.isEmpty) {
      _bienSeguidas = 0;
      return _sinTexto(ahora);
    }
    _primeraVezConTexto ??= ahora;

    if (que != QueLeer.todo) return _buscarDato(utiles, ahora);

    final instruccion = instruccionEncuadre(utiles);
    if (instruccion == null) {
      _bienSeguidas++;
      if (_bienSeguidas >= fotosBienParaLeer) {
        return PasoLectura(
          mensaje: armarLectura(utiles, avisarEncuadre: false),
          terminada: true,
          exito: true,
        );
      }
      return const PasoLectura();
    }
    _bienSeguidas = 0;

    // No dejarla atrapada: un afiche grande quizás nunca cabe entero
    if (ahora.difference(_primeraVezConTexto!) >= tiempoParaEncuadrar) {
      return PasoLectura(
        mensaje: 'No logré que el texto quepa entero. Te leo lo que veo. '
            '${armarLectura(utiles, avisarEncuadre: false)}',
        terminada: true,
        exito: true,
      );
    }
    return _instruir(instruccion, ahora);
  }

  PasoLectura _buscarDato(List<BloqueTexto> utiles, DateTime ahora) {
    final respuesta = switch (que) {
      QueLeer.vencimiento => _vencimiento(utiles, ahora),
      QueLeer.billete => _billete.procesar(utiles),
      QueLeer.medicamento => buscarDato?.call(utiles),
      _ => _precio(utiles, ahora),
    };
    if (respuesta != null) {
      return PasoLectura(mensaje: respuesta, terminada: true, exito: true);
    }

    if (ahora.difference(_inicio) >= tiempoBuscandoDato) {
      final fecha = _vencimientoSinConfirmar();
      if (fecha != null) return fecha;
      return PasoLectura(
        mensaje: switch (que) {
          QueLeer.billete => 'No reconocí el billete. Prueba con más luz, '
              'con el billete estirado y por el otro lado.',
          QueLeer.medicamento => 'No logré leer el nombre del remedio. '
              'Prueba con más luz y mostrando el lado con la letra más grande.',
          _ => 'No encontré $_dato. Si quieres, di: lee esto, '
              'y te leo todo el texto.',
        },
        terminada: true,
      );
    }

    if (ahora.difference(_ultimoHablado) < repetirPista) return const PasoLectura();

    // Fechas y precios suelen venir en letra chica: primero, acercarse
    final String pista;
    if (letraMasGrande(utiles) < letraPequena) {
      pista = 'Veo texto, pero la letra es pequeña. Acerca un poco el teléfono.';
    } else if (que == QueLeer.medicamento) {
      pista = 'Veo texto, pero todavía no distingo el nombre. Muestra el lado '
          'de la caja con la letra más grande y mantenla quieta.';
    } else if (que == QueLeer.billete) {
      pista = 'Veo texto, pero todavía no reconozco el billete. '
          'Estíralo y muéstralo entero, o dalo vuelta.';
    } else if (que == QueLeer.vencimiento) {
      pista = 'Veo texto, pero no la fecha. Gira el envase despacio: '
          'suele estar en la tapa, el fondo o un costado.';
    } else {
      pista = 'Veo texto, pero no un precio. Mueve el teléfono despacio '
          'por la etiqueta.';
    }
    return _hablar(pista, ahora);
  }

  /// La lectura de precios que más se repite o, si ninguna se repite, la más
  /// completa.
  String? _precio(List<BloqueTexto> utiles, DateTime ahora) {
    final lectura = responderPrecio(utiles);
    if (lectura != null) {
      _primerPrecio ??= ahora;
      final veces = (_preciosVistos[lectura] ?? 0) + 1;
      _preciosVistos[lectura] = veces;
      if (veces >= fotosIgualesPrecio) return lectura;
    }
    final desde = _primerPrecio;
    if (desde == null || ahora.difference(desde) < esperaPrecio) return null;
    return _preciosVistos.keys.reduce((a, b) => b.length > a.length ? b : a);
  }

  /// Una fecha clara se dice de inmediato. Una dudosa (sin etiqueta, con letras
  /// corregidas...) solo cuando se ve igual en [fotosIgualesFecha] fotos.
  String? _vencimiento(List<BloqueTexto> utiles, DateTime ahora) {
    final lectura = leerVencimiento(utiles, ahora);
    if (lectura == null || lectura.segura) return lectura?.respuesta;
    final veces = (_vencimientosVistos[lectura.respuesta] ?? 0) + 1;
    _vencimientosVistos[lectura.respuesta] = veces;
    return veces >= fotosIgualesFecha ? lectura.respuesta : null;
  }

  /// Al acabarse el tiempo, si se alcanzó a ver una sola fecha, se dice
  /// avisando. Si se vieron varias distintas, no se adivina.
  PasoLectura? _vencimientoSinConfirmar() {
    if (_vencimientosVistos.length != 1) return null;
    return PasoLectura(
      mensaje: 'Solo alcancé a ver la fecha una vez, así que puede estar mal. '
          '${_vencimientosVistos.keys.single}',
      terminada: true,
      exito: true,
    );
  }

  PasoLectura _sinTexto(DateTime ahora) {
    if (ahora.difference(_inicio) >= tiempoSinTexto) {
      final fecha = _vencimientoSinConfirmar();
      if (fecha != null) return fecha;
      return const PasoLectura(
        mensaje: 'No encontré texto. Prueba con más luz, con el texto a unos '
            '20 centímetros, y pídeme otra vez que lea.',
        terminada: true,
      );
    }
    if (ahora.difference(_ultimoHablado) < repetirPista) return const PasoLectura();

    const pistas = [
      'Todavía no veo texto. Apunta el teléfono hacia la hoja o la etiqueta.',
      'Prueba alejando un poco el teléfono, o con más luz.',
      'Mantén el teléfono quieto un momento.',
    ];
    return _hablar(pistas[_pista++ % pistas.length], ahora);
  }

  /// Misma lógica que la guía de búsqueda: no repetir demasiado seguido.
  PasoLectura _instruir(String instruccion, DateTime ahora) {
    final distinta = instruccion != _ultimaInstruccion;
    final espera = ahora.difference(_ultimoHablado);
    if ((distinta && espera >= pausaEntreMensajes) ||
        (!distinta && espera >= repetirInstruccion)) {
      _ultimaInstruccion = instruccion;
      return _hablar(instruccion, ahora);
    }
    return const PasoLectura();
  }

  PasoLectura _hablar(String mensaje, DateTime ahora) {
    _ultimoHablado = ahora;
    return PasoLectura(mensaje: mensaje);
  }
}

/// Cómo mover el teléfono para que el texto quepa y se lea bien,
/// o null si ya está bien encuadrado.
///
/// Si el texto se corta a la derecha, es que sigue más a la derecha: hay que
/// mover el teléfono hacia allá. Si se corta en lados opuestos, no cabe: alejar.
String? instruccionEncuadre(List<BloqueTexto> bloques) {
  final bordes = bordesCortados(bloques);
  final opuestos =
      (bordes.contains(Borde.izquierda) && bordes.contains(Borde.derecha)) ||
          (bordes.contains(Borde.arriba) && bordes.contains(Borde.abajo));
  if (bordes.length >= 3 || opuestos) return 'Aleja un poco el teléfono.';

  if (bordes.isNotEmpty) {
    const direcciones = {
      Borde.izquierda: 'a la izquierda',
      Borde.derecha: 'a la derecha',
      Borde.arriba: 'hacia arriba',
      Borde.abajo: 'hacia abajo',
    };
    final hacia = [
      for (final b in Borde.values)
        if (bordes.contains(b)) direcciones[b]!,
    ].join(' y ');
    return 'Mueve el teléfono un poco $hacia.';
  }

  if (letraMasGrande(bloques) < letraPequena) {
    return 'Acerca un poco el teléfono.';
  }
  return null;
}
