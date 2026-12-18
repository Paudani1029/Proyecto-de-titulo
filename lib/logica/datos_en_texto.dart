export 'fechas_vencimiento.dart';
export 'precios.dart';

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
