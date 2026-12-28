import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/features/home/data/home_models.dart';
import 'package:rinde_mobile/features/home/domain/home_view.dart';
import 'package:rinde_mobile/features/onboarding/data/onboarding_repository.dart';
import 'package:rinde_mobile/features/rin/rin_motion.dart';
import 'package:rinde_mobile/features/rin_home/domain/rin_state.dart';

import '../../support/home_fixtures.dart';

// Una prueba por fila de `fintrack/ml/reglas/estados-rin.md` v0.6 (B10-2), con su id.

/// La sesión venció: deja datos viejos (`stale`) sin contar como error de carga ni falta de red.
const _expired = ApiException(code: ApiCodes.tokenExpired, status: 401);

final _enough = Block.data(planOf());
final _short = Block.data(planOf(free: -180700, shortfall: 180700));
final _negative = Block.data(planOf(money: -500000, pendingTotal: 0, free: -500000, shortfall: 500000));
const _noPlan = Block.data(MoneyPlan.notReady());

/// «Este mes» falló y queda el de antes: datos viejos y error de carga.
final _failedTotals = Block(value: totalsOf(), error: serverError);
final _staleTotals = Block(value: totalsOf(), error: _expired);
final _offlineTotals = Block(value: totalsOf(), error: offlineError);

final _notice = Block.data([budgetOf(BudgetLevel.exceeded)]);

Block<WelcomeStatus> _status({bool empty = false, num? money = 412300}) =>
    Block.data(statusOf(hasTransactions: !empty, money: money, balanceSet: money != null));

Block<FreeMoney> _free(Map<String, dynamic> json) => Block.data(FreeMoney.fromJson(json));

HomeView _view({
  bool empty = false,
  num? money = 412300,
  Block<MoneyPlan>? plan,
  Block<FreeMoney>? free,
  Block<MonthTotals>? totals,
  Block<List<BudgetStatus>> budgets = const Block(),
}) => buildHomeView(
  status: _status(empty: empty, money: money),
  plan: plan ?? _enough,
  free: free,
  totals: totals ?? Block.data(totalsOf()),
  budgets: budgets,
  today: DateTime(2026, 11, 21),
);

typedef _Rin = (RinEmotion, RinGesture?);

const _Rin _asleep = (RinEmotion.dormido, null);
const _Rin _calm = (RinEmotion.tranquilo, null);
const _Rin _caring = (RinEmotion.empatico, null);
const _Rin _greeting = (RinEmotion.feliz, RinGesture.saludar);
const _Rin _curious = (RinEmotion.curioso, RinGesture.asentir);

_Rin _rin(HomeView view, {bool hasOffer = false, bool muted = false}) {
  final state = rinStateFor(view, hasOffer: hasOffer, muted: muted);
  return (state.emotion, state.gesture);
}

/// Para las filas que no miran `hasOffer`: da lo mismo con lección y sin ella.
void _expectAlways(HomeView view, _Rin expected) {
  for (final hasOffer in [false, true]) {
    expect(_rin(view, hasOffer: hasOffer), expected, reason: 'hasOffer: $hasOffer');
  }
}

