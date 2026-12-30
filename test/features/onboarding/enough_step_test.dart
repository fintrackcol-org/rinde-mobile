import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/onboarding/application/onboarding_controller.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/onboarding/domain/commitments.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_flow.dart';
import 'package:rinde_mobile/features/onboarding/presentation/onboarding_screen.dart';

const _question = '¿Te suele alcanzar la plata hasta tu próximo ingreso?';
const _arriendo = CommitmentItem(key: 'k1', name: 'Arriendo', amount: '800000', dayOfMonth: '5');

/// La bienvenida sin cuenta, con [draft] guardado en el celular.
Future<(ProviderContainer, MemoryDraftStore)> _pump(
  WidgetTester tester, {
  Map<String, Object?>? draft,
  String? goal,
  Size size = const Size(390, 1200),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemoryDraftStore();
  if (draft != null) store.data['anon'] = jsonEncode({'v': 2, 'country': 'CO', 'language': 'es', ...draft});
  final container = ProviderContainer(
    overrides: [
      sessionStorageProvider.overrideWithValue(MemorySessionStorage()),
      draftStoreProvider.overrideWithValue(store),
      systemLocalesProvider.overrideWithValue(const [Locale('es', 'CO')]),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sessionControllerProvider.future);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => OnboardingScreen(mode: OnboardingMode.guest, improveFirst: goal),
      ),
      GoRoute(path: Routes.register, builder: (_, _) => const Text('registro falso')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: theme ?? RindeTheme.light,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: true, textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container, store);
}

OnboardingState _state(ProviderContainer c) => c.read(onboardingControllerProvider(OnboardingMode.guest));

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('P01B: la nota cita el objetivo y el encabezado dice la sección', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final (goal, note) in [
      ('deudas', 'Con esto sabré cómo ayudarte a organizar tus cuotas.'),
      ('llegar', 'Con esto sabré cómo ayudarte a llegar a tu próximo pago.'),
      ('ahorro', 'Con esto sabré cómo ayudarte a empezar a ahorrar.'),
      ('gastos', 'Con esto sabré cómo ayudarte a entender tus gastos.'),
      (null, 'Con esto sabré cómo ayudarte mejor.'),
    ]) {
      await _pump(tester, goal: goal);
      expect(find.text(_question), findsOneWidget);
      expect(find.text(note), findsOneWidget, reason: '$goal');
    }
    expect(find.text('Tu situación'), findsOneWidget);
    expect(find.text('2 de 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Tu situación. 2 de 3'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('responder, volver atrás y reabrir: conserva la opción exacta y el paso', (tester) async {
    final (c, store) = await _pump(tester, goal: 'deudas');
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(_state(c).position, OnboardingSteps.enough, reason: 'sin elegir no sigue');

    await _tap(tester, 'Llego con lo justo');
    await _tap(tester, 'Continuar');
    expect(find.text('¿Qué pagos tienes por delante?'), findsOneWidget, reason: 'cuotas: primero los pagos');
    await tester.tap(find.byTooltip('Atrás'));
    await tester.pumpAndSettle();
    expect(find.text(_question), findsOneWidget);
    expect(_state(c).draft.usuallyEnoughChoice, 'justo');
    await _tap(tester, 'A veces me falta');
    await c.read(onboardingControllerProvider(OnboardingMode.guest).notifier).flush();
    final saved = jsonDecode(store.data['anon']!) as Map<String, dynamic>;
    expect((saved['position'], saved['usuallyEnoughChoice']), ('alcanza', 'falta'));

    final (again, _) = await _pump(tester, draft: saved);
    expect(find.text(_question), findsOneWidget);
    expect(_state(again).draft.usuallyEnough, 'a_veces');
  });

  testWidgets('«Prefiero no responder» sigue sin inventar un valor', (tester) async {
    final (c, _) = await _pump(tester, goal: 'ahorro');
    await _tap(tester, 'Prefiero no responder');
    expect(find.text('¿Cómo te entra la plata?'), findsOneWidget, reason: 'ahorro: primero el ingreso');
    expect((_state(c).draft.usuallyEnoughChoice, _state(c).draft.usuallyEnough), ('prefiero_no', null));
  });

  testWidgets('en Pagos, Rin repite lo que dijo y no le atribuye nada a quien no respondió', (tester) async {
    for (final (choice, note) in [
      ('justo', 'Dijiste que llegas con lo justo. Veamos qué pagos vienen primero.'),
      ('sobra', 'Dijiste que te suele sobrar. Veamos qué pagos vienen primero.'),
      ('falta', 'Dijiste que a veces te falta. Veamos qué pagos vienen primero.'),
      ('no_se', 'Veamos qué pagos vienen primero.'),
      ('prefiero_no', 'Veamos qué pagos vienen primero.'),
      (null, 'Veamos qué pagos vienen primero.'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await _pump(
        tester,
        draft: {
          'position': 'pagos',
          'usuallyEnoughChoice': ?choice,
          'items': [_arriendo.toJson()],
        },
      );
      expect(find.text(note), findsOneWidget, reason: '$choice');
    }
  });

  testWidgets('con cuotas el saldo es el último: ahí termina y pide la cuenta', (tester) async {
    final (c, _) = await _pump(tester, goal: 'deudas');
    await _tap(tester, 'Me suele sobrar');
    await _tap(tester, 'Continuar');
    await _tap(tester, 'No tengo pagos pendientes');
    await _tap(tester, 'Sueldo');
    await _tap(tester, 'Continuar');
    expect(_state(c).position, OnboardingSteps.balance);
    await _tap(tester, 'Completar después');
    expect(find.text('registro falso'), findsOneWidget);
  });

  testWidgets('cambiar el objetivo cambia el orden y conserva lo respondido', (tester) async {
    final (c, _) = await _pump(
      tester,
      draft: {
        'position': 'alcanza',
        'improveFirst': 'deudas',
        'balance': '5000',
        'usuallyEnoughChoice': 'justo',
      },
    );
    final controller = c.read(onboardingControllerProvider(OnboardingMode.guest).notifier);
    expect(_state(c).order[1], OnboardingSteps.payments);
    controller.setImproveFirst('ahorro');
    expect(_state(c).order[1], OnboardingSteps.income);
    expect((_state(c).draft.balance, _state(c).draft.usuallyEnoughChoice), ('5000', 'justo'));
  });

  testWidgets('un borrador de antes que quedó en el saldo pasa por los pagos antes de terminar', (
    tester,
  ) async {
    final (c, _) = await _pump(
      tester,
      draft: {'v': 1, 'position': 8, 'improveFirst': 'deudas', 'balance': '5000'},
    );
    await _tap(tester, 'Continuar');
    expect(_state(c).position, OnboardingSteps.payments);
    expect(_state(c).outcome, isNull);
  });

  testWidgets('P01B se lee completa a 320 con letra 1,3, en claro y oscuro', (tester) async {
    for (final theme in [RindeTheme.light, RindeTheme.dark]) {
      await _pump(tester, goal: 'llegar', size: const Size(320, 568), textScale: 1.3, theme: theme);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('No estoy seguro'));
      expect(find.text('Prefiero no responder').hitTestable(), findsOneWidget);
    }
  });
}
