import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/region/region.dart';
import '../../home/data/home_models.dart' show BudgetStatus;
import '../../home/domain/home_dates.dart' show monthName;
import '../../period/data/period_models.dart' show PeriodSummary;
import '../data/month_analytics.dart';

// analytics.js y highlights.js de la web: los textos de «Tu mes en números» y de «tu mes hasta hoy».

enum Tone { positive, caution, negative, neutral }

/// formatNumber de la web: a lo sumo un decimal, con la coma del país (17,5).
/// shortcut: sin separador de miles; los datos del puntaje casi nunca llegan a 1.000.
String formatNumber(num value, MoneyFormat f) {
  final rounded = (value * 10).round() / 10;
  return rounded == rounded.truncateToDouble()
      ? '${rounded.truncate()}'
      : rounded.toStringAsFixed(1).replaceAll('.', f.decimal);
}

/// Nombre y tono de cada nivel (LEVELS).
({String label, Tone tone}) levelOf(HealthLevel level, Tr t) => switch (level) {
  HealthLevel.excellent => (label: t('Excelente'), tone: Tone.positive),
  HealthLevel.good => (label: t('Bien'), tone: Tone.positive),
  HealthLevel.attention => (label: t('Atención'), tone: Tone.caution),
  HealthLevel.risk => (label: t('En riesgo'), tone: Tone.negative),
};

/// Tono de una parte del puntaje según sus puntos (de 25).
Tone partTone(num points) => points >= 18
    ? Tone.positive
    : points >= 10
    ? Tone.caution
    : Tone.negative;

/// Frase del ahorro: con gastos mayores a los ingresos dice cuánto los superan, no «-1.482 %».
String savingsDetail(num? rate, Tr t, MoneyFormat f) {
  if (rate == null) return t('Aún no hay ingresos este mes');
  if (rate >= 0) return t('Ahorras el {rate} % de tus ingresos', {'rate': formatNumber(rate, f)});
  final times = 1 - rate / 100; // gastos ÷ ingresos
  if (times >= 2) return t('Gastas {times} veces lo que ingresas', {'times': formatNumber(times, f)});
  return t('Gastas un {formatNumber} % más de lo que ingresas', {'formatNumber': formatNumber(-rate, f)});
}

/// Cómo se calcula cada parte (la misma regla del backend).
Map<String, String> partFormulas(Tr t) => {
  'savings': t(
    '(Ingresos − gastos) ÷ ingresos. Ahorrar el 20 % o más da 25 puntos (regla 50/30/20); 0 % o menos, 0. Sin ingresos todavía, 12,5. Lo que apartas en Ahorro/Inversión no cuenta como gasto.',
  ),
  'budgets': t('Presupuestos del mes que no pasan del 100 %. Todos da 25 puntos; sin presupuestos, 12,5.'),
  'stability': t(
    'Gasto del mes frente al promedio de tus 3 meses anteriores. Igual o menos da 25 puntos; 30 % más, 0. Sin historial, 12,5.',
  ),
  'small_expenses': t(
    'Gastos de \$ 20.000 o menos, como parte de tu gasto. 5 % o menos da 25 puntos; 20 % o más, 0.',
  ),
};

/// La acción que más sube el puntaje. [to] es la ruta a la que lleva su enlace.
typedef NextAction = ({String title, String detail, int gain, String? to, String? cta});

const _order = ['savings', 'small_expenses', 'budgets', 'stability'];