void main() {
  group('tabla del Inicio', () {
    test('E1 · Rin silenciado: dormido, pase lo que pase en el Inicio', () {
      for (final view in [
        _view(),
        _view(plan: const Block.loading()),
        _view(plan: _short),
        _view(empty: true),
        _view(totals: _offlineTotals),
      ]) {
        for (final hasOffer in [false, true]) {
          expect(_rin(view, hasOffer: hasOffer, muted: true), _asleep);
        }
      }
    });

    test('E2 · cargando: tranquilo, también con la cuenta vacía', () {
      final view = _view(plan: const Block.loading());
      expect(view.hero, isA<HeroLoading>());
      _expectAlways(view, _calm);
      _expectAlways(_view(empty: true, plan: const Block.loading()), _calm);
    });

    test('E3 · sin conexión: tranquilo, nunca ofrece la lección ni saluda', () {
      for (final view in [
        _view(totals: _offlineTotals),
        _view(plan: const Block.failed(offlineError)),
        _view(empty: true, totals: _offlineTotals),
      ]) {
        expect(view.offline, isTrue);
        _expectAlways(view, _calm);
      }
    });

    test('E4 · el Inicio ya muestra un aviso: tranquilo, también con la cuenta vacía', () {
      final view = _view(budgets: _notice);
      expect(view.notice, isNotNull);
      _expectAlways(view, _calm);
      _expectAlways(_view(empty: true, budgets: _notice), _calm);
    });

    test('E5 · cuenta vacía y pago en riesgo: empático, sin saludo', () {
      _expectAlways(_view(empty: true, plan: _short), _caring);
      _expectAlways(_view(empty: true, plan: _negative), _caring);
      _expectAlways(_view(empty: true, plan: _noPlan, money: -1), _caring);
    });

    test('E6 · cuenta vacía y datos al día: feliz y saluda', () {
      _expectAlways(_view(empty: true), _greeting);
      _expectAlways(_view(empty: true, plan: _noPlan, money: 0), _greeting);
    });

    test('E6b · cuenta vacía con datos viejos o error de carga: tranquilo', () {
      final stale = _view(empty: true, totals: _staleTotals);
      expect((stale.stale, stale.loadError), (true, false));
      _expectAlways(stale, _calm);
      final failed = _view(empty: true, plan: const Block.failed(serverError));
      expect((failed.stale, failed.loadError), (false, true));
      _expectAlways(failed, _calm);
    });

    test('E7 · plan en negativo y hay lección: empático', () {
      final view = _view(plan: _negative);
      expect((view.hero as HeroPlan).tone, PlanTone.negative);
      expect(_rin(view, hasOffer: true), _caring);
    });

    test('E8 · no alcanza para los pagos y hay lección: empático', () {
      final view = _view(plan: _short);
      expect((view.hero as HeroPlan).tone, PlanTone.short);
      expect(_rin(view, hasOffer: true), _caring);
    });

    test('E9 · saldo bajo cero, sin plan, y hay lección: empático', () {
      final view = _view(plan: _noPlan, money: -1);
      expect(view.hero, isA<HeroMoney>());
      expect(_rin(view, hasOffer: true), _caring);
    });

    test('E10 · pago en riesgo sin lección: empático', () {
      for (final view in [_view(plan: _negative), _view(plan: _short), _view(plan: _noPlan, money: -1)]) {
        expect(_rin(view), _caring);
      }
    });

    test('E11 · no se sabe cuánta plata hay: tranquilo', () {
      final view = _view(plan: _noPlan, money: null);
      expect(view.hero, isA<HeroUnknown>());
      _expectAlways(view, _calm);
    });

    test('E12 · le alcanza y hay lección: curioso y asiente', () {
      expect(_rin(_view(), hasOffer: true), _curious);
      expect(_rin(_view(plan: Block.data(planOf(free: 0))), hasOffer: true), _curious);
    });

    test('E13 · hay saldo, sin plan, y hay lección: curioso y asiente', () {
      expect(_rin(_view(plan: _noPlan), hasOffer: true), _curious);
      expect(_rin(_view(plan: _noPlan, money: 0), hasOffer: true), _curious);
    });

    test('E14 · le alcanza y no hay lección: tranquilo', () {
      expect(_rin(_view()), _calm);
    });

    test('E15 · hay saldo, sin plan ni lección: tranquilo', () {
      expect(_rin(_view(plan: _noPlan)), _calm);
    });
  });

  // C8 y C9 son del servidor; C14 a C16, de la pantalla de la lección.
  group('cruces: gana la primera fila', () {
    test('C1 · silenciado, sin conexión, con aviso y con lección: E1', () {
      final view = _view(totals: _offlineTotals, budgets: _notice);
      expect(_rin(view, hasOffer: true, muted: true), _asleep);
    });

    test('C2 · sin conexión, pago en riesgo y con lección: E3', () {
      expect(_rin(_view(plan: _short, totals: _offlineTotals), hasOffer: true), _calm);
    });

    test('C3 · con aviso, pago en riesgo y con lección: E4', () {
      expect(_rin(_view(plan: _short, budgets: _notice), hasOffer: true), _calm);
    });

    test('C4 · cuenta vacía, pago en riesgo y con lección: E5', () {
      expect(_rin(_view(empty: true, plan: _short), hasOffer: true), _caring);
    });

    test('C5 · cuenta vacía, saldo sin decir, datos al día y con lección: E6', () {
      expect(_rin(_view(empty: true, plan: _noPlan, money: null), hasOffer: true), _greeting);
    });

    test('C6 · saldo sin decir, con movimientos y con lección: E11', () {
      expect(_rin(_view(plan: _noPlan, money: null), hasOffer: true), _calm);
    });

    test('C7 · no alcanza para los pagos y la lección es de Deuda: E8', () {
      expect(_rin(_view(plan: _short), hasOffer: true), _caring);
    });

    test('C10 · cuenta vacía, le alcanza y error de carga: E6b', () {
      expect(_rin(_view(empty: true, totals: _failedTotals), hasOffer: true), _calm);
    });

    test('C11 · cuenta vacía, saldo sin decir y error de carga: E6b', () {
      final view = _view(empty: true, plan: _noPlan, money: null, totals: _failedTotals);
      expect(_rin(view, hasOffer: true), _calm);
    });

    test('C12 · cuenta vacía, saldo de cero en adelante y datos viejos: E6b', () {
      final view = _view(empty: true, plan: _noPlan, money: 0, totals: _staleTotals);
      expect(_rin(view, hasOffer: true), _calm);
    });

    test('C13 · cuenta vacía, pago en riesgo y error de carga: E5', () {
      expect(_rin(_view(empty: true, plan: _short, totals: _failedTotals), hasOffer: true), _caring);
    });
  });

  // `HeroFree` y `HeroMissing` (B03-3) llegaron después de la tabla. Regla acordada con el equipo en B10-3.
  // `HeroPlan` y `HeroMoney` siguen: la app los usa con FREE_MONEY apagado.
  group('libre hasta tu próximo ingreso (sin fila en B10-2)', () {
    final enough = _free(freeNormalJson);
    final short = _free(freeNegativeJson);
    final missing = _free(freeMissingJson);

    test('HeroFree sin faltante: como E12 y E14; con la cuenta vacía, E6 o E6b', () {
      final view = _view(free: enough);
      expect(view.hero, isA<HeroFree>());
      expect(_rin(view, hasOffer: true), _curious);
      expect(_rin(view), _calm);
      _expectAlways(_view(empty: true, free: enough), _greeting);
      _expectAlways(_view(empty: true, free: enough, totals: _failedTotals), _calm);
    });

    test('HeroFree negativo: pago en riesgo, como E5, E8 y E10', () {
      _expectAlways(_view(free: short), _caring);
      _expectAlways(_view(empty: true, free: short), _caring);
    });

    test('HeroMissing: no se sabe, como E11; con la cuenta vacía, E6 o E6b', () {
      final view = _view(free: missing);
      expect(view.hero, isA<HeroMissing>());
      _expectAlways(view, _calm);
      _expectAlways(_view(empty: true, free: missing), _greeting);
      _expectAlways(_view(empty: true, free: missing, totals: _failedTotals), _calm);
    });
  });
}
