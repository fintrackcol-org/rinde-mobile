// B03-5 (R21 del contrato B03-1): con el mismo dato del servidor, el Inicio, Mi plata y el calendario
// muestran la misma cifra de lo libre, y ninguna usa la del plan.
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/application/tour_controller.dart';
import 'package:rinde_mobile/features/home/data/home_models.dart';
import 'package:rinde_mobile/features/home/data/home_repository.dart';
import 'package:rinde_mobile/features/home/presentation/home_screen.dart';
import 'package:rinde_mobile/features/home/presentation/widgets/free_figure.dart';
import 'package:rinde_mobile/features/home/presentation/widgets/hero_card.dart';
import 'package:rinde_mobile/features/money/data/money_models.dart';
import 'package:rinde_mobile/features/money/data/money_repository.dart';
import 'package:rinde_mobile/features/money/presentation/my_money_screen.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/onboarding/data/onboarding_repository.dart';
import 'package:rinde_mobile/features/plan/data/plan_models.dart';
import 'package:rinde_mobile/features/plan/presentation/calendar_screen.dart';
import 'package:rinde_mobile/features/plan/presentation/liquidity_screen.dart';

import '../../support/fake_home_repository.dart';
import '../../support/fake_money_repository.dart';
import '../../support/home_fixtures.dart';

const _ana = Session(
  user: AuthUser(id: 'a', email: 'ana@rinde.co', name: 'Ana'),
  accessToken: 'a',
  refreshToken: 'r',
);

class _Sessions extends SessionController {
  @override
  Future<SessionState> build() => SynchronousFuture(const SessionState(session: _ana));
}

String _m(num value) => formatFor(kDefaultRegion).money(value);

const _balance = 850000;

late FakeHomeRepository home;
late FakeMoneyRepository repo;

Future<void> _open(
  WidgetTester tester,
  String path, {
  Size? size,
  double scale = 1,
  bool hidden = false,
}) async {
  tester.view.physicalSize = size ?? const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: path,
    routes: [
      GoRoute(path: Routes.app, builder: (_, _) => const HomeScreen()),
      GoRoute(path: Routes.myMoney, builder: (_, _) => const MyMoneyScreen()),
      GoRoute(path: Routes.calendar, builder: (_, _) => const CalendarScreen()),
      GoRoute(path: Routes.liquidity, builder: (_, _) => const LiquidityScreen()),
      GoRoute(
        path: Routes.fixBalance,
        builder: (_, _) => const Scaffold(body: Text('CORREGIR')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig(apiBaseUrl: '', environment: 'local')),
        sessionControllerProvider.overrideWith(_Sessions.new),
        homeRepositoryProvider.overrideWithValue(home),
        moneyRepositoryProvider.overrideWithValue(repo),
        welcomeStatusProvider.overrideWith((ref, _) async => statusOf(money: _balance)),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 14, 10)),
        initialHiddenAmountsProvider.overrideWithValue(hidden),
        draftStoreProvider.overrideWithValue(MemoryDraftStore()),
        tourSeenStoreProvider.overrideWithValue(MemoryTourSeenStore()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: RindeTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
          child: child!,
        ),
      ),
    ),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Las tres pantallas y dónde muestra cada una lo libre.
final _screens = <String, Type>{
  Routes.app: HeroCard,
  Routes.myMoney: FreeFigure,
  Routes.calendar: FreeFigure,
};

Finder _in(Type box, String text) =>
    find.descendant(of: find.byType(box), matching: find.text(text, findRichText: true));

