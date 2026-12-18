import 'clases_obj365.dart';

/// Clases del modelo de la app: las 365 de Objects365 y, a continuación, las que
/// agrega la cabeza entrenada para el modo guía (herramientas/guia/).
/// El orden importa: el modelo entrega el ÍNDICE de esta lista.
const List<String> clasesObj365Guia = [
  ...clasesObj365,
  'stairs',
  'door',
];
