/// Cuotas y avance de una cuenta con abonos: copia de `lib/debtSchedule.js` de Rinde Web, que a su vez
/// copia `backend/src/services/debt-schedule.js`. SOLO sirve para la vista previa del formulario y para
/// la demostración: los importes que se muestran de una cuenta real son siempre los del servidor.
library;

import 'dart:math' as math;

import '../../home/domain/home_dates.dart' show isoDay;
import '../data/debt_models.dart';

num _cents(num n) {
  final cents = (n * 100).round();
  return cents % 100 == 0 ? cents ~/ 100 : cents / 100;
}

/// Suma [k] periodos a una fecha AAAA-MM-DD. Quincenal son 15 días, como se paga en Colombia; mensual
/// es el mismo día del mes que toca, o el último si ese mes es más corto (31 de enero → 28 de febrero).
String addPeriods(String date, DebtFrequency frequency, int k) {
  final [y, m, d] = [for (final part in date.split('-')) int.parse(part)];
  if (frequency == DebtFrequency.monthly) {
    final target = DateTime.utc(y, m + k);
    final last = DateTime.utc(target.year, target.month + 1, 0).day;
    return isoDay(DateTime.utc(target.year, target.month, math.min(d, last)));
  }
  final days = frequency == DebtFrequency.weekly ? 7 : 15;
  return isoDay(DateTime.utc(y, m, d + days * k));
}

/// Monedas que se pagan sin centavos: las de 0 decimales en ISO 4217 y el peso colombiano
/// (WHOLE_UNITS de debt-schedule.js).
const _wholeUnits = {'COP', 'CLP', 'PYG', 'JPY', 'KRW', 'VND', 'XAF'};

/// Las cuotas: el monto se reparte en partes iguales truncadas a centavos (a unidades en COP y las
/// monedas sin centavos, si alcanza) y la última absorbe la diferencia.
List<Installment> schedule({
  required num amount,
  required int installments,
  required DebtFrequency frequency,
  required String firstDueDate,
  String? currency,
}) {
  // Si el monto no alcanza para una unidad por cuota (300 pesos en 360), se reparte con centavos.
  final per = _wholeUnits.contains(currency) && amount >= installments ? 1 : 100;
  // En unidades enteras, como el servidor (B20-2b): 414 / 360 * 100 da 114,999… y truncarlo dejaba 1,14.
  final each = ((amount * per).round() / installments).floor() / per;
  return [
    for (var i = 0; i < installments; i++)
      Installment(
        number: i + 1,
        date: addPeriods(firstDueDate, frequency, i),
        amount: i == installments - 1 ? _cents(amount - each * (installments - 1)) : _cents(each),
      ),
  ];
}

/// Cuánto se pagó, cuánto falta y cuál es la próxima cuota. Los abonos cubren primero la cuota 1,
/// luego la 2…; uno parcial deja la cuota «en curso» con lo que le falta (tolerancia de 0,004).
({num paid, num pending, int paidInstallments, Installment? next}) progress({
  required num amount,
  required num paid,
  int? installments,
  DebtFrequency? frequency,
  String? firstDueDate,
  String? dueDate,
  String? currency,
}) {
  final total = _cents(paid);
  final pending = math.max<num>(0, _cents(amount - total));
  if (installments == null || frequency == null || firstDueDate == null) {
    return (
      paid: total,
      pending: pending,
      paidInstallments: 0,
      next: pending > 0 && dueDate != null ? Installment(number: 1, date: dueDate, amount: pending) : null,
    );
  }
  var left = total;
  var paidInstallments = 0;
  Installment? next;
  for (final cuota in schedule(
    amount: amount,
    installments: installments,
    frequency: frequency,
    firstDueDate: firstDueDate,
    currency: currency,
  )) {
    if (left >= cuota.amount - 0.004) {
      left = _cents(left - cuota.amount);
      paidInstallments += 1;
      continue;
    }
    next = Installment(number: cuota.number, date: cuota.date, amount: _cents(cuota.amount - left));
    break;
  }
  return (paid: total, pending: pending, paidInstallments: paidInstallments, next: next);
}

/// Lo que falta pagar, cuota por cuota (`remaining` del servidor): la próxima con lo que le falta y las
/// siguientes completas. A fecha fija es una sola, lo pendiente en la fecha límite; sin fecha, nada.
List<Installment> remaining({
  required num amount,
  required num paid,
  int? installments,
  DebtFrequency? frequency,
  String? firstDueDate,
  String? dueDate,
  String? currency,
}) {
  final next = progress(
    amount: amount,
    paid: paid,
    installments: installments,
    frequency: frequency,
    firstDueDate: firstDueDate,
    dueDate: dueDate,
    currency: currency,
  ).next;
  if (next == null) return const [];
  if (installments == null || frequency == null || firstDueDate == null) return [next];
  return [
    next,
    ...schedule(
      amount: amount,
      installments: installments,
      frequency: frequency,
      firstDueDate: firstDueDate,
      currency: currency,
    ).skip(next.number),
  ];
}
