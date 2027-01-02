import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart' show ContractException;
import 'package:rinde_mobile/features/lessons/domain/lesson.dart';
import 'package:rinde_mobile/features/lessons/domain/lesson_event.dart';
import 'package:rinde_mobile/features/rin/rin.dart';

import '../../support/lesson_fixtures.dart';

void main() {
  group('L01 del contrato B11-1', () {
    test('lee lo que encabeza la lección', () {
      final lesson = Lesson.fromJson(l01Json());
      expect(lesson.id, 'L01');
      expect(lesson.version, 1);
      expect(lesson.pillar, 'deuda');
      expect(lesson.title, 'Pagar una parte también cuenta');
      expect(lesson.seconds, 60);
      expect(
        lesson.why,
        r'Pagaste una parte de tu tarjeta Visa de ejemplo: $ 120.000 de $ 300.000. Faltan $ 180.000.',
      );
      expect(lesson.emotion, RinEmotion.pensativo);
      expect(lesson.gesture, RinGesture.asentir);
      expect(lesson.concept, 'Lo que queda sin pagar puede seguir sumando intereses.');
      expect(lesson.explanation, hasLength(3));
      expect(lesson.explanation.first, 'Pagar una parte baja lo que debes. Eso ya es un avance.');
    });

    test('lee el ejercicio con su retroalimentación y la comprensión', () {
      final lesson = Lesson.fromJson(l01Json());
      expect(lesson.exercise.kind, ExerciseKind.prediccion);
      expect(lesson.exercise.options.map((o) => o.id), ['a', 'b', 'c']);
      expect(lesson.exercise.correct, 'b');
      expect(lesson.feedback.right, startsWith('Eso es.'));
      expect(lesson.feedback.wrong, startsWith('Termina primero'));
      expect(lesson.feedback.neutral, isNull);
      expect(lesson.check.question, '¿Qué pasa si pagas solo el mínimo todos los meses?');
      expect(lesson.check.correct, 'b');
      expect(lesson.check.right, 'Así es. La deuda dura más y cuesta más.');
    });

    test('lee la acción y las fuentes; sin «ayuda» la lista queda vacía', () {
      final lesson = Lesson.fromJson(l01Json());
      expect(lesson.action.label, 'Ver lo que falta');
      expect(lesson.action.route, '/app/tarjetas/00000000-0000-4000-8000-000000000001');
      expect(lesson.action.doneWhen, 'abrir');
      expect(lesson.sources, hasLength(2));
      expect(lesson.sources.first.url, startsWith('https://www.elespectador.com/'));
      expect(lesson.sources.first.reviewed, '2026-12-30');
      expect(lesson.help, isEmpty);
    });
  });

  test('lee la ayuda de L05', () {
    final json = l01Json()
      ..['ayuda'] = [
        {'nombre': 'Línea de ejemplo', 'contacto': '000', 'url': 'tel:000'},
      ];
    expect(Lesson.fromJson(json).help.single.contact, '000');
  });

  test('un campo que no conoce no estorba', () {
    final json = l01Json()..['nuevo'] = {'x': 1};
    expect(Lesson.fromJson(json).id, 'L01');
  });

  test('sin gesto, o con uno que no conoce, Rin se queda quieto', () {
    for (final gesto in [null, 'bailar']) {
      final json = l01Json()..['rin'] = {'emocion': 'pensativo', 'gesto': gesto};
      expect(Lesson.fromJson(json).gesture, isNull, reason: '$gesto');
    }
  });

  test('con una emoción que no conoce, Rin está pensativo', () {
    final json = l01Json()..['rin'] = {'emocion': 'nueva', 'gesto': null};
    expect(Lesson.fromJson(json).emotion, RinEmotion.pensativo);
  });

  test('un campo obligatorio que falta o llega dañado no pasa', () {
    for (final campo in [
      'id',
      'version',
      'pilar',
      'titulo',
      'duracion_s',
      'por_que',
      'rin',
      'concepto',
      'explicacion',
      'ejercicio',
      'retroalimentacion',
      'accion',
      'comprension',
      'fuentes',
    ]) {
      expect(
        () => Lesson.fromJson(l01Json()..remove(campo)),
        throwsA(isA<ContractException>()),
        reason: 'sin $campo',
      );
      expect(
        () => Lesson.fromJson(l01Json()..[campo] = true),
        throwsA(isA<ContractException>()),
        reason: '$campo dañado',
      );
    }
    expect(() => Lesson.fromJson(l01Json()..['explicacion'] = <String>[]), throwsA(isA<ContractException>()));
  });

  group('la respuesta de /lessons/next', () {
    test('trae la lección', () => expect(Lesson.fromResponse(l01Response())?.id, 'L01'));

    test('vacía es null', () => expect(Lesson.fromResponse({'leccion': null}), isNull));

    test('con un tipo de ejercicio que no conoce, es como si no hubiera lección', () {
      final response = l01Response();
      ((response['leccion'] as Map)['ejercicio'] as Map)['tipo'] = 'karaoke';
      expect(Lesson.fromResponse(response), isNull);
    });

    test('si no es la forma del contrato, falla', () {
      expect(() => Lesson.fromResponse({}), throwsA(isA<ContractException>()));
      expect(() => Lesson.fromResponse([]), throwsA(isA<ContractException>()));
    });
  });

  group('LessonEvent', () {
    test('los 12 tipos se llaman como en el contrato E0-12', () {
      expect(LessonEventType.values.map((t) => t.wire), [
        'ofrecida', 'abierta', 'iniciada', 'respuesta', 'terminada', 'despues', 'no_me_interesa', //
        'no_es_asi', 'accion_elegida', 'accion_hecha', 'utilidad', 'seguimiento',
      ]);
    });

    test('toma el id y la versión de la lección', () {
      final event = LessonEvent(Lesson.fromJson(l01Json()), LessonEventType.iniciada);
      expect((event.lessonId, event.version), ('L01', 1));
    });

    test('«correcta» va solo en respuesta y seguimiento, y ahí es obligatoria', () {
      final lesson = Lesson.fromJson(l01Json());
      expect(LessonEvent(lesson, LessonEventType.respuesta, correct: true).correct, isTrue);
      expect(() => LessonEvent(lesson, LessonEventType.respuesta), throwsAssertionError);
      expect(() => LessonEvent(lesson, LessonEventType.abierta, correct: true), throwsAssertionError);
    });

    test('«util» va solo en utilidad, y ahí es obligatoria', () {
      final lesson = Lesson.fromJson(l01Json());
      expect(LessonEvent(lesson, LessonEventType.utilidad, useful: false).useful, isFalse);
      expect(() => LessonEvent(lesson, LessonEventType.utilidad), throwsAssertionError);
      expect(() => LessonEvent(lesson, LessonEventType.terminada, useful: true), throwsAssertionError);
    });
  });
}