/// nextAction: la parte con menos puntos (bajo 20; la estabilidad sin historial no cuenta) dice qué
/// hacer, cuántos puntos se pueden ganar y a dónde ir. null si todas van bien.
NextAction? nextAction(MonthAnalytics a, Tr t, MoneyFormat f) {
  final weak =
      [
        for (final p in a.parts)
          if (p.points < 20 && !(p.key == 'stability' && p.value == null)) p,
      ]..sort((x, y) {
        final byPoints = x.points.compareTo(y.points);
        return byPoints != 0 ? byPoints : _order.indexOf(x.key).compareTo(_order.indexOf(y.key));
      });
  if (weak.isEmpty) return null;
  final weakest = weak.first;
  final gain = (25 - weakest.points).round();
  final p = a.projection;
  final projected = p.available ? p.projected : p.spent;

  switch (weakest.key) {
    case 'savings':
      // Ingresos muy por debajo del gasto: lo más probable es que falte registrarlos.
      if (p.income < projected * 0.25) {
        return (
          title: t('Registra tus ingresos del mes'),
          detail: t(
            'Llevas {income} en ingresos frente a {projected} de gasto. Si ya te pagaron, regístralo: el ahorro cuenta con lo que ingresas.',
            {'income': f.money(p.income), 'projected': f.money(projected)},
          ),
          gain: gain,
          to: Routes.recordIncome,
          cta: t('Registrar ingreso'),
        );
      }
      if (p.balance < 0) {
        final perDay = (-p.balance / (a.daysInMonth - a.day + 1)).ceil();
        return (
          title: t('Baja el ritmo de gasto'),
          detail: t(
            'Al ritmo actual te faltarían {formatMoney}. Gastar {perDay} menos por día te deja en cero.',
            {'formatMoney': f.money(-p.balance), 'perDay': f.money(perDay)},
          ),
          gain: gain,
          to: null,
          cta: null,
        );
      }
      return (
        title: t('Aparta un poco más'),
        detail: t('Ahorrar el 20 % de tus ingresos ({formatMoney}) te da los 25 puntos.', {
          'formatMoney': f.money(p.income * 0.2),
        }),
        gain: gain,
        to: null,
        cta: null,
      );
    case 'small_expenses':
      return (
        title: t('Recorta los gastos hormiga'),
        detail: t('Si bajas a la mitad tus gastos de {threshold} o menos, ahorras {formatMoney} este mes.', {
          'threshold': f.money(a.smallExpenses.threshold),
          'formatMoney': f.money((a.smallExpenses.total / 2).round()),
        }),
        gain: gain,
        to: null,
        cta: null,
      );
    case 'budgets':
      return weakest.value == null
          ? (
              title: t('Crea tu primer presupuesto'),
              detail: t('Ponle un límite a tu mayor gasto: Rinde te avisa al llegar al 80 % y al pasarte.'),
              gain: gain,
              to: Routes.budgets,
              cta: t('Crear presupuesto'),
            )
          : (
              title: t('Revisa tus presupuestos'),
              detail: t(
                'Algunos ya se pasaron del límite. Ajusta el monto o frena esos gastos lo que queda del mes.',
              ),
              gain: gain,
              to: Routes.budgets,
              cta: t('Ver presupuestos'),
            );
    default:
      return (
        title: t('Vuelve a tu ritmo normal'),
        detail: t('Este mes gastas un {value} % más que tu promedio.', {
          'value': formatNumber(weakest.value ?? 0, f),
        }),
        gain: gain,
        to: null,
        cta: null,
      );
  }
}

/// Nombre de cada parte y frase con su dato (describePart).
({String label, String detail}) describePart(HealthPart part, Tr t, MoneyFormat f) {
  final value = part.value;
  return switch (part.key) {
    'savings' => (label: t('Ahorro'), detail: savingsDetail(value, t, f)),
    'budgets' => (
      label: t('Presupuestos'),
      detail: value == null
          ? t('Crea presupuestos para sumar aquí')
          : t('{value} sin pasarse del límite', {'value': value.round()}),
    ),
    'stability' => (
      label: t('Estabilidad'),
      detail: value == null
          ? t('Falta historial de meses anteriores')
          : value <= 0
          ? t('Gastas {formatNumber} % menos que tu promedio', {'formatNumber': formatNumber(value.abs(), f)})
          : t('Gastas {value} % más que tu promedio', {'value': formatNumber(value, f)}),
    ),
    _ => (
      label: t('Gastos hormiga'),
      detail: t('{value} % de tu gasto', {'value': formatNumber(value ?? 0, f)}),
    ),
  };
}

