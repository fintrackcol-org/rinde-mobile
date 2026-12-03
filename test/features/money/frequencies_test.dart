// Pagos fijos con frecuencia (3-dic-2026): las ocurrencias son espejo de commitmentOccurrences del
// servidor (money-plan.service.js) y de ellas salen el mes, el aviso «Ojo con el…», el colchón y los
// textos. Funciones puras.
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/features/home/domain/runway.dart';
import 'package:rinde_mobile/features/money/application/money_writer.dart';
import 'package:rinde_mobile/features/money/data/money_models.dart';
import 'package:rinde_mobile/features/money/domain/commitment_rules.dart';
import 'package:rinde_mobile/features/onboarding/domain/commitments.dart';
import 'package:rinde_mobile/features/vacas/domain/vaca_rules.dart';

Commitment _c(
  String frequency, {
  int day = 1,
  int? month,
  String? start,
  int? second,
  num amount = 100000,
  String name = 'Pago',
}) => Commitment(
  id: name,
  name: name,
  amount: amount,
  dayOfMonth: day,
  frequency: frequency,
  month: month,
  startDate: start,
  secondDay: second,
);

void main() {
  const es = Tr('es', {});

  group('commitmentOccurrences', () {
    test('cada mes: el 31 cae el último día; febrero normal y bisiesto (2028)', () {
      final c = _c('monthly', day: 31);
      expect(commitmentOccurrences(c, '2026-01-01', '2026-04-30'), [
        '2026-01-31',
        '2026-02-28',
        '2026-03-31',
        '2026-04-30',
      ]);
      expect(commitmentOccurrences(c, '2028-02-01', '2028-02-29'), ['2028-02-29']);
    });

    test('dos veces al mes: 15 y 30; en febrero el 30 cae el 28 (o el 29 en 2028)', () {
      final c = _c('twice_monthly', day: 15, second: 30);
      expect(commitmentOccurrences(c, '2026-02-01', '2026-03-31'), [
        '2026-02-15',
        '2026-02-28',
        '2026-03-15',
        '2026-03-30',
      ]);
      expect(commitmentOccurrences(c, '2028-02-01', '2028-02-29'), ['2028-02-15', '2028-02-29']);
      // 30 y 31 caen el mismo día en febrero: uno solo.
      expect(commitmentOccurrences(_c('twice_monthly', day: 30, second: 31), '2026-02-01', '2026-02-28'), [
        '2026-02-28',
      ]);
    });

    test('cada 15 días: startDate + 15·k días corridos, cruzando el año; nada antes de startDate', () {
      final c = _c('biweekly', day: 20, start: '2026-12-20');
      expect(commitmentOccurrences(c, '2026-12-01', '2027-01-31'), [
        '2026-12-20',
        '2027-01-04',
        '2027-01-19',
      ]);
      // Lejos de startDate, salta directo sin perder la cuenta (20-dic + 15·24 = 15-dic-2027).
      expect(commitmentOccurrences(c, '2027-12-01', '2027-12-31'), ['2027-12-15', '2027-12-30']);
    });

    test('cada semana: startDate + 7·k; un mes trae 4 o 5', () {
      final c = _c('weekly', day: 4, start: '2026-12-04');
      expect(commitmentOccurrences(c, '2026-12-01', '2026-12-31'), [
        '2026-12-04',
        '2026-12-11',
        '2026-12-18',
        '2026-12-25',
      ]);
      expect(commitmentOccurrences(c, '2027-01-01', '2027-01-31').length, 5);
      expect(commitmentOccurrences(c, '2026-11-01', '2026-11-30'), isEmpty);
    });

    test('una sola vez y una vez al año', () {
      final once = _c('once', day: 24, start: '2026-12-24');
      expect(commitmentOccurrences(once, '2026-12-01', '2026-12-31'), ['2026-12-24']);
      expect(commitmentOccurrences(once, '2027-12-01', '2027-12-31'), isEmpty);
      final yearly = _c('yearly', day: 29, month: 2);
      expect(commitmentOccurrences(yearly, '2026-01-01', '2028-12-31'), [
        '2026-02-28',
        '2027-02-28',
        '2028-02-29',
      ]);
    });

    test('una frecuencia desconocida se cuenta por su día, como el servidor', () {
      expect(commitmentOccurrences(_c('every_full_moon', day: 10), '2026-12-01', '2026-12-31'), [
        '2026-12-10',
      ]);
    });
  });

  test('monthlyAmount: los mismos factores del servidor; monthlyFixed los suma y redondea', () {
    expect(monthlyAmount(_c('weekly', start: '2026-12-04', amount: 12000)), 52000);
    expect(monthlyAmount(_c('biweekly', start: '2026-12-04', amount: 36000)), closeTo(73000, 0.001));
    expect(monthlyAmount(_c('twice_monthly', second: 15, amount: 50000)), 100000);
    expect(monthlyAmount(_c('yearly', month: 3, amount: 120000)), 10000);
    expect(monthlyAmount(_c('once', start: '2026-12-24', amount: 500000)), 0);
    expect(
      monthlyFixed([
        _c('monthly', amount: 800000),
        _c('weekly', start: '2026-12-04', amount: 12000),
        _c('once', start: '2026-12-24', amount: 500000),
      ]),
      852000,
    );
  });

  test('commitmentsOfMonth da una fila por cobro y firstUncovered mira la fecha del cobro', () {
    final today = DateTime(2026, 12, 3);
    final gym = _c('weekly', start: '2026-12-04', name: 'Gimnasio', day: 4);
    final rent = _c('monthly', day: 5, name: 'Arriendo');
    final rows = commitmentsOfMonth([rent, gym], today);
    expect(
      [for (final r in rows) '${r.date} ${r.commitment.name}'],
      [
        '2026-12-04 Gimnasio',
        '2026-12-05 Arriendo',
        '2026-12-11 Gimnasio',
        '2026-12-18 Gimnasio',
        '2026-12-25 Gimnasio',
      ],
    );
    final until = Runway(days: 7, until: DateTime(2026, 12, 10), coverage: 0.5, lasts: false, pace: 1000);
    expect(firstUncovered([rent, gym], until, today)?.date, '2026-12-11');
  });

  test('commitmentWhen: un texto claro por frecuencia', () {
    final today = DateTime(2026, 12, 3);
    expect(commitmentWhen(_c('monthly', day: 20), es, kDefaultRegion), 'día 20');
    expect(commitmentWhen(_c('twice_monthly', day: 15, second: 30), es, kDefaultRegion), 'días 15 y 30');
    expect(commitmentWhen(_c('weekly', start: '2026-12-04'), es, kDefaultRegion), 'cada viernes');
    expect(
      commitmentWhen(_c('biweekly', start: '2026-11-20'), es, kDefaultRegion, today: today),
      'cada 15 días · próximo 5 de diciembre',
    );
    expect(commitmentWhen(_c('once', start: '2026-12-24'), es, kDefaultRegion), 'el 24 de diciembre');
    expect(commitmentWhen(_c('yearly', day: 5, month: 3), es, kDefaultRegion), 'cada año, el 5 de marzo');
  });

  group('Commitment.tryParse', () {
    test('lee startDate y secondDay; una frecuencia desconocida se conserva tal cual', () {
      final c = Commitment.tryParse({
        'id': 'x',
        'name': 'Gimnasio',
        'amount': 12000,
        'dayOfMonth': 4,
        'frequency': 'weekly',
        'startDate': '2026-12-04',
        'secondDay': null,
      })!;
      expect(c.cadence, CommitmentFrequency.weekly);
      expect(c.startDate, '2026-12-04');
      final unknown = Commitment.tryParse({
        'id': 'y',
        'name': 'Luna',
        'amount': 1,
        'dayOfMonth': 9,
        'frequency': 'every_full_moon',
      })!;
      expect(unknown.cadence, isNull);
      expect(unknown.frequency, 'every_full_moon');
      // Al editarlo sin tocar la frecuencia, el cuerpo la manda igual (no la vuelve mensual).
      final read = readCommitment(
        CommitmentItem(key: 'k', name: 'Luna', amount: '1', dayOfMonth: '9', frequency: unknown.frequency),
      );
      expect(read.data!['frequency'], 'every_full_moon');
    });
  });

  group('readCommitment por frecuencia', () {
    ({Map<String, dynamic>? data, CommitmentProblem? problem}) read(
      String frequency, {
      String day = '',
      String second = '',
      String? start,
    }) => readCommitment(
      CommitmentItem(
        key: 'k',
        name: 'Pago',
        amount: '1000',
        dayOfMonth: day,
        frequency: frequency,
        startDate: start,
        secondDay: second,
      ),
    );

    test('dos veces al mes: pide el segundo día y que sean distintos', () {
      expect(
        read('twice_monthly', day: '15').problem?.message,
        'Escribe el segundo día (entre 1 y 31) de {cleanName}.',
      );
      expect(
        read('twice_monthly', day: '15', second: '15').problem?.message,
        'Los dos días de {cleanName} tienen que ser distintos.',
      );
      expect(read('twice_monthly', day: '15', second: '30').data, {
        'name': 'Pago',
        'amount': 1000,
        'dayOfMonth': 15,
        'kind': 'fixed',
        'frequency': 'twice_monthly',
        'month': null,
        'startDate': null,
        'secondDay': 30,
      });
    });

    test('las de fecha piden una fecha real y el día sale de ella', () {
      expect(read('weekly').problem?.message, 'Elige cuándo es el próximo pago de {cleanName}.');
      expect(read('once', start: '2026-02-31').problem?.message, 'Elige qué día pagas {cleanName}.');
      final ok = read('biweekly', day: '3', second: '9', start: '2026-12-20').data!;
      expect(ok['dayOfMonth'], 20);
      expect(ok['startDate'], '2026-12-20');
      expect(ok['secondDay'], isNull);
    });
  });

  test('sameCommitment compara fecha y segundo día', () {
    final c = _c('weekly', day: 4, start: '2026-12-04');
    expect(sameCommitment(c, commitmentBody(c)), isTrue);
    expect(sameCommitment(c, {...commitmentBody(c), 'startDate': '2026-12-11'}), isFalse);
    final twice = _c('twice_monthly', day: 15, second: 30);
    expect(sameCommitment(twice, {...commitmentBody(twice), 'secondDay': 31}), isFalse);
  });
}
