import '../domain/lesson.dart';
import '../domain/lesson_event.dart';
import 'lessons_repository.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  MODO DEMOSTRACIÓN / SIN BACKEND
//  La respuesta sintética de GET /lessons/next con L01 (contrato B11-1 §4.1), leída con el mismo modelo
//  que usará la API. Las cifras y el nombre de la tarjeta son INVENTADOS: no son de nadie.
// ─────────────────────────────────────────────────────────────────────────────

class DemoLessonsRepository implements LessonsRepository {
  const DemoLessonsRepository();

  @override
  bool get isDemo => true;

  @override
  Future<Lesson?> next() async => Lesson.fromResponse(_l01);

  /// No se guarda ni se envía nada.
  @override
  Future<void> sendEvent(LessonEvent event) async {}
}

/// La acción abre la lista de tarjetas: la tarjeta de ejemplo no existe.
const _l01 = <String, dynamic>{
  'leccion': {
    'id': 'L01',
    'version': 1,
    'idioma': 'es',
    'pilar': 'deuda',
    'titulo': 'Pagar una parte también cuenta',
    'duracion_s': 60,
    'por_que':
        'Pagaste una parte de tu tarjeta Visa de ejemplo: \$ 120.000 de \$ 300.000. Faltan \$ 180.000.',
    'rin': {'emocion': 'pensativo', 'gesto': 'asentir'},
    'concepto': {'texto': 'Lo que queda sin pagar puede seguir sumando intereses.'},
    'explicacion': [
      'Pagar una parte baja lo que debes. Eso ya es un avance.',
      'Lo que falta sigue pendiente. Si tu deuda cobra intereses, se calculan sobre eso. Y si fue menos del mínimo, también pueden cobrarte mora.',
      'Cuando se paga solo el mínimo mes a mes, la deuda dura más y termina costando más.',
    ],
    'ejercicio': {
      'tipo': 'prediccion',
      'pregunta': 'Dos personas deben lo mismo, con la misma tasa de interés y sin compras nuevas. Una paga siempre el mínimo y la otra paga más. ¿Quién termina primero?',
      'opciones': [
        {'id': 'a', 'texto': 'La que paga el mínimo'},
        {'id': 'b', 'texto': 'La que paga más'},
        {'id': 'c', 'texto': 'Las dos al tiempo'},
      ],
      'correcta': 'b',
    },
    'retroalimentacion': {
      'acierto': 'Eso es. Cada peso de más baja la deuda y los intereses que vienen.',
      'desacierto': 'Termina primero la que paga más: debe menos cada mes y le cobran menos intereses.',
    },
    'accion': {'texto': 'Ver lo que falta', 'ruta': '/app/tarjetas', 'hecha_cuando': 'abrir'},
    'comprension': {
      'pregunta': '¿Qué pasa si pagas solo el mínimo todos los meses?',
      'opciones': [
        {'id': 'a', 'texto': 'La deuda se acaba más rápido'},
        {'id': 'b', 'texto': 'Pagas más intereses en total'},
        {'id': 'c', 'texto': 'No cambia nada'},
      ],
      'correcta': 'b',
      'acierto': 'Así es. La deuda dura más y cuesta más.',
      'desacierto': 'Pagas más intereses en total, porque la deuda dura más tiempo.',
    },
    'fuentes': [
      {
        'titulo': 'El Espectador: cómo leer la factura de la tarjeta de crédito',
        'url': 'https://www.elespectador.com/economia/como-leer-la-factura-de-la-tarjeta-de-credito-article-753275/',
        'revisada': '2026-12-30',
      },
      {
        'titulo': 'Portafolio: consecuencias de pagar menos del mínimo de la tarjeta de crédito',
        'url': 'https://www.portafolio.co/economia/finanzas/cuidado-pagar-menos-del-minimo-en-su-tarjeta-de-credito-trae-consecuencias-graves-641163',
        'revisada': '2026-12-30',
      },
    ],
  },
};