/// Frase de la proyección de fin de mes.
String projectionMessage(AnalyticsProjection p, Tr t, MoneyFormat f) {
  if (!p.available) return t('Desde el día 3 del mes te mostramos cuánto gastarás al cierre.');
  final projected = f.money(p.projected);
  if (p.income == 0) {
    return t('Al ritmo actual cerrarás el mes con {projected} en gastos.', {'projected': projected});
  }
  if (p.balance >= 0) {
    return t(
      'Al ritmo actual cerrarás el mes con {projected} en gastos: con lo que ha entrado, te sobrarían {balance}.',
      {'projected': projected, 'balance': f.money(p.balance)},
    );
  }
  return t(
    'Al ritmo actual cerrarás el mes con {projected} en gastos: con lo que ha entrado, te faltarían {formatMoney}.',
    {'projected': projected, 'formatMoney': f.money(-p.balance)},
  );
}

/// Largo de la barra de cada gasto hormiga: contra el mayor total (el servidor ordena por frecuencia).
List<double> smallExpenseBars(List<({String description, int count, num total})> top) {
  final max = top.fold<num>(0, (m, i) => i.total > m ? i.total : m);
  return [for (final i in top) max <= 0 ? 0.0 : (i.total / max).toDouble()];
}

/// Frase de los gastos hormiga.
String smallExpensesMessage(SmallExpenses s, Tr t, MoneyFormat f) {
  final limit = f.money(s.threshold);
  if (s.count == 0) return t('Este mes no tienes gastos de {limit} o menos.', {'limit': limit});
  if (!s.flagged) {
    return t('Solo {count} {v2} de {limit} o menos: vas bien.', {
      'count': s.count,
      'v2': s.count == 1 ? t('gasto') : t('gastos'),
      'limit': limit,
    });
  }
  return t(
    '{count} gastos de {limit} o menos suman {total} ({share} % de tu gasto). A este ritmo serían {yearly} en un año.',
    {
      'count': s.count,
      'limit': limit,
      'total': f.money(s.total),
      'share': formatNumber(s.share, f),
      'yearly': f.money(s.yearly),
    },
  );
}

/// Un punto por día: lo gastado hasta hoy ([real]) y la proyección en línea recta de hoy a fin de mes.
/// Hoy lleva los dos para que las líneas se unan.
List<({int day, num? real, num? projection})> paceSeries(MonthAnalytics a) {
  final today = a.daily.isEmpty ? 0 : a.daily.last;
  final p = a.projection;
  return [
    for (var d = 1; d <= a.daysInMonth; d++)
      (
        day: d,
        real: d <= a.day ? (d <= a.daily.length ? a.daily[d - 1] : today) : null,
        projection: p.available && d >= a.day
            ? (today +
                      (p.projected - today) *
                          (a.daysInMonth == a.day ? 1 : (d - a.day) / (a.daysInMonth - a.day)))
                  .round()
            : null,
      ),
  ];
}

/// El cambio del puntaje frente al mes pasado; null sin mes pasado.
({String text, int direction})? scoreChange(int score, int? previous, String month, Tr t, Region region) {
  if (previous == null) return null;
  final m = int.parse(month.substring(5, 7));
  final previousName = monthName(m == 1 ? 12 : m - 1, region);
  final diff = score - previous;
  if (diff == 0) {
    return (text: t('Igual que en {previousName}', {'previousName': previousName}), direction: 0);
  }
  return (
    text: t('{v1} {diff} {points} frente a {previousName}', {
      'v1': diff > 0 ? t('Subió') : t('Bajó'),
      'diff': diff.abs(),
      'points': diff.abs() == 1 ? t('punto') : t('puntos'),
      'previousName': previousName,
    }),
    direction: diff.sign,
  );
}

