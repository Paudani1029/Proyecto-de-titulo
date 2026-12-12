import 'dart:math' as math;

import 'hora_fecha.dart';
import 'interprete_comandos.dart' show normalizar;
import 'lector_textos.dart';

/// Una hora del día para tomar un remedio.
class HoraToma implements Comparable<HoraToma> {
  const HoraToma(this.hora, this.minuto);

  final int hora; // 0 a 23
  final int minuto; // 0 a 59

  String get hablada => horaHablada(hora, minuto);

  @override
  int compareTo(HoraToma other) =>
      (hora * 60 + minuto).compareTo(other.hora * 60 + other.minuto);

  @override
  bool operator ==(Object other) =>
      other is HoraToma && other.hora == hora && other.minuto == minuto;

  @override
  int get hashCode => hora * 60 + minuto;

  @override
  String toString() =>
      '${hora.toString().padLeft(2, '0')}:${minuto.toString().padLeft(2, '0')}';
}

/// Un remedio con sus horas de toma.
class Medicamento {
  const Medicamento({required this.id, required this.nombre, required this.horas});

  final String id;

  /// Como se lee en la caja: "Paracetamol 500 mg".
  final String nombre;
  final List<HoraToma> horas;

  Map<String, Object> toJson() => {
        'id': id,
        'nombre': nombre,
        'horas': [for (final h in horas) h.hora * 60 + h.minuto],
      };

  static Medicamento? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], nombre = json['nombre'], horas = json['horas'];
    if (id is! String || nombre is! String || horas is! List) return null;
    return Medicamento(
      id: id,
      nombre: nombre,
      horas: [
        for (final m in horas)
          if (m is int && m >= 0 && m < 24 * 60) HoraToma(m ~/ 60, m % 60),
      ]..sort(),
    );
  }
}

/// "a las 8 de la mañana y a las 8 de la noche"
String describirHoras(List<HoraToma> horas) {
  final partes = [for (final h in horas) 'a ${h.hablada}'];
  if (partes.isEmpty) return '';
  if (partes.length == 1) return partes.first;
  return '${partes.sublist(0, partes.length - 1).join(', ')} y ${partes.last}';
}

// ===========================================================================
// Horas dichas por voz: "a las 8", "a las 8 y media de la noche", "cada 8 horas"
// ===========================================================================

const Map<String, int> _numeros = {
  'una': 1, 'uno': 1, 'dos': 2, 'tres': 3, 'cuatro': 4, 'cinco': 5,
  'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10, 'once': 11,
  'doce': 12,
};

int? _numero(String s) => int.tryParse(s) ?? _numeros[s];

final RegExp _patronHora = RegExp(
  r'\b(?:a|y) las? (\d{1,2}|una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)'
  r'(?:(?: y |:| )(media|cuarto|\d{1,2}))?'
  r'(?: (de la manana|de la tarde|de la noche|de la madrugada|del dia|am|pm|a m|p m))?',
);

final RegExp _patronCada = RegExp(r'\bcada (\d{1,2}|seis|ocho|doce) horas?\b');

