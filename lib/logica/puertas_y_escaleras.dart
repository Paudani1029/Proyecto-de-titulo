import '../models/deteccion.dart';

/// Puertas y escaleras en el modo guía y en la búsqueda.
///
/// Son distintas del resto de los objetos en dos cosas:
///  - Son GRANDES. Una puerta de 2 metros ya ocupa un tercio de la foto a unos
///    4 metros, así que los umbrales de una taza dirían "extiende la mano" cuando
///    todavía faltan varios pasos.
///  - El detector se equivoca más con ellas (una reja o un mueble se parecen), por
///    eso solo se avisa si aparecen en dos de las últimas tres fotos.
class CercaniaGrande {
  const CercaniaGrande({
    required this.lejos,
    required this.cerca,
    required this.muyCerca,
  });

  /// Fracción del alto de la foto que ocupa. Aproximados: falta calibrarlos
  /// con el teléfono en la mano.
  final double lejos;
  final double cerca;
  final double muyCerca;
}

const Map<String, CercaniaGrande> cercaniaGrandes = {
  'door': CercaniaGrande(lejos: 0.20, cerca: 0.45, muyCerca: 0.85),
  'stairs': CercaniaGrande(lejos: 0.15, cerca: 0.35, muyCerca: 0.70),
};

/// Desde qué tamaño avisa el modo guía.
///
/// La escalera avisa antes que los demás obstáculos, y también por el ANCHO: una
/// escalera que baja se ve como una franja ancha y de poca altura.
const double umbralPuertaGuia = 0.45;
const double umbralEscaleraGuia = 0.25;
const double umbralAnchoEscaleraGuia = 0.45;

bool avisaPuerta(Deteccion d) {
  final x = d.centroX;
  return x != null && x > 0.25 && x < 0.75 && d.alto >= umbralPuertaGuia;
}

bool avisaEscalera(Deteccion d) {
  final x = d.centroX;
  return x != null &&
      x > 0.15 &&
      x < 0.85 &&
      (d.alto >= umbralEscaleraGuia || d.ancho >= umbralAnchoEscaleraGuia);
}

/// Deja pasar una puerta o una escalera solo si se vio en [necesarias] de las
/// últimas [memoria] fotos. Todo lo demás (autos, personas...) pasa de inmediato.
class ConfirmadorPuertasEscaleras {
  static const int necesarias = 2;
  static const int memoria = 3;

  final List<Set<String>> _ultimas = [];

  List<Deteccion> filtrar(List<Deteccion> detecciones) {
    _ultimas.add({
      for (final d in detecciones)
        if (cercaniaGrandes.containsKey(d.clase)) d.clase,
    });
    if (_ultimas.length > memoria) _ultimas.removeAt(0);

    bool confirmada(String clase) =>
        _ultimas.where((f) => f.contains(clase)).length >= necesarias;

    return [
      for (final d in detecciones)
        if (!cercaniaGrandes.containsKey(d.clase) || confirmada(d.clase)) d,
    ];
  }

  void reiniciar() => _ultimas.clear();
}
