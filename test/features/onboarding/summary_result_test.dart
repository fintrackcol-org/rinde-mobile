import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart' show ContractException;
import 'package:rinde_mobile/features/home/application/home_providers.dart' show clockProvider;
import 'package:rinde_mobile/features/onboarding/application/guest_plan_provider.dart';
import 'package:rinde_mobile/features/onboarding/application/onboarding_controller.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/onboarding/domain/commitments.dart';
import 'package:rinde_mobile/features/onboarding/domain/guest_plan.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_draft.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_flow.dart';
import 'package:rinde_mobile/features/onboarding/presentation/finish_views.dart';
import 'package:rinde_mobile/features/onboarding/presentation/onboarding_screen.dart';

const _cuota = CommitmentItem(
  key: 'k1',
  name: 'Cuota del celular',
  amount: '180000',
  dayOfMonth: '18',
  type: PaymentType.cuota,
);

/// Un borrador completo de «Organizar mis cuotas», como queda al terminar las preguntas.
final _full = <String, Object?>{
  'position': 'resumen',
  'improveFirst': 'deudas',
  'usuallyEnoughChoice': 'justo',
  'sources': [
    {'kind': 'sueldo'},
  ],
  'nextIncomeOn': '2026-12-30',
  'balance': '300000',
  'items': [_cuota.toJson()],
  'paymentsReviewed': true,
};

/// La respuesta de POST /liquidity/free/guest (contrato B04-1 §5.6). Cifras ficticias del diseño.
Map<String, Object?> _answer({
  num money = 300000,
  num deducted = 180000,
  num free = 120000,
  num shortfall = 0,
  String firstStep = 'anotar',
}) => {
  'status': shortfall > 0 ? 'negative' : 'ok',
  'money': money,
  'free': free,
  'shortfall': shortfall,
  'horizonEnd': '2026-12-29',
  'deducted': {'total': deducted},
  'missing': <String>[],
  'firstStep': firstStep,
};

const _noBalance = {
  'status': 'missing_data',
  'money': null,
  'free': null,
  'shortfall': null,
  'horizonEnd': null,
  'deducted': null,
  'missing': ['balance'],
  'firstStep': 'anotar',
};

