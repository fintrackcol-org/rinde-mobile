// UX-1 (Mi plata y calendario): lo que la pantalla dice de un pago, de un filtro y de unos datos viejos
// tiene que ser verdad.
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/data/home_repository.dart';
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

const _stale = 'Lo que ves puede estar desactualizado: es lo último que llegó.';

Map<String, dynamic> _event(String day, String kind, String name, num? amount, String? status) => {
  'date': '2026-12-$day',
  'kind': kind,
  'id': name,
  'name': name,
  'amount': amount,
  'status': status,
};

PaymentCalendar _calendar(List<Map<String, dynamic>> events) => PaymentCalendar.fromJson({
  'month': '2026-12',
  'today': '2026-12-14',
  'money': 850000,
  'events': events,
  'cardDates': <Object>[],
  'totals': {'pending': 110000},
});

final _fixed = _calendar([
  _event('05', 'compromiso', 'Arriendo', 900000, 'pagado'),
  _event('10', 'compromiso', 'Internet', 65000, 'atrasado'),
  _event('18', 'compromiso', 'Celular', 45000, 'pendiente'),
]);

late FakeMoneyRepository repo;

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _open(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(390, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: Routes.calendar,
    routes: [GoRoute(path: Routes.calendar, builder: (_, _) => screen)],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        sessionControllerProvider.overrideWith(_Sessions.new),
        homeRepositoryProvider.overrideWithValue(FakeHomeRepository()),
        moneyRepositoryProvider.overrideWithValue(repo),
        welcomeStatusProvider.overrideWith((ref, _) async => statusOf(money: 850000)),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 14, 10)),
        initialHiddenAmountsProvider.overrideWithValue(false),
        draftStoreProvider.overrideWithValue(MemoryDraftStore()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: RindeTheme.light,
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      ),
    ),
  );
  await _settle(tester);
}

/// Si [label] sale tachado en «Pagos fijos del mes».
bool _struck(WidgetTester tester, String label) {
  var struck = false;
  tester.widget<Text>(find.textContaining(label, findRichText: false)).textSpan!.visitChildren((span) {
    if (span is TextSpan && span.text == label) struck = span.style?.decoration == TextDecoration.lineThrough;
    return true;
  });
  return struck;
}

void main() {
  setUp(() {
    repo = FakeMoneyRepository()
      ..onProfile = (() async => const MoneyProfile(
        welcomeDone: true,
        money: 850000,
        balance: 850000,
        commitments: [
          Commitment(id: 'Arriendo', name: 'Arriendo', amount: 900000, dayOfMonth: 5),
          Commitment(id: 'Internet', name: 'Internet', amount: 65000, dayOfMonth: 10),
          Commitment(id: 'Celular', name: 'Celular', amount: 45000, dayOfMonth: 18),
        ],
      ))
      ..onCalendar = ((_) async => _fixed.payments)
      ..onMonthCalendar = (_) async => _fixed;
  });

  testWidgets('Mi plata solo tacha lo pagado; lo vencido dice «atrasado»', (tester) async {
    await _open(tester, const MyMoneyScreen());
    expect(find.text('5 dic · Arriendo · Pagado'), findsOneWidget);
    expect(_struck(tester, '5 dic · Arriendo'), isTrue);
    expect(find.text('10 dic · Internet · atrasado'), findsOneWidget);
    expect(_struck(tester, '10 dic · Internet'), isFalse);
    expect(find.text('18 dic · Celular'), findsOneWidget);
    expect(_struck(tester, '18 dic · Celular'), isFalse);
  });

  testWidgets('sin saber qué se pagó, Mi plata muestra los pagos y no tacha ninguno', (tester) async {
    repo.onCalendar = (_) async => throw serverError;
    await _open(tester, const MyMoneyScreen());
    for (final label in ['5 dic · Arriendo', '10 dic · Internet', '18 dic · Celular']) {
      expect(find.text(label), findsOneWidget);
      expect(_struck(tester, label), isFalse, reason: label);
    }
  });

  testWidgets('si la recarga falla, el calendario y los próximos días avisan que el dato es viejo', (
    tester,
  ) async {
    Liquidity liquidity() => Liquidity.fromJson(const {
      'ready': true,
      'today': '2026-12-14',
      'money': 850000,
      'pace': 20000,
      'until': '2026-12-31',
      'days': [
        {'date': '2026-12-14', 'end': 850000, 'events': <Object>[]},
      ],
      'risk': 'ok',
    });
    for (final screen in [const CalendarScreen(), const LiquidityScreen()]) {
      repo
        ..onMonthCalendar = ((_) async => _fixed)
        ..onLiquidity = () async => liquidity();
      await _open(tester, screen);
      expect(find.text(_stale), findsNothing, reason: '$screen');
      repo
        ..onMonthCalendar = ((_) async => throw offlineError)
        ..onLiquidity = () async => throw offlineError;
      await tester.fling(find.byType(ListView).first, const Offset(0, 500), 1000);
      await _settle(tester);
      expect(find.text(_stale), findsOneWidget, reason: '$screen');
      expect(find.text('Tienes hoy'), findsOneWidget, reason: 'lo último se sigue viendo');
    }
  });

  testWidgets('el filtro no dice «No hay pagos» si los hay, y «Ver todo» los muestra', (tester) async {
    await _open(tester, const CalendarScreen());
    await tester.tap(find.text('Vacas'));
    await _settle(tester);
    expect(find.text('No tienes aportes a vacas este mes.'), findsOneWidget);
    expect(find.text('No hay pagos este mes.'), findsNothing);
    expect(find.text('Aún no hay pagos este mes'), findsNothing);
    await tester.tap(find.text('Ver todo'));
    await _settle(tester);
    expect(find.text('Internet'), findsOneWidget);
  });

  testWidgets('un mes de verdad vacío sigue diciéndolo, con cualquier filtro', (tester) async {
    repo.onMonthCalendar = (_) async => _calendar(const []);
    await _open(tester, const CalendarScreen());
    await tester.tap(find.text('Vacas'));
    await _settle(tester);
    expect(find.text('No hay pagos este mes.'), findsOneWidget);
  });

  testWidgets('la leyenda explica los otros puntos solo si salen en el mes', (tester) async {
    await _open(tester, const CalendarScreen());
    expect(find.text('Te entra plata'), findsNothing);
    repo.onMonthCalendar = (_) async => _calendar([_event('23', 'cobro', 'Andrés', 80000, 'pendiente')]);
    await _open(tester, const CalendarScreen());
    expect(find.text('Te entra plata'), findsOneWidget);
    expect(find.text('Tarjeta'), findsNothing);
  });
}
