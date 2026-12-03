import 'dart:math' as math;

import '../../../core/i18n/tr.dart';
import '../../../core/region/region.dart';
import '../../home/data/home_models.dart' show readMoney;
import '../../home/domain/home_dates.dart';
import '../../home/domain/runway.dart';
import '../../debts/data/debt_models.dart' show DebtFrequency;
import '../../debts/domain/debt_schedule.dart' show addPeriods;
import '../data/money_models.dart';

/// Reglas puras de los pagos fijos de Mi plata (MiPlataMobile.jsx). Solo presentan lo que llegó: qué
/// pago está pendiente o pagado lo decide el servidor.

/// Fechas AAAA-MM-DD en que se cobra [c] entre [from] y [to] (incluidas), en orden. Espejo EXACTO de
/// `commitmentOccurrences` de money-plan.service.js:
/// - cada mes: su día (un 31 cae el último día de los meses cortos); una vez al año, solo en su mes;
/// - dos veces al mes: los dos días (si ese mes caen el mismo, uno solo);
/// - cada semana y cada 15 días: [Commitment.startDate] + 7·k o 15·k días, nada antes;
/// - una sola vez: solo [Commitment.startDate].
/// Una frecuencia desconocida se cuenta por su día del mes, como hace el servidor.
List<String> commitmentOccurrences(Commitment c, String from, String to) {
  if (from.compareTo(to) > 0) return const [];
  final dates = <String>{};
  final start = c.startDate;
  switch (c.cadence) {
    case CommitmentFrequency.once:
      if (start != null) dates.add(start);
    case CommitmentFrequency.weekly || CommitmentFrequency.biweekly:
      if (start != null) {
        final weekly = c.cadence == CommitmentFrequency.weekly;
        final step = weekly ? 7 : 15;
        final frequency = weekly ? DebtFrequency.weekly : DebtFrequency.biweekly;
        // Salta directo cerca de `from`: uno viejo no recorre años periodo por periodo.
        var k = math.max(0, _daysBetween(start, from) ~/ step);
        for (
          var d = addPeriods(start, frequency, k);
          d.compareTo(to) <= 0;
          d = addPeriods(start, frequency, ++k)
        ) {
          dates.add(d);
        }
      }
    default:
      final days = [c.dayOfMonth, if (c.cadence == CommitmentFrequency.twiceMonthly) ?c.secondDay];
      var y = int.parse(from.substring(0, 4)), m = int.parse(from.substring(5, 7));
      final last = to.substring(0, 7);
      for (; isoMonth(DateTime(y, m)).compareTo(last) <= 0; m++) {
        final month = DateTime(y, m);
        if (c.cadence == CommitmentFrequency.yearly && month.month != c.month) continue;
        final lastDay = DateTime(month.year, month.month + 1, 0).day;
        for (final day in days) {
          if (day > 0) dates.add(isoDay(DateTime(month.year, month.month, math.min(day, lastDay))));
        }
      }
  }
  return [
    for (final d in dates)
      if (d.compareTo(from) >= 0 && d.compareTo(to) <= 0) d,
  ]..sort();
}

int _daysBetween(String a, String b) =>
    DateTime.utc(int.parse(b.substring(0, 4)), int.parse(b.substring(5, 7)), int.parse(b.substring(8, 10)))
        .difference(
          DateTime.utc(
            int.parse(a.substring(0, 4)),
            int.parse(a.substring(5, 7)),
            int.parse(a.substring(8, 10)),
          ),
        )
        .inDays;

/// Veces al mes que se paga, en promedio (PER_MONTH del servidor).
const _perMonth = {
  CommitmentFrequency.weekly: 52 / 12,
  CommitmentFrequency.biweekly: 365 / 15 / 12,
  CommitmentFrequency.twiceMonthly: 2,
  CommitmentFrequency.monthly: 1,
  CommitmentFrequency.yearly: 1 / 12,
  CommitmentFrequency.once: 0,
};

/// Lo que [c] pesa en un mes normal (`monthlyAmount` del servidor): uno semanal, 52 pagos ÷ 12; uno
/// anual, la doceava parte; uno de una sola vez, nada. Sin redondear.
num monthlyAmount(Commitment c) => c.amount * (_perMonth[c.cadence] ?? 1);

/// Un cobro de un pago fijo: el pago y su fecha AAAA-MM-DD.
typedef Occurrence = ({Commitment commitment, String date});

/// Los cobros del mes de [today], uno por fecha (uno semanal sale 4 o 5 veces), por fecha y, a igual
/// fecha, en el orden del servidor.
List<Occurrence> commitmentsOfMonth(List<Commitment> all, DateTime today) {
  final from = isoDay(DateTime(today.year, today.month));
  final to = isoDay(DateTime(today.year, today.month + 1, 0));
  final list =
      [
        for (final (i, c) in all.indexed)
          for (final date in commitmentOccurrences(c, from, to)) (i, (commitment: c, date: date)),
      ]..sort((a, b) {
        final byDate = a.$2.date.compareTo(b.$2.date);
        return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
      });
  return [for (final (_, o) in list) o];
}

