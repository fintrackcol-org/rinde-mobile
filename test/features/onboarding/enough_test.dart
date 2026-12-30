import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_draft.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_flow.dart';

/// B02-3 · «¿Te suele alcanzar…?» (P01B) y el orden de la bienvenida según el objetivo.
void main() {
  const enough = OnboardingSteps.enough;
  const income = OnboardingSteps.income;
  const balance = OnboardingSteps.balance;
  const payments = OnboardingSteps.payments;
  const guest = OnboardingMode.guest;

  OnboardingDraft read(Map<String, Object?> extra) => OnboardingDraft.fromJson({
    'v': 2,
    'position': 'pagos',
    'country': 'CO',
    'language': 'es',
    ...extra,
  }, suggestedCountry: 'CO');

  group('orden según el objetivo (contrato B04-1 §2.5)', () {
    test('cuotas, llegar y sin objetivo: primero los pagos', () {
      for (final goal in ['deudas', 'llegar', null]) {
        expect(OnboardingSteps.order(guest, goal), [enough, payments, income, balance], reason: '$goal');
      }
    });

    test('ahorro y gastos: primero el ingreso y el saldo', () {
      for (final goal in ['ahorro', 'gastos']) {
        expect(OnboardingSteps.order(guest, goal), [enough, income, balance, payments], reason: goal);
      }
    });

    test('cuenta nueva: País y recorrido van antes; solo las preguntas queda como estaba', () {
      expect(OnboardingSteps.order(OnboardingMode.full, 'ahorro'), [
        1, 2, 3, 4, 5, 6, enough, income, balance, payments, //
      ]);
      expect(OnboardingSteps.order(OnboardingMode.questions, 'deudas'), [income, balance, payments]);
    });
  });

  group('borrador', () {
    test('guarda el nombre del paso y lo lee; una posición entera de antes cae en su paso', () {
      for (final (step, name) in [
        (enough, 'alcanza'),
        (income, 'ingresos'),
        (balance, 'saldo'),
        (3, 'gira2'),
      ]) {
        final draft = OnboardingDraft(position: step, country: 'CO', language: 'es');
        expect(draft.toJson()['position'], name);
        expect(read({'position': name}).position, step);
      }
      for (final v in [1, 2]) {
        expect(read({'v': v, 'position': 8}).position, balance);
        expect(read({'v': v, 'position': 9}).position, payments);
      }
      for (final bad in ['otro', 10, -1, 3.0, null]) {
        expect(read({'position': bad}).position, OnboardingSteps.hello, reason: '$bad');
      }
    });

    test('cada opción guarda la respuesta exacta y el valor del contrato', () {
      const values = {
        'sobra': 'si',
        'justo': 'a_veces',
        'falta': 'a_veces',
        'no_se': null,
        'prefiero_no': null,
      };
      for (final MapEntry(key: choice, :value) in values.entries) {
        final draft = read({'usuallyEnoughChoice': choice});
        expect((draft.usuallyEnoughChoice, draft.usuallyEnough), (choice, value));
        expect(read(draft.toJson()).usuallyEnoughChoice, choice);
      }
      for (final bad in ['si', '', 3, null]) {
        expect(read({'usuallyEnoughChoice': bad}).usuallyEnoughChoice, isNull, reason: '$bad');
      }
    });
  });

  test('viaja el valor, nunca la opción exacta; lo que no se respondió no va', () {
    Map<String, dynamic> answers(Map<String, Object?> extra) => read(extra).answers;
    expect(answers({}), isEmpty);
    expect(answers({'improveFirst': 'deudas', 'usuallyEnoughChoice': 'falta'}), {
      'improveFirst': 'deudas',
      'usuallyEnough': 'a_veces',
    });
    // Prefirió no responder: null explícito borra lo que hubiera dicho antes.
    expect(answers({'usuallyEnoughChoice': 'prefiero_no'}), {'usuallyEnough': null});
  });
}