/// Horas que aparecen en una frase ya dicha por el usuario.
///
/// Si no dice "de la mañana / tarde / noche", supone lo más común para un
/// remedio: de 7 a 11 es de mañana y de 1 a 6, de tarde ("a las 3" = 15:00).
/// Lumina repite la hora entendida, así el usuario puede corregirla.
List<HoraToma> horasEnFrase(String frase) {
  final t = normalizar(frase);
  final horas = <HoraToma>{};

  for (final m in _patronHora.allMatches(t)) {
    var h = _numero(m.group(1)!);
    if (h == null || h > 23) continue;
    final extra = m.group(2);
    var min = 0;
    if (extra == 'media') {
      min = 30;
    } else if (extra == 'cuarto') {
      min = 15;
    } else if (extra != null) {
      min = int.parse(extra);
      if (min > 59) continue;
    }

    final momento = m.group(3);
    if (h <= 12) {
      switch (momento) {
        case 'de la noche':
          h = h == 12 ? 0 : h + 12; // "las 12 de la noche" = medianoche
        case 'de la tarde' || 'pm' || 'p m':
          if (h != 12) h += 12;
        case 'de la manana' || 'de la madrugada' || 'am' || 'a m':
          if (h == 12) h = 0;
        case 'del dia':
          if (h < 6) h += 12; // "la una del día" = 13:00
        default:
          if (h >= 1 && h <= 6) h += 12;
      }
    }
    horas.add(HoraToma(h % 24, min));
  }

  if (_contiene(t, 'mediodia')) horas.add(const HoraToma(12, 0));
  if (_contiene(t, 'medianoche')) horas.add(const HoraToma(0, 0));

  // "Cada 8 horas": desde la primera hora dicha, o desde las 8 de la mañana
  final cada = _patronCada.firstMatch(t);
  if (cada != null) {
    final n = _numero(cada.group(1)!) ?? 0;
    if (n >= 2 && n <= 12 && 24 % n == 0) {
      final inicio = horas.isEmpty ? const HoraToma(8, 0) : (horas.toList()..sort()).first;
      horas.clear();
      for (var i = 0; i < 24 ~/ n; i++) {
        horas.add(HoraToma((inicio.hora + i * n) % 24, inicio.minuto));
      }
    }
  }

  // Sin números: "en la mañana y en la noche"
  if (horas.isEmpty) {
    if (_contiene(t, 'en la manana') || _contiene(t, 'al despertar') ||
        _contiene(t, 'con el desayuno')) {
      horas.add(const HoraToma(8, 0));
    }
    if (_contiene(t, 'almuerzo')) horas.add(const HoraToma(13, 0));
    if (_contiene(t, 'en la tarde') || _contiene(t, 'con la once')) {
      horas.add(const HoraToma(17, 0));
    }
    if (_contiene(t, 'en la noche') || _contiene(t, 'antes de dormir') ||
        _contiene(t, 'con la cena')) {
      horas.add(const HoraToma(21, 0));
    }
  }
  return horas.toList()..sort();
}

bool _contiene(String texto, String trozo) => texto.contains(trozo);

// ===========================================================================
// Nombre del remedio en la caja
// ===========================================================================

/// Palabras que aparecen en las cajas pero no son el nombre del remedio.
const Set<String> _noEsNombre = {
  'comprimidos', 'comprimido', 'capsulas', 'capsula', 'tabletas', 'tableta',
  'recubiertos', 'recubiertas', 'jarabe', 'suspension', 'solucion', 'oral',
  'gotas', 'via', 'uso', 'venta', 'receta', 'medica', 'bajo', 'laboratorio',
  'laboratorios', 'lote', 'venc', 'vence', 'registro', 'isp', 'mg', 'ml',
  'contiene', 'cada', 'industria', 'chilena', 'chile', 'farmaceutica',
  'mantener', 'alcance', 'ninos', 'directa', 'libre', 'adultos', 'infantil',
  'liberacion', 'prolongada', 'blister', 'envase', 'clinico', 'muestra',
  'gratis', 'prohibida', 'su', 'de', 'la', 'el', 'en', 'con', 'por', 'x',
};

final RegExp _dosis = RegExp(
  r'\b\d+(?:[.,]\d+)?\s?(?:mg|g|mcg|µg|ml|ui|%)(?:\s?/\s?\d*\s?(?:ml|g))?',
  caseSensitive: false,
);

/// El nombre del remedio es casi siempre la letra MÁS GRANDE de la caja.
/// Se elige esa línea (descartando palabras como "comprimidos" o "venta bajo
/// receta") y se le agrega la dosis si aparece cerca ("Paracetamol 500 mg").
String? nombreEnEnvase(List<BloqueTexto> bloques) {
  String? mejor;
  var mejorAlto = 0.0;
  for (final b in bloquesConTexto(bloques)) {
    if (b.lineas.isEmpty) continue;
    final altoLinea = b.alto / b.lineas.length;
    for (final linea in b.lineas) {
      final limpio = _limpiarNombre(linea);
      if (limpio == null) continue;
      if (altoLinea > mejorAlto) {
        mejorAlto = altoLinea;
        mejor = limpio;
      }
    }
  }
  if (mejor == null) return null;

  // Dosis: en la misma línea o en cualquier otra de la caja
  if (!_dosis.hasMatch(mejor)) {
    for (final linea in lineasEnOrden(bloques)) {
      final d = _dosis.firstMatch(linea);
      if (d != null) {
        mejor = '$mejor ${d.group(0)!.trim()}';
        break;
      }
    }
  }
  return mejor;
}

/// Deja solo las palabras que pueden ser nombre; null si no queda ninguna.
String? _limpiarNombre(String linea) {
  final dosis = _dosis.firstMatch(linea)?.group(0);
  final sinDosis = linea.replaceAll(_dosis, ' ');
  final palabras = sinDosis
      .split(RegExp(r'[^A-Za-zÁÉÍÓÚÜÑáéíóúüñ\-]+'))
      .where((p) => p.length >= 3 && !_noEsNombre.contains(normalizar(p)))
      .toList();
  if (palabras.isEmpty) return null;
  // Un nombre de remedio no es una frase larga
  final nombre = palabras.take(3).map(_capitalizar).join(' ');
  return dosis == null ? nombre : '$nombre ${dosis.trim()}';
}