/// Un dato de «tu mes hasta hoy». [kind]: budget, top o balance (define el ícono).
typedef MonthHighlight = ({String kind, Tone tone, String title, String detail});

/// buildMonthHighlights: mientras no hay una semana de historial, el presupuesto más cerca del
/// límite, el mayor gasto y el balance (que también resta lo apartado). Sin movimientos, vacío.
List<MonthHighlight> buildMonthHighlights(
  PeriodSummary summary,
  List<BudgetStatus> budgets,
  Map<String, String> names,
  Tr t,
  MoneyFormat f,
) {
  final income = summary.income.total, expense = summary.expense.total, saved = summary.savings;
  final left = summary.balance;
  if (income == 0 && expense == 0 && saved == 0) return const [];
  String name(String? key) => key == null ? t('Sin clasificar') : names[key] ?? key;
  final out = <MonthHighlight>[];

  if (budgets.isNotEmpty) {
    final b = budgets.reduce((x, y) => y.percentage > x.percentage ? y : x);
    final category = name(b.category);
    final percent = '${b.percentage.round()} %';
    final used = t('Llevas {consumed} de {amount}', {
      'consumed': f.money(b.consumed),
      'amount': f.money(b.amount),
    });
    if (b.percentage == 100) {
      out.add((
        kind: 'budget',
        tone: Tone.caution,
        title: t('Ya usaste todo tu presupuesto de {category}', {'category': category}),
        detail: used,
      ));
    } else if (b.percentage > 100) {
      out.add((
        kind: 'budget',
        tone: Tone.negative,
        title: t('Te pasaste en {category}', {'category': category}),
        detail: used,
      ));
    } else if (b.percentage >= 80) {
      out.add((
        kind: 'budget',
        tone: Tone.caution,
        // TEXTO NUEVO: la web lo arma sin traducir.
        title: t('{category} va al {percent}', {'category': category, 'percent': percent}),
        detail: t('Te quedan {formatMoney}', {'formatMoney': f.money(b.amount - b.consumed)}),
      ));
    } else {
      out.add((
        kind: 'budget',
        tone: Tone.positive,
        title: t('Tus presupuestos van bien'),
        detail: t('El más alto, {category}, va al {percent}', {'category': category, 'percent': percent}),
      ));
    }
  }

  if (summary.expense.byCategory.isNotEmpty) {
    final top = summary.expense.byCategory.first;
    out.add((
      kind: 'top',
      tone: Tone.neutral,
      title: t('Tu mayor gasto: {category}', {'category': name(top.category)}),
      detail: t('{total}, el {percentage} % de tus gastos', {
        'total': f.money(top.total),
        'percentage': top.percentage.round(),
      }),
    ));
  }

  if (income == 0) {
    out.add((
      kind: 'balance',
      tone: Tone.neutral,
      title: t('Llevas {expense} en gastos', {'expense': f.money(expense)}),
      detail: t('Registra tus ingresos para ver cuánto te queda'),
    ));
  } else if (left >= 0) {
    out.add((
      kind: 'balance',
      tone: Tone.positive,
      title: t('Te quedan {left}', {'left': f.money(left)}),
      detail: saved > 0
          ? t('Entraron {income}, gastaste {expense} y apartaste {saved} para ahorro', {
              'income': f.money(income),
              'expense': f.money(expense),
              'saved': f.money(saved),
            })
          : t('Entraron {income} y gastaste {expense}', {
              'income': f.money(income),
              'expense': f.money(expense),
            }),
    ));
  } else {
    out.add((
      kind: 'balance',
      tone: Tone.negative,
      title: saved > 0
          ? t('Entre gastos y ahorro salió más de lo que entró')
          : t('Gastaste más de lo que entró'),
      detail: t('{formatMoney} por encima de tus ingresos', {'formatMoney': f.money(-left)}),
    ));
  }
  return out;
}