/// El primer cobro del mes que, a este ritmo, ya no alcanza a cubrirse: vence después del día en que
/// se acaba la plata (`firstUncovered` de la web). null si la plata llega a fin de mes, si no hay
/// ritmo o si no hay cobros después de ese día. A igual día gana el primero del servidor.
Occurrence? firstUncovered(List<Commitment> commitments, Runway? r, DateTime today) {
  if (r == null || r.lasts) return null;
  final sameMonth = r.until.year == today.year && r.until.month == today.month;
  final limit = sameMonth ? r.until.day : 0;
  for (final o in commitmentsOfMonth(commitments, today)) {
    final day = int.parse(o.date.substring(8));
    if (day > today.day && day > limit) return o;
  }
  return null;
}

/// La etiqueta de cada frecuencia en los formularios.
String commitmentFrequencyLabel(Tr t, CommitmentFrequency f) => switch (f) {
  CommitmentFrequency.monthly => t('Cada mes'),
  CommitmentFrequency.twiceMonthly => t('Dos veces al mes'),
  CommitmentFrequency.biweekly => t('Cada 15 días'),
  CommitmentFrequency.weekly => t('Cada semana'),
  CommitmentFrequency.yearly => t('Una vez al año'),
  CommitmentFrequency.once => t('Una sola vez'),
};

const _everyWeekday = [
  'cada lunes',
  'cada martes',
  'cada miércoles',
  'cada jueves',
  'cada viernes',
  'cada sábado',
  'cada domingo', //
];

/// Cuándo se cobra, en pocas palabras (commitmentWhen de lib/moneyProfile.js): «día 20», «días 15 y
/// 30», «cada viernes», «cada 15 días · próximo 12 de diciembre», «el 24 de diciembre», «cada año, el 5
/// de marzo». Los meses, en el idioma de la app. [today] da el «próximo» de los de cada 15 días.
String commitmentWhen(Commitment c, Tr t, Region region, {DateTime? today}) {
  final start = c.startDate;
  switch (c.cadence) {
    case CommitmentFrequency.yearly when c.month != null:
      return t('cada año, el {dayOfMonth} de {v2}', {
        'dayOfMonth': c.dayOfMonth,
        'v2': monthName(c.month!, region),
      });
    case CommitmentFrequency.twiceMonthly when c.secondDay != null:
      return t('días {dayOfMonth} y {secondDay}', {'dayOfMonth': c.dayOfMonth, 'secondDay': c.secondDay!});
    case CommitmentFrequency.weekly when start != null:
      return t(_everyWeekday[DateTime.parse(start).weekday - 1]);
    case CommitmentFrequency.biweekly when start != null:
      final from = today == null || start.compareTo(isoDay(today)) > 0 ? start : isoDay(today);
      final next = commitmentOccurrences(c, from, addPeriods(from, DebtFrequency.biweekly, 1)).first;
      return t('cada 15 días · próximo {date}', {'date': dayAndMonth(next, region)});
    case CommitmentFrequency.once when start != null:
      return t('el {date}', {'date': dayAndMonth(start, region)});
    default:
      return t('día {dayOfMonth}', {'dayOfMonth': c.dayOfMonth});
  }
}

/// «Falta por pagar» (pendiente y atrasado) y «Ya pagaste» (paymentTotals de MoneyPayments.jsx).
/// Excepción a «no se suman importes en el cliente» (pregunta 5 del plan): el servidor no los da solo
/// de los pagos fijos (`totals` del calendario suma también tarjetas, vacas y cuentas). Se suma en
/// centavos enteros, sin residuos de coma flotante. Solo llegan pagos fijos ([CalendarPayment]).
({num pending, num paid}) paymentTotals(List<CalendarPayment> payments) {
  var pending = 0;
  var paid = 0;
  for (final p in payments) {
    final cents = (p.amount * 100).round();
    if (p.paid) {
      paid += cents;
    } else {
      pending += cents;
    }
  }
  return (pending: readMoney(pending / 100)!, paid: readMoney(paid / 100)!);
}

/// ¿Se ofrece «Ya lo pagué»? Solo para lo del mes en curso: el gasto se anota hoy y solo da por pagado
/// un cobro de este mes. El del mes siguiente (que el plan trae con fecha fija) seguiría pendiente y se
/// restaría dos veces (estudio react-pagos-saldo §11.1).
bool payableNow(String date, DateTime today) => date.startsWith(isoMonth(today));

/// Clave de un aviso cerrado (paymentKey de la web): lleva la fecha, así el del mes siguiente vuelve a
/// avisar.
String dismissKey(String id, String date) => '$id-$date';
