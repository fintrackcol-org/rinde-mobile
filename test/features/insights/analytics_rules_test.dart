import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/features/home/data/home_models.dart';
import 'package:rinde_mobile/features/insights/data/month_analytics.dart';
import 'package:rinde_mobile/features/insights/domain/analytics_rules.dart';
import 'package:rinde_mobile/features/period/data/period_models.dart';

/// Las pruebas de analytics.test.js y highlights.test.js de la web.
const t = Tr('es', {});
final f = formatFor(kDefaultRegion);

/// El formato de moneda pone un espacio duro después del signo: se compara con uno normal.
String plain(String text) => text.replaceAll(' ', ' ');

MonthAnalytics _a({
  required List<HealthPart> parts,
  int day = 29,
  int days = 31,
  List<num> daily = const [],
  bool available = true,
  num spent = 148000,
  num projected = 158207,
  num income = 10000,
  num balance = -148207,
}) => MonthAnalytics(
  month: '2026-10',
  day: day,
  daysInMonth: days,
  empty: false,
  daily: daily,
  previousScore: null,
  projection: (
    available: available,
    spent: spent,
    projected: projected,
    pendingFixed: 0,
    oneOff: 0,
    saved: 0,
    income: income,
    possibleIncome: 0,
    balance: balance,
  ),
  smallExpenses: (
    threshold: 20000,
    count: 0,
    total: 53000,
    share: 0,
    yearly: 0,
    flagged: false,
    top: const [],
  ),
  score: 0,
  level: HealthLevel.risk,
  parts: parts,
);

HealthPart _part(String key, num points, [num? value = 0]) => (key: key, points: points, value: value);

AnalyticsProjection _projection({required num balance}) => (
  available: true,
  spent: 0,
  projected: 2000000,
  pendingFixed: 0,
  oneOff: 0,
  saved: 0,
  income: 2500000,
  possibleIncome: 0,
  balance: balance,
);

SmallExpenses _small(int count, bool flagged) => (
  threshold: 20000,
  count: count,
  total: 90000,
  share: 6,
  yearly: 1080000,
  flagged: flagged,
  top: const [],
);

