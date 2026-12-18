import 'package:flutter_test/flutter_test.dart';

import 'package:lumina/logica/datos_en_texto.dart';
import 'package:lumina/logica/interprete_comandos.dart';

void main() {
  // (frase, tipo esperado, clase esperada, objeto pedido esperado)
  final casos = <(String, TipoComando, String?, String?)>[
    ('Lumina, ¿qué tengo en frente?', TipoComando.queHayEnfrente, null, null),
    ('lumi que tengo enfrente', TipoComando.queHayEnfrente, null, null),
    ('¿Qué hay delante de mí?', TipoComando.queHayEnfrente, null, null),
    ('describe lo que ves', TipoComando.queHayEnfrente, null, null),
    // Leer textos
    ('Lumina, lee esto', TipoComando.leerTexto, null, null),
    ('léeme lo que dice', TipoComando.leerTexto, null, null),
    ('¿qué dice aquí?', TipoComando.leerTexto, null, null),
    ('qué hay escrito en este papel', TipoComando.leerTexto, null, null),
    ('puedes leer la etiqueta', TipoComando.leerTexto, null, null),
    ('Lumina ¿puedes decirme dónde está mi botella?', TipoComando.dondeEsta, 'bottle', 'botella'),
    ('¿dónde está el celular?', TipoComando.dondeEsta, 'cell phone', 'celular'),
    ('busca una silla', TipoComando.dondeEsta, 'chair', 'silla'),
    ('encuéntrame el control remoto', TipoComando.dondeEsta, 'remote', 'control remoto'),
    ('dónde están las tijeras', TipoComando.dondeEsta, 'scissors', 'tijeras'),
    ('dónde está la botella de agua', TipoComando.dondeEsta, 'bottle', 'botella agua'),
    // Clases nuevas del modelo Objects365
    ('dónde está mi billetera', TipoComando.dondeEsta, 'wallet/purse', 'billetera'),
    ('dónde están mis lentes', TipoComando.dondeEsta, 'glasses', 'lentes'),
    ('búscame las llaves', TipoComando.dondeEsta, 'key', 'llaves'),
    ('dónde está la silla de ruedas', TipoComando.dondeEsta, 'wheelchair', 'silla ruedas'),
    ('dónde está la llave de agua', TipoComando.dondeEsta, 'faucet', 'llave agua'),
    ('dónde hay un basurero', TipoComando.dondeEsta, 'trash bin can', 'basurero'),
    ('dónde está el coche de bebé', TipoComando.dondeEsta, 'stroller', 'coche bebe'),
    ('dónde está mi cepillo de dientes', TipoComando.dondeEsta, 'toothbrush', 'cepillo dientes'),
    ('dónde está mi mochila', TipoComando.dondeEsta, 'backpack', 'mochila'),
    ('dónde está el unicornio', TipoComando.dondeEsta, null, 'unicornio'),
    // Clases propias de Lumina (modelo entrenado)
    ('dónde está la puerta', TipoComando.dondeEsta, 'door', 'puerta'),
    ('busca la escalera mecánica', TipoComando.dondeEsta, 'escalator', 'escalera mecanica'),
    ('dónde está la escalera de mano', TipoComando.dondeEsta, 'ladder', 'escalera mano'),
    ('dónde hay un paso de cebra', TipoComando.dondeEsta, 'crosswalk', 'paso cebra'),
    ('dónde está', TipoComando.dondeEsta, null, null),
    ('Lumina guía mi camino', TipoComando.guiarCamino, null, null),
    ('guíame', TipoComando.guiarCamino, null, null),
    ('ayúdame a caminar', TipoComando.guiarCamino, null, null),
    ('llévame a la farmacia', TipoComando.irADestino, null, null),
    ('guíame a la farmacia', TipoComando.irADestino, null, null),
    ('para', TipoComando.detenerGuia, null, null),
    ('lumina detente', TipoComando.detenerGuia, null, null),
    ('silencio', TipoComando.detenerGuia, null, null),
    ('repite', TipoComando.repetir, null, null),
    ('dímelo otra vez', TipoComando.repetir, null, null),
    ('ayuda', TipoComando.ayuda, null, null),
    ('qué puedes hacer', TipoComando.ayuda, null, null),
    ('lumina', TipoComando.desconocido, null, null),
    ('qué lindo día', TipoComando.desconocido, null, null),
    ('¿dónde estoy?', TipoComando.desconocido, null, null),
    ('quiero un helado para comer', TipoComando.desconocido, null, null),
  ];

  group('interpretarComando', () {
    for (final (frase, tipo, clase, objeto) in casos) {
      test('"$frase"', () {
        final c = interpretarComando(frase);
        expect(c.tipo, tipo);
        expect(c.clase, clase);
        expect(c.objetoPedido, objeto);
      });
    }
  });

  group('Leer un dato puntual', () {
    final casosDato = <(String, QueLeer)>[
      ('¿Qué dice aquí?', QueLeer.todo),
      ('lee esto', QueLeer.todo),
      ('¿cuándo vence?', QueLeer.vencimiento),
      ('Lumina, ¿cuál es la fecha de vencimiento?', QueLeer.vencimiento),
      ('¿está vencido?', QueLeer.vencimiento),
      ('¿cuánto cuesta?', QueLeer.precio),
      ('¿qué precio tiene?', QueLeer.precio),
      ('¿está en oferta?', QueLeer.precio),
      ('¿hay alguna promoción?', QueLeer.precio),
      ('¿dónde está el precio?', QueLeer.precio),
      ('¿cuánto vale esto?', QueLeer.precio),
    ];
    for (final (frase, que) in casosDato) {
      test('"$frase"', () {
        final c = interpretarComando(frase);
        expect(c.tipo, TipoComando.leerTexto);
        expect(c.queLeer, que);
      });
    }
  });

  group('Comandos nuevos', () {
    final casos = <(String, TipoComando)>[
      ('¿De qué color es esto?', TipoComando.color),
      ('qué colores tiene', TipoComando.color),
      ('¿Está prendida la luz?', TipoComando.luz),
      ('¿hay luz?', TipoComando.luz),
      ('¿está oscuro?', TipoComando.luz),
      ('prende la linterna', TipoComando.linterna),
      ('abre la lupa', TipoComando.lupa),
      ('Lumina, ¿qué hora es?', TipoComando.hora),
      ('¿qué día es hoy?', TipoComando.fecha),
      ('¿cuánta batería me queda?', TipoComando.bateria),
      ('¡Auxilio!', TipoComando.emergencia),
      ('me caí', TipoComando.emergencia),
      ('emergencia', TipoComando.emergencia),
      ('pide ayuda', TipoComando.emergencia),
      ('no estoy bien', TipoComando.emergencia),
      ('cancelar', TipoComando.cancelar),
      ('estoy bien', TipoComando.cancelar),
      ('cancela la emergencia', TipoComando.cancelar),
      ('falsa alarma', TipoComando.cancelar),
      // Siguen funcionando como antes
      ('ayuda', TipoComando.ayuda),
      ('¿qué hay enfrente?', TipoComando.queHayEnfrente),
      ('¿dónde está la linterna?', TipoComando.dondeEsta),
    ];
    for (final (frase, tipo) in casos) {
      test('"$frase"', () => expect(interpretarComando(frase).tipo, tipo));
    }

    test('Apagar la linterna', () {
      final c = interpretarComando('apaga la linterna');
      expect(c.tipo, TipoComando.linterna);
      expect(c.encender, isFalse);
      expect(interpretarComando('prende la linterna').encender, isTrue);
    });

    test('Billetes', () {
      for (final frase in ['¿qué billete es?', '¿cuánta plata es esto?',
          'qué billete tengo']) {
        final c = interpretarComando(frase);
        expect(c.tipo, TipoComando.leerTexto, reason: frase);
        expect(c.queLeer, QueLeer.billete, reason: frase);
      }
    });
  });

  group('Remedios y descripción con IA', () {
    final casos = <(String, TipoComando)>[
      ('Recuérdame tomar esto a las 8', TipoComando.recordarMedicamento),
      ('agrega este remedio a las 9 de la noche', TipoComando.recordarMedicamento),
      ('¿Qué remedio es este?', TipoComando.cualMedicamento),
      ('¿cuál es esta pastilla?', TipoComando.cualMedicamento),
      ('¿qué remedios tengo?', TipoComando.listarMedicamentos),
      ('mis pastillas', TipoComando.listarMedicamentos),
      ('¿a qué hora tomo el losartán?', TipoComando.listarMedicamentos),
      ('borra el recordatorio del paracetamol', TipoComando.borrarMedicamento),
      ('cancela el recordatorio del paracetamol', TipoComando.borrarMedicamento),
      ('Descríbeme con detalle', TipoComando.describirIa),
      ('¿qué hay enfrente? con detalle', TipoComando.describirIa),
      ('describe todo', TipoComando.describirIa),
      // Sin cambios
      ('¿dónde están mis pastillas?', TipoComando.dondeEsta),
      ('cancelar', TipoComando.cancelar),
    ];
    for (final (frase, tipo) in casos) {
      test('"$frase"', () => expect(interpretarComando(frase).tipo, tipo));
    }

    test('El recordatorio guarda la frase para leer las horas', () {
      expect(interpretarComando('Recuérdame tomar esto a las 8').texto,
          'recuerdame tomar esto a las 8');
    });
  });
}