void main() {
  setUp(() {
    // El plan trae otras cifras a propósito: si alguna pantalla las usa, se nota.
    home = FakeHomeRepository()
      ..onPlan = (() async => planOf(money: _balance, free: -77000, shortfall: 77000));
    repo = FakeMoneyRepository()
      ..onProfile = (() async => const MoneyProfile(welcomeDone: true, money: _balance, balance: _balance))
      ..onMonthCalendar = (month) async => PaymentCalendar(
        month: month,
        today: '2026-12-14',
        money: _balance,
        events: const [],
        cardDates: const [],
        pending: 660000,
        payments: const [],
      );
  });

  void serve(Map<String, dynamic> json) => home.onFree = () async => FreeMoney.fromJson(json);

  testWidgets('normal: la misma cifra y la misma fecha en las tres; «Tienes hoy» sigue siendo el saldo', (
    tester,
  ) async {
    serve(freeNormalJson);
    for (final MapEntry(key: path, value: box) in _screens.entries) {
      await _open(tester, path);
      expect(_in(box, _m(190000)), findsOneWidget, reason: path);
      expect(_in(box, 'Hasta el 30 de diciembre'), findsOneWidget, reason: path);
      expect(find.textContaining(_m(77000), findRichText: true), findsNothing, reason: 'el plan en $path');
      if (path != Routes.app) expect(find.text(_m(_balance)), findsOneWidget, reason: path);
    }
  });

  testWidgets('no alcanza: las tres dicen cuánto falta y Mi plata no usa el aviso del plan', (tester) async {
    serve(freeNegativeJson);
    for (final MapEntry(key: path, value: box) in _screens.entries) {
      await _open(tester, path);
      expect(_in(box, _m(300000)), findsOneWidget, reason: path);
      expect(_in(box, 'para tus pagos hasta el 30 de diciembre'), findsOneWidget, reason: path);
      expect(find.textContaining(_m(77000), findRichText: true), findsNothing, reason: 'el plan en $path');
      expect(find.textContaining('Alcanza'), findsNothing, reason: path);
    }
  });

  testWidgets('falta el saldo: las tres lo piden sin cifra, y lleva a completarlo', (tester) async {
    serve({
      ...freeMissingJson,
      'missing': ['income_type', 'balance'],
    });
    for (final MapEntry(key: path, value: box) in _screens.entries) {
      await _open(tester, path);
      expect(_in(box, '—'), findsOneWidget, reason: path);
      expect(_in(box, 'Agrega tu saldo para empezar'), findsOneWidget, reason: path);
      await tester.tap(_in(box, 'Agrega tu saldo para empezar'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('CORREGIR'), findsOneWidget, reason: path);
    }
  });

  testWidgets('en Mi plata, lo que se completa ahí mismo no es un enlace', (tester) async {
    serve(freeMissingJson); // falta la fecha del ingreso
    await _open(tester, Routes.myMoney);
    await tester.tap(_in(FreeFigure, 'Dinos qué día te entra plata para calcularlo.'), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MyMoneyScreen, skipOffstage: false), findsOneWidget);
  });

  testWidgets('si falla, ninguna muestra cifra ni vuelve a la del plan', (tester) async {
    home.onFree = () async => throw serverError;
    for (final MapEntry(key: path, value: box) in _screens.entries) {
      await _open(tester, path);
      expect(_in(box, 'No pudimos traer tu plata.'), findsOneWidget, reason: path);
      expect(find.textContaining(_m(77000), findRichText: true), findsNothing, reason: 'el plan en $path');
    }
  });

  testWidgets('apagado (FREE_MONEY): Mi plata y el calendario siguen como antes y no se pide', (
    tester,
  ) async {
    for (final path in [Routes.myMoney, Routes.calendar]) {
      await _open(tester, path);
      expect(find.byType(FreeFigure), findsNothing, reason: path);
    }
    await _open(tester, Routes.myMoney);
    expect(find.text(_m(77000)), findsOneWidget); // el aviso del plan
    expect(home.count('freeMoney'), 0);
  });

  testWidgets('halar para recargar también vuelve a pedir lo libre', (tester) async {
    for (final path in [Routes.myMoney, Routes.calendar]) {
      serve(freeNormalJson);
      await _open(tester, path);
      serve(freeNegativeJson);
      await tester.fling(find.byType(ListView).first, const Offset(0, 500), 1000);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(_in(FreeFigure, _m(300000)), findsOneWidget, reason: path);
    }
  });

  testWidgets('montos ocultos: la cifra no se ve ni la dice el lector', (tester) async {
    final semantics = tester.ensureSemantics();
    serve(freeNormalJson);
    for (final path in [Routes.myMoney, Routes.calendar]) {
      await _open(tester, path, hidden: true);
      expect(_in(FreeFigure, _m(190000)), findsNothing, reason: path);
      expect(tester.getSemantics(find.byType(FreeFigure)).label, isNot(contains('190')), reason: path);
    }
    semantics.dispose();
  });

  testWidgets('a 320 de ancho con letra 1,3 no se desborda', (tester) async {
    for (final json in [freeNormalJson, freeNegativeJson, freeMissingJson]) {
      serve(json);
      for (final path in [Routes.myMoney, Routes.calendar]) {
        await _open(tester, path, size: const Size(320, 1600), scale: 1.3);
        expect(tester.takeException(), isNull, reason: path);
      }
    }
  });

  testWidgets('los próximos días no dicen «te alcanza» si lo libre dice que falta', (tester) async {
    repo.onLiquidity = () async => Liquidity.fromJson(const {
      'ready': true,
      'today': '2026-12-14',
      'money': _balance,
      'pace': null,
      'until': '2026-12-31',
      'days': [
        {
          'date': '2026-12-20',
          'end': 450000,
          'events': [
            {'kind': 'compromiso', 'name': 'Arriendo', 'amount': 400000},
          ],
        },
      ],
      'firstShortfall': null,
      'lowest': {'date': '2026-12-20', 'amount': 450000},
      'risk': 'ok',
      'safeDailySpend': 0,
      'receivable': 0,
      'assumptions': <String>[],
    });
    serve(freeNormalJson);
    await _open(tester, Routes.liquidity);
    expect(find.text('Vas bien hasta el 31 de diciembre'), findsOneWidget);
    serve(freeNegativeJson);
    await _open(tester, Routes.liquidity);
    expect(find.text('Te faltan ${_m(300000)}'), findsOneWidget);
    expect(find.text('para tus pagos hasta el 30 de diciembre'), findsOneWidget);
    expect(find.textContaining('te alcanza.'), findsNothing);
  });
}