String _capitalizar(String p) =>
    p.isEmpty ? p : p[0].toUpperCase() + p.substring(1).toLowerCase();

/// Distancia de edición (cuántas letras cambiar para ir de [a] a [b]).
/// Sirve para aceptar errores chicos del lector: "Paracetamoi" ~ "Paracetamol".
int distancia(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var anterior = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final actual = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final costo = a[i - 1] == b[j - 1] ? 0 : 1;
      actual[j] = math.min(
        math.min(actual[j - 1] + 1, anterior[j] + 1),
        anterior[j - 1] + costo,
      );
    }
    anterior = actual;
  }
  return anterior[b.length];
}

/// Palabras "fuertes" de un nombre (sin dosis ni palabras cortas).
List<String> _palabrasClave(String nombre) => normalizar(nombre.replaceAll(_dosis, ' '))
    .split(' ')
    .where((p) => p.length >= 4 && !_noEsNombre.contains(p))
    .toList();

bool _aparece(String palabra, List<String> palabrasTexto) {
  final tolerancia = palabra.length >= 7 ? 2 : (palabra.length >= 5 ? 1 : 0);
  return palabrasTexto.any((p) => distancia(p, palabra) <= tolerancia);
}

/// ¿Cuál de los remedios guardados aparece en este texto? (o null)
Medicamento? reconocerMedicamento(List<String> lineas, List<Medicamento> guardados) {
  final palabrasTexto = normalizar(lineas.join(' ')).split(' ');
  Medicamento? mejor;
  var mejorPuntaje = 0;
  for (final m in guardados) {
    final claves = _palabrasClave(m.nombre);
    if (claves.isEmpty) continue;
    final encontradas = claves.where((c) => _aparece(c, palabrasTexto)).length;
    // La primera palabra (el nombre propiamente tal) tiene que estar
    if (!_aparece(claves.first, palabrasTexto)) continue;
    if (encontradas > mejorPuntaje) {
      mejorPuntaje = encontradas;
      mejor = m;
    }
  }
  return mejor;
}

/// Lee el nombre de una caja y lo confirma en dos fotos seguidas (el lector
/// a veces se equivoca en una letra con la caja en movimiento).
class LectorNombreMedicamento {
  String? _anterior;

  String? procesar(List<BloqueTexto> bloques) {
    final nombre = nombreEnEnvase(bloques);
    if (nombre == null) {
      _anterior = null;
      return null;
    }
    final previo = _anterior;
    _anterior = nombre;
    if (previo != null &&
        distancia(normalizar(previo), normalizar(nombre)) <= 2) {
      return nombre;
    }
    return null;
  }
}

/// "¿Qué remedio es este?": primero busca entre los guardados (responde al
/// tiro); si no está, dice el nombre que lee en la caja.
class IdentificadorMedicamento {
  IdentificadorMedicamento(this.guardados);

  final List<Medicamento> guardados;
  final LectorNombreMedicamento _lector = LectorNombreMedicamento();

  String? procesar(List<BloqueTexto> bloques) {
    final conocido = reconocerMedicamento(lineasEnOrden(bloques), guardados);
    if (conocido != null) {
      final horas = conocido.horas.isEmpty
          ? ''
          : ' Lo tomas ${describirHoras(conocido.horas)}.';
      return 'Es ${conocido.nombre}.$horas';
    }
    final nombre = _lector.procesar(bloques);
    if (nombre == null) return null;
    return 'Parece que dice: $nombre. No está en tus recordatorios. Si quieres '
        'agregarlo, di: recuérdame tomar esto, y la hora.';
  }
}

/// "¿Qué remedios tengo?"
String describirMisRemedios(List<Medicamento> lista) {
  if (lista.isEmpty) {
    return 'No tienes recordatorios de remedios. Para agregar uno, muéstrame '
        'la caja y di: recuérdame tomar esto a las 8.';
  }
  final partes = [
    for (final m in lista)
      m.horas.isEmpty ? m.nombre : '${m.nombre}, ${describirHoras(m.horas)}',
  ];
  final inicio = lista.length == 1 ? 'Tienes un remedio' : 'Tienes ${lista.length} remedios';
  return '$inicio: ${partes.join('. ')}.';
}
