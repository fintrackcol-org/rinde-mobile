import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/lessons/data/lessons_repository.dart';
import 'package:rinde_mobile/features/lessons/domain/lesson.dart';
import 'package:rinde_mobile/features/lessons/domain/lesson_event.dart';
import 'package:rinde_mobile/features/lessons/presentation/lesson_progress.dart';
import 'package:rinde_mobile/features/lessons/presentation/lesson_screen.dart';
import 'package:rinde_mobile/features/rin/rin.dart';

import '../../support/lesson_fixtures.dart';

const _idea = 'Lo que queda sin pagar puede seguir sumando intereses.';

Session _session({required bool demo}) => Session(
  user: const AuthUser(id: 'u1', email: 'ana@rinde.co'),
  accessToken: 'a',
  refreshToken: 'r',
  demo: demo,
);

class _FakeLessons implements LessonsRepository {
  _FakeLessons(this.answer);
  final Future<Lesson?> Function() answer;

  @override
  bool get isDemo => false;
  @override
  Future<Lesson?> next() => answer();
  @override
  Future<void> sendEvent(LessonEvent event) async {}
}

/// La misma ruta de la app, con un Inicio de mentira. La de verdad la cubre `router_test.dart`.
Future<void> _open(
  WidgetTester tester,
  String id, {
  LessonsRepository? lessons,
  bool demo = true,
  bool reduceMotion = false,
  double textScale = 1,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/app/lecciones/$id',
    routes: [
      GoRoute(path: Routes.app, builder: (_, _) => const Text('INICIO')),
      GoRoute(
        path: '/app/lecciones/:id',
        builder: (_, state) => LessonScreen(id: state.pathParameters['id']!),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(AppConfig(apiBaseUrl: '', environment: 'local', demoMode: demo)),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage(_session(demo: demo))),
        if (lessons != null) lessonsRepositoryProvider.overrideWithValue(lessons),
      ],
      child: MaterialApp.router(
        theme: RindeTheme.light,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion, textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Qué parte de cada segmento está pintada, de 0 a 1.
List<double> _filled(WidgetTester tester) {
  final bar = tester.widget<LessonProgress>(find.byType(LessonProgress));
  return [
    for (var i = 0; i < bar.total; i++)
      tester.getSize(find.byKey(LessonProgress.fillKey(i))).width /
          tester.getSize(find.byKey(LessonProgress.trackKey(i))).width,
  ];
}

Rin _rin(WidgetTester tester) => tester.widget<Rin>(find.byType(Rin));

void main() {
  testWidgets('/app/lecciones/demo muestra la barra y la idea clave de L01', (tester) async {
    await _open(tester, 'demo');
    expect(find.text('Pagar una parte también cuenta'), findsOneWidget);
    expect(find.text(_idea), findsOneWidget);
    expect(_filled(tester), [1, 0, 0, 0]);
    expect(find.bySemanticsLabel('Paso 1 de 4'), findsOneWidget);
  });

  testWidgets('abre también con el id de la lección', (tester) async {
    await _open(tester, 'L01');
    expect(find.text(_idea), findsOneWidget);
  });

  testWidgets('«Siguiente» avanza la barra y muestra cada texto de la explicación', (tester) async {
    await _open(tester, 'demo');
    final texts = Lesson.fromJson(l01Json()).explanation;
    for (final (i, text) in texts.indexed) {
      expect(find.text('Terminar lección'), findsNothing);
      await tester.tap(find.text('Siguiente'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(text), findsOneWidget);
      expect(_filled(tester), [for (var s = 0; s < 4; s++) s <= i + 1 ? 1 : 0]);
      expect(find.bySemanticsLabel('Paso ${i + 2} de 4'), findsOneWidget);
    }
    expect(find.text(_idea), findsNothing);
    expect(find.text('Siguiente'), findsNothing);
    await tester.tap(find.text('Terminar lección'));
    await tester.pumpAndSettle();
    expect(find.text('INICIO'), findsOneWidget);
  });

  testWidgets('el segmento se llena con una animación', (tester) async {
    await _open(tester, 'demo');
    await tester.tap(find.text('Siguiente'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(_filled(tester)[1], allOf(greaterThan(0), lessThan(1)));
  });

  testWidgets('con «reducir movimiento» la barra cambia de una vez y nada se mueve', (tester) async {
    await _open(tester, 'demo', reduceMotion: true);
    expect(_rin(tester).animate, isFalse);
    await tester.tap(find.text('Siguiente'));
    await tester.pump();
    expect(_filled(tester), [1, 1, 0, 0]);
  });

  testWidgets('Rin hace el gesto de la lección una vez y queda quieto', (tester) async {
    await _open(tester, 'demo');
    expect((_rin(tester).emotion, _rin(tester).gesture), (RinEmotion.pensativo, RinGesture.asentir));
    expect(_rin(tester).animate, isTrue);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(_rin(tester).animate, isFalse);
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(_rin(tester).animate, isFalse, reason: 'no lo repite en cada pantalla');
  });

  testWidgets('sin gesto, Rin está quieto desde el comienzo', (tester) async {
    final json = l01Json()..['rin'] = {'emocion': 'pensativo', 'gesto': null};
    await _open(tester, 'L01', lessons: _FakeLessons(() async => Lesson.fromJson(json)));
    expect(_rin(tester).animate, isFalse);
  });

  group('va al Inicio', () {
    final cases = <String, (String, Future<Lesson?> Function())>{
      'si hoy no hay lección': ('L01', () async => null),
      'si llega otra lección': ('L05', () async => Lesson.fromJson(l01Json())),
      'si el servidor falla': ('L01', () async => throw StateError('500')),
      'con «demo» si no es la demostración': ('demo', () async => Lesson.fromJson(l01Json())),
    };
    for (final MapEntry(key: name, value: (id, answer)) in cases.entries) {
      testWidgets(name, (tester) async {
        await _open(tester, id, demo: false, lessons: _FakeLessons(answer));
        await tester.pumpAndSettle();
        expect(find.text('INICIO'), findsOneWidget);
      });
    }
  });

  // Las cifras de la demostración son inventadas: no se le muestran a nadie como suyas.
  for (final id in ['demo', 'L01']) {
    testWidgets('con una cuenta real, la demostración no se ve: /app/lecciones/$id va al Inicio', (
      tester,
    ) async {
      await _open(tester, id, demo: false);
      await tester.pumpAndSettle();
      expect(find.text('INICIO'), findsOneWidget);
    });
  }

  testWidgets('con una cuenta real y el servidor, abre la lección', (tester) async {
    await _open(tester, 'L01', demo: false, lessons: _FakeLessons(() async => Lesson.fromJson(l01Json())));
    expect(find.text(_idea), findsOneWidget);
  });

  testWidgets('la barra cuenta las pantallas que trae la lección', (tester) async {
    final json = l01Json()..['explicacion'] = ['Un solo texto.'];
    await _open(tester, 'L01', lessons: _FakeLessons(() async => Lesson.fromJson(json)));
    expect(_filled(tester), [1, 0]);
  });

  testWidgets('los botones llevan su identificador para Maestro', (tester) async {
    String idOf(String label) => tester.getSemantics(find.text(label)).identifier;
    await _open(tester, 'demo');
    expect(idOf('Siguiente'), 'leccion_siguiente');
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
    }
    expect(idOf('Terminar lección'), 'leccion_terminar');
  });

  testWidgets('mientras llega dice «Cargando…» y se puede cerrar', (tester) async {
    await _open(tester, 'L01', lessons: _FakeLessons(() => Completer<Lesson?>().future));
    expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('INICIO'), findsOneWidget);
  });

  testWidgets('a 320 de ancho, poco alto y letra 1,3 nada se desborda', (tester) async {
    await _open(tester, 'demo', textScale: 1.3, size: const Size(320, 480));
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Terminar lección').hitTestable(), findsOneWidget);
  });
}