void main() {
  group('textos de «Tu mes en números»', () {
    test('la proyección explica desde cuándo hay y dice si sobra o falta', () {
      final early = _projection(balance: 0);
      expect(
        projectionMessage(
          (
            available: false,
            spent: early.spent,
            projected: early.projected,
            pendingFixed: 0,
            oneOff: 0,
            saved: 0,
            income: early.income,
            possibleIncome: 0,
            balance: 0,
          ),
          t,
          f,
        ),
        contains('día 3'),
      );
      expect(
        plain(projectionMessage(_projection(balance: 500000), t, f)),
        contains(r'te sobrarían $ 500.000'),
      );
      expect(
        plain(projectionMessage(_projection(balance: -300000), t, f)),
        contains(r'te faltarían $ 300.000'),
      );
    });

    test('barras de gastos hormiga: contra el mayor total, sin importar el orden', () {
      ({String description, int count, num total}) i(num v) => (description: 'x', count: 1, total: v);
      final bars = smallExpenseBars([i(15000), i(28500), i(15500)]);
      expect(bars[1], 1.0);
      expect(bars[2], closeTo(0.544, 0.001));
      expect(bars[0], closeTo(0.526, 0.001));
      expect(smallExpenseBars([i(0), i(0)]), [0.0, 0.0]);
      expect(smallExpenseBars([]), isEmpty);
    });

    test('gastos hormiga: sin alarma con pocos; con 5 o más, total, porcentaje y año', () {
      expect(smallExpensesMessage(_small(0, false), t, f), contains('no tienes gastos'));
      expect(smallExpensesMessage(_small(2, false), t, f), contains('vas bien'));
      final text = plain(smallExpensesMessage(_small(9, true), t, f));
      expect(text, contains(r'9 gastos de $ 20.000 o menos suman $ 90.000 (6 %'));
      expect(text, contains(r'$ 1.080.000 en un año'));
    });

    test('cada parte del puntaje, también sin datos', () {
      expect(describePart(_part('savings', 0, 12), t, f).detail, 'Ahorras el 12 % de tus ingresos');
      expect(describePart(_part('budgets', 0, null), t, f).detail, contains('Crea presupuestos'));
      expect(describePart(_part('stability', 0, -8), t, f).detail, 'Gastas 8 % menos que tu promedio');
      expect(describePart(_part('small_expenses', 0, 4), t, f).label, 'Gastos hormiga');
    });

    test('formatNumber: coma decimal y a lo sumo un decimal', () {
      expect((formatNumber(17.5, f), formatNumber(12.345, f), formatNumber(25, f)), ('17,5', '12,3', '25'));
    });

    test('el ahorro negativo no se muestra como porcentaje', () {
      expect(savingsDetail(17.5, t, f), 'Ahorras el 17,5 % de tus ingresos');
      expect(savingsDetail(-1482.1, t, f), 'Gastas 15,8 veces lo que ingresas');
      expect(savingsDetail(-30, t, f), 'Gastas un 30 % más de lo que ingresas');
      expect(savingsDetail(null, t, f), 'Aún no hay ingresos este mes');
    });
  });

  group('nextAction', () {
    test('con ingresos muy bajos frente al gasto pide registrarlos', () {
      final action = nextAction(
        _a(
          parts: [
            _part('savings', 0, -1482),
            _part('budgets', 12.5, null),
            _part('stability', 12.5, null),
            _part('small_expenses', 0, 35.8),
          ],
        ),
        t,
        f,
      )!;
      expect(
        (action.title, action.gain, action.to),
        ('Registra tus ingresos del mes', 25, Routes.recordIncome),
      );
    });

    test('elige la parte con menos puntos', () {
      final action = nextAction(
        _a(parts: [_part('savings', 22, 18), _part('budgets', 12.5, null), _part('small_expenses', 5, 16)]),
        t,
        f,
      )!;
      expect(action.title, 'Recorta los gastos hormiga');
      expect(plain(action.detail), contains(r'ahorras $ 26.500'));
      expect(action.gain, 20);
    });

    test('sin presupuestos invita a crear uno; la estabilidad sin historial no cuenta', () {
      final action = nextAction(
        _a(
          parts: [
            _part('savings', 24, 19),
            _part('budgets', 12.5, null),
            _part('stability', 12.5, null),
            _part('small_expenses', 25, 2),
          ],
        ),
        t,
        f,
      )!;
      expect((action.title, action.to), ('Crea tu primer presupuesto', Routes.budgets));
    });

    test('con todo en buen nivel no propone nada', () {
      expect(nextAction(_a(parts: [_part('savings', 25, 30), _part('budgets', 25, 2)]), t, f), isNull);
    });
  });

  group('paceSeries', () {
    test('une lo gastado hasta hoy con la proyección en línea recta', () {
      final series = paceSeries(_a(parts: const [], day: 2, days: 4, daily: [100, 300], projected: 700));
      expect(series.map((p) => (p.day, p.real, p.projection)), [
        (1, 100, null),
        (2, 300, 300),
        (3, null, 500),
        (4, null, 700),
      ]);
    });

    test('sin proyección disponible solo muestra lo gastado', () {
      final series = paceSeries(
        _a(parts: const [], day: 1, days: 3, daily: [50], projected: 150, available: false),
      );
      expect(series.map((p) => (p.day, p.real, p.projection)), [
        (1, 50, null),
        (2, null, null),
        (3, null, null),
      ]);
    });
  });

  test('scoreChange compara con el mes pasado por su nombre', () {
    expect(scoreChange(25, 33, '2026-10', t, kDefaultRegion), (
      text: 'Bajó 8 puntos frente a septiembre',
      direction: -1,
    ));
    expect(scoreChange(61, 60, '2026-01', t, kDefaultRegion), (
      text: 'Subió 1 punto frente a diciembre',
      direction: 1,
    ));
    expect(scoreChange(50, 50, '2026-10', t, kDefaultRegion)?.direction, 0);
    expect(scoreChange(50, null, '2026-10', t, kDefaultRegion), isNull);
  });

  group('buildMonthHighlights', () {
    const names = {'alimentacion': 'Alimentación', 'transporte': 'Transporte'};
    const food = CategoryTotal(category: 'alimentacion', total: 425000, percentage: 55.4);
    PeriodSummary summary(num income, List<CategoryTotal> expenses, [num saved = 0]) => PeriodSummary(
      from: '2026-10-01',
      to: '2026-10-31',
      income: TypeTotals(total: income, byCategory: const []),
      expense: TypeTotals(total: expenses.fold<num>(0, (a, e) => a + e.total), byCategory: expenses),
      savings: saved,
    );
    BudgetStatus budget(num percentage, num consumed, num amount) => BudgetStatus(
      category: 'alimentacion',
      amount: amount,
      consumed: consumed,
      percentage: percentage,
      level: BudgetLevel.none,
    );
    List<MonthHighlight> build(PeriodSummary s, List<BudgetStatus> b) =>
        buildMonthHighlights(s, b, names, t, f);

    test('sin movimientos no muestra nada', () {
      expect(build(summary(0, []), []), isEmpty);
    });

    test('el presupuesto más cerca del límite, el mayor gasto y lo que queda', () {
      final h = build(
        summary(1500000, [food, const CategoryTotal(category: 'transporte', total: 210000, percentage: 27)]),
        [budget(40, 80000, 200000), budget(85, 437000, 500000)],
      );
      expect(h.map((x) => (x.kind, x.tone)), [
        ('budget', Tone.caution),
        ('top', Tone.neutral),
        ('balance', Tone.positive),
      ]);
      expect(h[0].title, 'Alimentación va al 85 %');
      expect(plain(h[0].detail), r'Te quedan $ 63.000');
      expect(h[1].title, 'Tu mayor gasto: Alimentación');
      expect(h[1].detail, contains('el 55 % de tus gastos'));
      expect(plain(h[2].title), r'Te quedan $ 865.000');
    });

    test('lo que queda resta también lo apartado en ahorro', () {
      final [balance] = build(summary(1500000, [], 200000), []);
      expect(plain(balance.title), r'Te quedan $ 1.300.000');
      expect(plain(balance.detail), contains(r'apartaste $ 200.000 para ahorro'));
      expect(build(summary(0, [], 200000), []), isNotEmpty);
    });

    test('se pasó del presupuesto, justo en el límite o va holgado', () {
      final [over, _, balance] = build(summary(100000, [food]), [budget(106, 530000, 500000)]);
      expect((over.tone, over.title), (Tone.negative, 'Te pasaste en Alimentación'));
      expect((balance.tone, balance.title), (Tone.negative, 'Gastaste más de lo que entró'));
      final [limit, ..._] = build(summary(100000, [food]), [budget(100, 300000, 300000)]);
      expect((limit.tone, limit.title), (Tone.caution, 'Ya usaste todo tu presupuesto de Alimentación'));
      final [first, ..._] = build(summary(0, [food]), [budget(40, 80000, 200000)]);
      expect((first.tone, first.title), (Tone.positive, 'Tus presupuestos van bien'));
    });

    test('sin presupuestos ni ingresos: el mayor gasto y lo gastado', () {
      final h = build(summary(0, [food]), []);
      expect(h.map((x) => x.kind), ['top', 'balance']);
      expect(h[1].detail, 'Registra tus ingresos para ver cuánto te queda');
    });
  });

  test('lee GET /analytics y rechaza una respuesta sin mes', () {
    final a = MonthAnalytics.fromJson({
      'month': '2026-11',
      'day': 2,
      'daysInMonth': 30,
      'empty': false,
      'daily': [
        {'day': 1, 'total': 100},
        {'day': 2, 'total': 250.5},
      ],
      'previousScore': 60,
      'projection': {'available': false, 'spent': 250.5, 'projected': 250.5, 'income': 0, 'balance': -250.5},
      'smallExpenses': {'threshold': 20000, 'count': 1, 'total': 100, 'share': 39.9, 'flagged': false},
      'health': {
        'score': 40,
        'level': 'attention',
        'parts': [
          {'key': 'savings', 'points': 12.5, 'value': null},
        ],
      },
    });
    expect(a.daily, [100, 250.5]);
    expect((a.level, a.parts.single.value, a.previousScore), (HealthLevel.attention, null, 60));
    expect(() => MonthAnalytics.fromJson({'day': 1}), throwsA(anything));
  });
}