Future<(ProviderContainer, MemoryDraftStore)> _pump(
  WidgetTester tester, {
  Map<String, Object?>? draft,
  bool enabled = true,
  GuestPlan Function()? plan,
  Size size = const Size(390, 1400),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final store = MemoryDraftStore();
  store.data['anon'] = jsonEncode({'v': 2, 'country': 'CO', 'language': 'es', ...draft ?? _full});
  final container = ProviderContainer(
    overrides: <Override>[
      sessionStorageProvider.overrideWithValue(MemorySessionStorage()),
      draftStoreProvider.overrideWithValue(store),
      systemLocalesProvider.overrideWithValue(const [Locale('es', 'CO')]),
      clockProvider.overrideWithValue(() => DateTime(2026, 12, 16, 10)),
      guestPlanEnabledProvider.overrideWithValue(enabled),
      if (plan != null) guestPlanProvider.overrideWith((_) async => plan()),
    ],
  );
  addTearDown(container.dispose);
  await container.read(sessionControllerProvider.future);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const OnboardingScreen(mode: OnboardingMode.guest),
      ),
      GoRoute(path: Routes.register, builder: (_, _) => const Text('registro falso')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: RindeTheme.light,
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

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('qué resultado sale (la app no calcula: elige con lo que manda el servidor)', () {
    OnboardingDraft draft({String? goal, List<CommitmentItem> items = const [_cuota]}) => OnboardingDraft(
      position: OnboardingSteps.result,
      country: 'CO',
      language: 'es',
      improveFirst: goal,
      items: items,
    );
    PlanView view(Map<String, Object?> json, OnboardingDraft d) => planViewOf(GuestPlan.fromJson(json), d);

    test('los cinco casos', () {
      expect(view(_answer(), draft(goal: 'deudas')), PlanView.installment);
      expect(view(_answer(firstStep: 'repartir'), draft(goal: 'ahorro')), PlanView.free);
      expect(view(_answer(), draft(goal: 'gastos')), PlanView.organize);
      expect(
        view(
          _answer(money: 120000, free: -60000, shortfall: 60000, firstStep: 'pagos'),
          draft(goal: 'deudas'),
        ),
        PlanView.short,
      );
      expect(view(_noBalance, draft(goal: 'deudas')), PlanView.noBalance);
    });

    test('objetivo cuotas sin pagos no habla de ninguna cuota', () {
      expect(
        view(_answer(deducted: 0, free: 300000), draft(goal: 'deudas', items: const [])),
        PlanView.organize,
      );
    });

    test('una respuesta incompleta o sin cifra por otra razón es un error, no una cifra', () {
      for (final bad in [
        null,
        {..._answer(), 'free': null},
        {..._answer(), 'deducted': null},
        {..._answer(), 'horizonEnd': 'mañana'},
        {..._answer(), 'firstStep': 'estable'},
        {
          ..._noBalance,
          'missing': ['next_income_date'],
        },
      ]) {
        expect(() => GuestPlan.fromJson(bad), throwsA(isA<ContractException>()), reason: '$bad');
      }
    });
  });

  testWidgets('apagado: al terminar sin cuenta sigue en el registro, como hoy', (tester) async {
    await _pump(tester, draft: {..._full, 'position': 'saldo'}, enabled: false);
    await _tap(tester, find.text('Continuar'));
    expect(find.text('registro falso'), findsOneWidget);
  });

  testWidgets('apagado: un borrador que quedó en el resumen no lo muestra', (tester) async {
    await _pump(tester, enabled: false);
    expect(find.text('¿Quedó todo bien?'), findsNothing);
    expect(find.text('Continuar'), findsOneWidget);
  });

  testWidgets('al terminar abre el resumen con cada respuesta, sin cifra libre', (tester) async {
    final (c, store) = await _pump(tester, draft: {..._full, 'position': 'saldo'});
    await _tap(tester, find.text('Continuar'));
    expect(_state(c).position, OnboardingSteps.summary);
    for (final text in [
      'Tu plan',
      '3 de 3',
      '¿Quedó todo bien?',
      'Puedes editar cualquier respuesta.',
      'Tu objetivo',
      'Organizar mis cuotas',
      'Cómo sueles llegar',
      'Con lo justo',
      'Cuota del celular',
      '\$\u00A0180.000 · 18 dic',
      'Próximo sueldo',
      '30 dic',
      'Tu saldo de hoy',
      '\$\u00A0300.000',
      'Puedes ver tu plan sin crear cuenta. Tu avance queda en este celular.',
      'Ver mi plan',
      'Volver a editar',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('120.000'), findsNothing);
    // La microlección de 30 s todavía no existe (B22-2).
    expect(find.textContaining('Ejemplo de 30 s'), findsNothing);
    await tester.pump(draftWriteDelay);
    expect((await store.read('anon') as Map)['position'], 'resumen');
  });

  testWidgets(r'lo pendiente dice «Por completar», nunca $0', (tester) async {
    await _pump(
      tester,
      draft: {'position': 'resumen', 'improveFirst': 'ahorro', 'usuallyEnoughChoice': 'prefiero_no'},
    );
    expect(find.text('Por completar'), findsNWidgets(3)); // pagos, ingreso y saldo
    expect(find.text('Sin responder'), findsOneWidget);
    expect(find.text('Próximo ingreso'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
  });

  testWidgets('sin pagos, sin fecha fija y con saldo cero: son respuestas, no pendientes', (tester) async {
    await _pump(
      tester,
      draft: {..._full, 'items': <Object>[], 'nextIncomeOn': null, 'noFixedIncomeDate': true, 'balance': '0'},
    );
    expect(find.text('Por completar'), findsNothing);
    expect(find.text('No tengo pagos pendientes'), findsOneWidget);
    expect(find.text('Sin fecha fija'), findsOneWidget);
    expect(find.text('\$\u00A00'), findsOneWidget);
  });

  testWidgets('editar cada respuesta abre su paso y vuelve al resumen, también con Atrás', (tester) async {
    final (c, _) = await _pump(tester);
    await _tap(tester, find.byTooltip('Editar Cómo sueles llegar'));
    expect(_state(c).position, OnboardingSteps.enough);
    await _tap(tester, find.text('Me suele sobrar'));
    await _tap(tester, find.text('Continuar'));
    expect(_state(c).position, OnboardingSteps.summary);
    expect(find.text('Me suele sobrar'), findsOneWidget);

    await _tap(tester, find.byTooltip('Editar Cuota del celular'));
    expect(_state(c).position, OnboardingSteps.payments);
    await _tap(tester, find.text('Confirmar mis pagos'));
    expect(_state(c).position, OnboardingSteps.summary);

    await _tap(tester, find.byTooltip('Editar Próximo sueldo'));
    await _tap(tester, find.text('Continuar'));
    expect(_state(c).position, OnboardingSteps.summary);

    await _tap(tester, find.byTooltip('Editar Tu saldo de hoy'));
    expect(_state(c).position, OnboardingSteps.balance);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_state(c).position, OnboardingSteps.summary);
  });

  testWidgets('cambiar el objetivo reordena las preguntas y no pierde nada', (tester) async {
    final (c, _) = await _pump(tester);
    final before = _state(c).draft;
    await _tap(tester, find.byTooltip('Editar Tu objetivo'));
    await _tap(tester, find.text('Empezar a ahorrar'));
    final after = _state(c);
    expect((after.position, after.draft.improveFirst), (OnboardingSteps.summary, 'ahorro'));
    expect(after.order.last, OnboardingSteps.payments);
    expect((after.draft.balance, after.draft.items.length), (before.balance, 1));
    expect(find.text('Empezar a ahorrar'), findsOneWidget);
    // «Volver a editar» abre la última pregunta del orden nuevo.
    await _tap(tester, find.text('Volver a editar'));
    expect(_state(c).position, OnboardingSteps.payments);
  });

  testWidgets('«Ver mi plan» muestra el resultado y reabrir la app vuelve ahí', (tester) async {
    final (c, store) = await _pump(tester, plan: () => GuestPlan.fromJson(_answer()));
    await _tap(tester, find.text('Ver mi plan'));
    expect(_state(c).position, OnboardingSteps.result);
    expect(find.text('Tu plan está listo'), findsOneWidget);
    await tester.pump(draftWriteDelay);
    expect((await store.read('anon') as Map)['position'], 'resultado');

    final saved = await store.read('anon') as Map<String, dynamic>;
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, draft: saved, plan: () => GuestPlan.fromJson(_answer()));
    expect(find.text('Tu plan está listo'), findsOneWidget);
    // Atrás vuelve al resumen.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Quedó todo bien?'), findsOneWidget);
  });

  testWidgets('si el cálculo falla no hay cifra, se conserva todo y se puede reintentar', (tester) async {
    var fail = true;
    final (c, _) = await _pump(
      tester,
      draft: {..._full, 'position': 'resultado'},
      plan: () => fail ? throw Exception('sin red') : GuestPlan.fromJson(_answer()),
    );
    expect(find.textContaining(r'$'), findsNothing);
    expect(_state(c).draft.balance, '300000');
    fail = false;
    await _tap(tester, find.text('Intentar de nuevo'));
    expect(find.text('Tu plan está listo'), findsOneWidget);

    // Falla al actualizar: la cifra anterior sigue, marcada.
    fail = true;
    c.invalidate(guestPlanProvider);
    await tester.pumpAndSettle();
    expect(find.text('\$\u00A0120.000'), findsWidgets);
    expect(find.text('Pendiente de actualizar'), findsOneWidget);
    expect(find.text('Intentar de nuevo'), findsOneWidget);
  });

  testWidgets('falta el saldo: «Completar mi saldo» lo pide y vuelve al resultado', (tester) async {
    Map<String, Object?> plan = _noBalance;
    final (c, _) = await _pump(
      tester,
      draft: {..._full, 'position': 'resultado', 'balance': ''},
      plan: () => GuestPlan.fromJson(plan),
    );
    expect(find.text('Falta tu saldo de hoy'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
    await _tap(tester, find.text('Completar mi saldo'));
    expect(_state(c).position, OnboardingSteps.balance);
    await tester.enterText(find.byType(EditableText), '300000');
    await tester.pump();
    plan = _answer();
    await _tap(tester, find.text('Continuar'));
    expect(_state(c).position, OnboardingSteps.result);
    expect(find.text('Tu plan está listo'), findsOneWidget);
  });

  testWidgets('en la app, un botón sin pantalla de destino no se muestra', (tester) async {
    for (final (goal, step) in [('deudas', 'anotar'), ('ahorro', 'repartir'), ('gastos', 'anotar')]) {
      await _pump(
        tester,
        draft: {..._full, 'position': 'resultado', 'improveFirst': goal},
        plan: () => GuestPlan.fromJson(_answer(firstStep: step)),
      );
      for (final label in ['Ir a Inicio', 'Revisar mi cuota', 'Crear mi primera meta', 'Ver próximo pago']) {
        expect(find.text(label), findsNothing, reason: '$goal: $label');
      }
      // Hasta que exista el Inicio del invitado, ningún resultado se queda sin salida.
      expect(find.text('Guardar en mi cuenta'), findsOneWidget, reason: goal);
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('las cinco variantes, con todos los destinos', () {
    Future<List<String>> show(
      WidgetTester tester,
      Map<String, Object?> json, {
      Map<String, Object?> draft = const {},
      Size size = const Size(390, 1400),
      double textScale = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final taps = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 12, 16, 10))],
          child: MaterialApp(
            theme: RindeTheme.light,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(textScale),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: PlanResultView(
                    plan: GuestPlan.fromJson(json),
                    draft: OnboardingDraft.fromJson({
                      'v': 2,
                      'country': 'CO',
                      'language': 'es',
                      ..._full,
                      ...draft,
                    }, suggestedCountry: 'CO'),
                    onHome: () => taps.add('inicio'),
                    onInstallment: () => taps.add('cuota'),
                    onGoal: () => taps.add('meta'),
                    onNextPayment: () => taps.add('pago'),
                    onExpenses: () => taps.add('gastos'),
                    onBalance: () => taps.add('saldo'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Nunca una etiqueta interna, y la salida al Inicio siempre está.
      for (final label in ['estable', 'por organizar', 'prioritario', 'por_organizar']) {
        expect(find.textContaining(RegExp(label, caseSensitive: false)), findsNothing);
      }
      expect(find.text('Ir a Inicio'), findsOneWidget);
      return taps;
    }

    void sees(List<String> texts) {
      for (final text in texts) {
        expect(find.text(text), findsWidgets, reason: text);
      }
    }

    testWidgets('cuota incluida: 300.000 − 180.000 = 120.000', (tester) async {
      final taps = await show(tester, _answer());
      sees([
        'Tu plan está listo',
        'Libre para gastar',
        'Hasta el 29 de diciembre',
        'Tienes hoy',
        '\$\u00A0300.000',
        'Cuota del celular',
        '\$\u00A0180.000',
        'Te queda',
        '\$\u00A0120.000',
        'Tu cuota del 18 ya está incluida.',
      ]);
      await _tap(tester, find.text('Revisar mi cuota'));
      expect(taps, ['cuota']);
    });

    testWidgets('varios pagos van juntos; uno que vence después no se dice incluido', (tester) async {
      final other = const CommitmentItem(
        key: 'k2',
        name: 'Internet',
        amount: '60000',
        dayOfMonth: '20',
      ).toJson();
      await show(
        tester,
        _answer(deducted: 240000, free: 60000),
        draft: {
          'items': [_cuota.toJson(), other],
        },
      );
      sees(['Pagos por cubrir', '\$\u00A0240.000']);

      // Vence el 10 de enero, después del 29 de diciembre.
      final late = const CommitmentItem(
        key: 'k1',
        name: 'Cuota del celular',
        amount: '180000',
        dayOfMonth: '10',
        type: PaymentType.cuota,
      ).toJson();
      await show(
        tester,
        _answer(deducted: 0, free: 300000),
        draft: {
          'items': [late],
        },
      );
      expect(find.textContaining('ya está incluida'), findsNothing);
      expect(find.text('Cuota del celular'), findsNothing);
    });

    testWidgets('plata libre', (tester) async {
      final taps = await show(
        tester,
        _answer(firstStep: 'repartir'),
        draft: {'improveFirst': 'ahorro', 'usuallyEnoughChoice': 'sobra'},
      );
      sees(['Dale nombre a tu meta', 'Una meta a tu ritmo', '\$\u00A0120.000']);
      await _tap(tester, find.text('Crear mi primera meta'));
      expect(taps, ['meta']);
    });

    testWidgets('por organizar: Rin solo repite «a veces te falta» si lo dijo', (tester) async {
      final taps = await show(
        tester,
        _answer(),
        draft: {'improveFirst': 'gastos', 'usuallyEnoughChoice': 'falta'},
      );
      sees([
        'Miremos tus gastos',
        'Revisa antes de apartar',
        'Me dijiste que a veces te falta plata. ¿Quedó algún gasto por fuera?',
      ]);
      await _tap(tester, find.text('Revisar mis gastos'));
      expect(taps, ['gastos']);
      await show(tester, _answer(), draft: {'improveFirst': 'gastos'});
      sees(['¿Quedó algún gasto por fuera?']);
    });

    testWidgets('te falta plata: 120.000 − 180.000 = faltan 60.000', (tester) async {
      final taps = await show(
        tester,
        _answer(money: 120000, free: -60000, shortfall: 60000, firstStep: 'pagos'),
      );
      sees([
        'Primero, lo que vence',
        'Te falta para cubrir tus pagos',
        '\$\u00A060.000',
        'Tu pago más cercano',
        'Cuota del celular',
      ]);
      expect(find.textContaining('-'), findsNothing);
      await _tap(tester, find.text('Ver próximo pago'));
      expect(taps, ['pago']);
    });

    testWidgets('falta el saldo: ninguna cifra', (tester) async {
      final taps = await show(tester, _noBalance, draft: {'balance': ''});
      sees(['Sigamos cuando quieras', 'Falta tu saldo de hoy']);
      expect(find.textContaining(r'$'), findsNothing);
      await _tap(tester, find.text('Completar mi saldo'));
      expect(taps, ['saldo']);
    });

    testWidgets('320 de ancho con letra 1,3: nada se desborda', (tester) async {
      for (final json in [
        _answer(),
        _answer(firstStep: 'repartir'),
        _answer(money: 120000, free: -60000, shortfall: 60000, firstStep: 'pagos'),
        _noBalance,
      ]) {
        await show(tester, json, size: const Size(320, 640), textScale: 1.3);
      }
    });
  });

  testWidgets('el resumen a 320 con letra 1,3 no se desborda', (tester) async {
    await _pump(tester, size: const Size(320, 640), textScale: 1.3);
    expect(tester.takeException(), isNull);
  });
}
