import 'generador_respuestas.dart';
import 'semaforos.dart';

/// Avisos que también se sienten en la mano, por si la calle está ruidosa
/// o la voz de Lumina se pisa con TalkBack.
///
/// Cada aviso tiene un ritmo distinto para reconocerlo sin oírlo.
enum AvisoVibracion {
  escalera,
  vehiculo,
  obstaculo,
  puerta,
  semaforoRojo,
  semaforoVerde,
}

/// Patrones en el formato de Android: [espera, vibra, pausa, vibra, pausa, ...]
/// en milisegundos.
const Map<AvisoVibracion, List<int>> patronesVibracion = {
  // Tres largas: lo más peligroso, detenerse.
  AvisoVibracion.escalera: [0, 500, 200, 500, 200, 500],
  // Cinco cortas y rápidas: algo se mueve muy cerca.
  AvisoVibracion.vehiculo: [0, 90, 60, 90, 60, 90, 60, 90, 60, 90],
  // Dos cortas: obstáculo o persona al frente.
  AvisoVibracion.obstaculo: [0, 120, 120, 120],
  // Una corta: puerta.
  AvisoVibracion.puerta: [0, 120],
  // Dos largas: semáforo en rojo, esperar.
  AvisoVibracion.semaforoRojo: [0, 400, 250, 400],
  // Una larga: semáforo en verde.
  AvisoVibracion.semaforoVerde: [0, 600],
};

/// Mientras más alto, más importante (si llegan dos avisos juntos, vibra el más grave).
const Map<AvisoVibracion, int> _prioridad = {
  AvisoVibracion.escalera: 5,
  AvisoVibracion.vehiculo: 4,
  AvisoVibracion.obstaculo: 3,
  AvisoVibracion.puerta: 2,
  AvisoVibracion.semaforoRojo: 1,
  AvisoVibracion.semaforoVerde: 0,
};

/// Qué ritmo le toca a una alerta. Las urgentes que no son escalera son
/// vehículos, bicicletas o perros muy cerca.
AvisoVibracion avisoDeAlerta(Alerta alerta) {
  final clase = alerta.clave.split(':').first;
  if (clase == 'stairs') return AvisoVibracion.escalera;
  if (clase == 'door') return AvisoVibracion.puerta;
  if (alerta.urgente) return AvisoVibracion.vehiculo;
  return AvisoVibracion.obstaculo;
}

/// El aviso que debe vibrar cuando se dicen varias alertas a la vez.
AvisoVibracion? avisoMasImportante(List<Alerta> alertas) {
  AvisoVibracion? mejor;
  for (final a in alertas) {
    final aviso = avisoDeAlerta(a);
    if (mejor == null || _prioridad[aviso]! > _prioridad[mejor]!) mejor = aviso;
  }
  return mejor;
}

/// El aviso del semáforo según el mensaje que va a decir Lumina.
AvisoVibracion avisoDeSemaforo(String mensaje) => mensaje == textoSemaforoRojo
    ? AvisoVibracion.semaforoRojo
    : AvisoVibracion.semaforoVerde;
