import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/lesson.dart';
import '../domain/lesson_event.dart';
import 'demo_lessons_repository.dart';

/// Las lecciones de Rin y lo que la persona hace con ellas (contratos B11-1 y E0-12). Por ahora solo existe
/// `DemoLessonsRepository`; la que habla con el servidor llega en B11-9.
abstract interface class LessonsRepository {
  /// true = nada de esto viene de un servidor: las cifras son inventadas.
  bool get isDemo;

  /// GET /lessons/next. null: hoy no hay lección.
  Future<Lesson?> next();

  /// POST /lessons/:id/events.
  Future<void> sendEvent(LessonEvent event);
}

/// SIEMPRE la demostración, también con una cuenta real, hasta B11-9. Quien ofrezca una lección (la tarjeta
/// de Rin, B10-4c) debe mirar `isDemo`: sus cifras no son de la persona.
final lessonsRepositoryProvider = Provider<LessonsRepository>((ref) => const DemoLessonsRepository());
