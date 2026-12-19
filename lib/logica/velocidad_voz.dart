import 'package:flutter/foundation.dart';

/// Un nivel de velocidad de la voz.
///
/// [tasa] es la de flutter_tts: en Android, 0,5 es la velocidad normal del
/// sistema y 1,0 el doble. Quienes usan lector de pantalla a diario suelen
/// preferir voces bastante más rápidas que la normal.
class NivelVoz {
  const NivelVoz(this.nombre, this.tasa);

  final String nombre;
  final double tasa;
}

const List<NivelVoz> nivelesVoz = [
  NivelVoz('muy lenta', 0.3),
  NivelVoz('lenta', 0.4),
  NivelVoz('normal', 0.5),
  NivelVoz('rápida', 0.6),
  NivelVoz('muy rápida', 0.75),
  NivelVoz('máxima', 0.9),
];

const int nivelVozNormal = 2;

/// Nivel elegido (índice en [nivelesVoz]). Se guarda en el teléfono.
final ValueNotifier<int> nivelVoz = ValueNotifier<int>(nivelVozNormal);

NivelVoz get nivelVozActual =>
    nivelesVoz[nivelVoz.value.clamp(0, nivelesVoz.length - 1)];

/// Cambia la velocidad [paso] niveles (+1 más rápida, -1 más lenta) y devuelve
/// qué decir. La confirmación se dice ya con la voz nueva, para que se note.
String cambiarVelocidadVoz(int paso) {
  final antes = nivelVoz.value;
  final despues = (antes + paso).clamp(0, nivelesVoz.length - 1);
  if (despues == antes) {
    return paso > 0
        ? 'Ya estoy hablando a la velocidad más rápida.'
        : 'Ya estoy hablando a la velocidad más lenta.';
  }
  nivelVoz.value = despues;
  return 'Voz ${nivelesVoz[despues].nombre}. Así hablo ahora.';
}

String restablecerVelocidadVoz() {
  if (nivelVoz.value == nivelVozNormal) {
    return 'Ya estoy hablando a la velocidad normal.';
  }
  nivelVoz.value = nivelVozNormal;
  return 'Voz normal. Así hablo ahora.';
}
