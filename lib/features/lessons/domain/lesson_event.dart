import 'lesson.dart';

/// Los 12 tipos de evento del contrato E0-12 (`docs/contratos/eventos-lecciones.md` de fintrack, §3).
enum LessonEventType {
  ofrecida('ofrecida'),
  abierta('abierta'),
  iniciada('iniciada'),
  respuesta('respuesta'),
  terminada('terminada'),
  despues('despues'),
  noMeInteresa('no_me_interesa'),
  noEsAsi('no_es_asi'),
  accionElegida('accion_elegida'),
  accionHecha('accion_hecha'),
  utilidad('utilidad'),
  seguimiento('seguimiento');

  const LessonEventType(this.wire);

  /// El `tipo` que recibe el servidor.
  final String wire;
}

/// Lo que hizo la persona con una lección. Nunca lleva texto libre, montos ni lo que respondió: solo si
/// acertó o si le sirvió. El `localId` y la espera en la cola los pone quien lo envía (B11-9).
class LessonEvent {
  LessonEvent(Lesson lesson, this.type, {this.correct, this.useful})
    : lessonId = lesson.id,
      version = lesson.version,
      assert(
        (correct != null) == (type == LessonEventType.respuesta || type == LessonEventType.seguimiento),
        '«correcta» va solo en respuesta y seguimiento',
      ),
      assert((useful != null) == (type == LessonEventType.utilidad), '«util» va solo en utilidad');

  final String lessonId;
  final int version;
  final LessonEventType type;
  final bool? correct;
  final bool? useful;
}
