import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/features/lessons/data/lessons_repository.dart';
import 'package:rinde_mobile/features/lessons/domain/lesson_event.dart';

void main() {
  LessonsRepository repository() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container.read(lessonsRepositoryProvider);
  }

  test('por ahora siempre es la demostración', () => expect(repository().isDemo, isTrue));

  test('la demostración entrega L01, con las cifras ya puestas', () async {
    final lesson = (await repository().next())!;
    expect(lesson.id, 'L01');
    expect(lesson.why, contains(r'$'));
    expect(lesson.why, isNot(contains('{')));
    expect(lesson.action.route, startsWith('/app/'));
  });

  test('un evento de la demostración no falla ni cambia la lección', () async {
    final lessons = repository();
    final lesson = (await lessons.next())!;
    await lessons.sendEvent(LessonEvent(lesson, LessonEventType.terminada));
    expect((await lessons.next())?.id, 'L01');
  });
}
