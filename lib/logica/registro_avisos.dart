/// Registro de los avisos de peligro, para probar Lumina en la calle.
///
/// Cada aviso queda anotado. Si la persona dice "falso aviso", el último aviso
/// se marca como falso. Con eso se pueden calibrar las distancias con datos
/// reales y tener métricas propias (cuántos avisos de cada tipo fueron falsos).
library;

class EntradaAviso {
  EntradaAviso({
    required this.hora,
    required this.clave,
    required this.mensaje,
    this.alto,
    this.centroX,
    this.confianza,
    this.falso = false,
  });

  factory EntradaAviso.desdeJson(Map<String, dynamic> j) => EntradaAviso(
        hora: DateTime.parse(j['hora'] as String),
        clave: j['clave'] as String,
        mensaje: j['mensaje'] as String,
        alto: (j['alto'] as num?)?.toDouble(),
        centroX: (j['x'] as num?)?.toDouble(),
        confianza: (j['conf'] as num?)?.toDouble(),
        falso: j['falso'] as bool? ?? false,
      );

  final DateTime hora;

  /// Tipo de aviso, ej. 'car:a tu derecha', 'stairs', 'semaforo:rojo'.
  final String clave;
  final String mensaje;

  /// Datos de la detección (si la hubo): tamaño, posición y confianza.
  final double? alto;
  final double? centroX;
  final double? confianza;

  bool falso;

  /// 'car', 'stairs', 'semaforo'...
  String get tipo => clave.split(':').first;

  Map<String, dynamic> aJson() => {
        'hora': hora.toIso8601String(),
        'clave': clave,
        'mensaje': mensaje,
        if (alto != null) 'alto': alto,
        if (centroX != null) 'x': centroX,
        if (confianza != null) 'conf': confianza,
        'falso': falso,
      };
}

class RegistroAvisos {
  RegistroAvisos([List<EntradaAviso>? entradas]) : _entradas = entradas ?? [];

  /// Tiempo después de un aviso en que todavía se puede marcar como falso.
  static const Duration ventanaFalso = Duration(seconds: 30);

  /// Se guardan como mucho estos avisos (los más antiguos se borran).
  static const int maximo = 3000;

  final List<EntradaAviso> _entradas;

  List<EntradaAviso> get entradas => List.unmodifiable(_entradas);

  void anotar(EntradaAviso e) {
    _entradas.add(e);
    if (_entradas.length > maximo) {
      _entradas.removeRange(0, _entradas.length - maximo);
    }
  }

  /// Marca como falso el último aviso, si fue hace poco. Devuelve el aviso
  /// marcado, o null si no había uno reciente.
  EntradaAviso? marcarFalso(DateTime ahora) {
    if (_entradas.isEmpty) return null;
    final ultimo = _entradas.last;
    if (ahora.difference(ultimo.hora) > ventanaFalso) return null;
    ultimo.falso = true;
    return ultimo;
  }

  void borrar() => _entradas.clear();

  /// "38 avisos, 5 marcados como falsos (13 %). Escalera: 6, 1 falso. ..."
  String resumen() {
    if (_entradas.isEmpty) {
      return 'Sin avisos registrados todavía. Activa el modo guía y, si un '
          'aviso no corresponde, di: falso aviso.';
    }
    final total = _entradas.length;
    final falsos = _entradas.where((e) => e.falso).length;
    final porTipo = <String, (int, int)>{};
    for (final e in _entradas) {
      final (t, f) = porTipo[e.tipo] ?? (0, 0);
      porTipo[e.tipo] = (t + 1, f + (e.falso ? 1 : 0));
    }
    final tipos = porTipo.entries.toList()
      ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    final partes = [
      for (final t in tipos)
        '${nombreTipoAviso(t.key)}: ${t.value.$1}'
            '${t.value.$2 > 0 ? ', ${t.value.$2} ${t.value.$2 == 1 ? 'falso' : 'falsos'}' : ''}',
    ];
    final pct = (100 * falsos / total).round();
    final marcados = falsos == 1 ? 'marcado como falso' : 'marcados como falsos';
    return '$total ${total == 1 ? 'aviso' : 'avisos'}, $falsos $marcados '
        '($pct %).\n${partes.join('\n')}';
  }

  /// Tabla para abrir en Excel o Google Sheets (separada por punto y coma).
  String aCsv() {
    final b = StringBuffer('hora;tipo;clave;mensaje;alto;centro_x;confianza;falso\n');
    String n(double? v) => v == null ? '' : v.toStringAsFixed(3).replaceAll('.', ',');
    for (final e in _entradas) {
      final mensaje = e.mensaje.replaceAll(';', ',').replaceAll('\n', ' ');
      b.writeln('${e.hora.toIso8601String()};${e.tipo};${e.clave};$mensaje;'
          '${n(e.alto)};${n(e.centroX)};${n(e.confianza)};${e.falso ? 'sí' : 'no'}');
    }
    return b.toString();
  }
}

/// Nombre legible de un tipo de aviso para el resumen.
String nombreTipoAviso(String tipo) => switch (tipo) {
      'stairs' => 'Escalera',
      'door' => 'Puerta',
      'person' => 'Persona',
      'semaforo' => 'Semáforo',
      'car' => 'Auto',
      'truck' => 'Camión',
      'bus' => 'Bus',
      'motorcycle' => 'Moto',
      'bicycle' => 'Bicicleta',
      'dog' => 'Perro',
      _ => tipo[0].toUpperCase() + tipo.substring(1),
    };
