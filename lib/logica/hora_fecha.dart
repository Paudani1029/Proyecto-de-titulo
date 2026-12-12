/// Frases para "¿Qué hora es?", "¿Qué día es hoy?" y "¿Cuánta batería me queda?".
/// Se dicen como las diría una persona en Chile, no como un reloj digital.
library;

const List<String> _dias = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo',
];

const List<String> _meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
  'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// "Son las 3 y 20 de la tarde." / "Es la una en punto del día."
String decirHora(DateTime t) {
  final h = t.hour;
  final m = t.minute;
  final h12 = h % 12 == 0 ? 12 : h % 12;

  final String minutos = switch (m) {
    0 => ' en punto',
    15 => ' y cuarto',
    30 => ' y media',
    _ => ' y $m',
  };
  final inicio = h12 == 1 ? 'Es la una' : 'Son las $h12';
  return '$inicio$minutos ${_momento(h)}.';
}

/// "las 8 de la mañana", "la una y media del día", "las 9 de la noche"
/// (para recordatorios: "a las 8 de la mañana").
String horaHablada(int h, int m) {
  final h12 = h % 12 == 0 ? 12 : h % 12;
  final String minutos = switch (m) {
    0 => '',
    15 => ' y cuarto',
    30 => ' y media',
    _ => ' y $m',
  };
  final base = h12 == 1 ? 'la una' : 'las $h12';
  return '$base$minutos ${_momento(h)}';
}

String _momento(int h) {

  final String momento;
  if (h == 0) {
    momento = 'de la noche';
  } else if (h < 6) {
    momento = 'de la madrugada';
  } else if (h < 12) {
    momento = 'de la mañana';
  } else if (h < 14) {
    momento = 'del día';
  } else if (h < 20) {
    momento = 'de la tarde';
  } else {
    momento = 'de la noche';
  }
  return momento;
}

/// "Hoy es sábado 12 de diciembre de 2026."
String decirFecha(DateTime t) {
  return 'Hoy es ${_dias[t.weekday - 1]} ${t.day} de ${_meses[t.month - 1]} '
      'de ${t.year}.';
}

/// "La batería está al 45 por ciento." (+ si se está cargando o conviene cargarla)
String decirBateria(int? nivel, {bool cargando = false}) {
  if (nivel == null) return 'No pude saber cuánta batería queda.';
  final base = 'La batería está al $nivel por ciento';
  if (cargando) {
    return nivel >= 100 ? '$base y ya terminó de cargar.' : '$base y se está cargando.';
  }
  if (nivel <= 15) return '$base. Carga el teléfono pronto.';
  if (nivel <= 30) return '$base. Te recomiendo cargarlo cuando puedas.';
  return '$base.';
}
