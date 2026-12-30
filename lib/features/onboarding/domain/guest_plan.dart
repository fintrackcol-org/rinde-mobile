import 'dart:convert';

import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/data/home_models.dart' show readMap, readMoney;
import 'commitments.dart' show readIsoDay;
import 'onboarding_draft.dart';

/// El primer paso que decide el servidor (contrato B04-1 §5.3). No se muestra ni se registra: equivale al
/// perfil interno.
enum FirstStep { repartir, anotar, pagos }

/// Respuesta de POST /liquidity/free/guest (contrato B04-1 §5.6). Todas las cifras son las del servidor.
class GuestPlan {
  const GuestPlan({
    required this.money,
    required this.deducted,
    required this.free,
    required this.shortfall,
    required this.until,
    required this.firstStep,
  }) : needsBalance = false;

  /// Sin saldo no hay ninguna cifra.
  const GuestPlan.withoutBalance()
    : needsBalance = true,
      money = 0,
      deducted = 0,
      free = 0,
      shortfall = 0,
      until = '',
      firstStep = null;

  /// Lo que no se entiende entero es un error: nunca una cifra a medias.
  factory GuestPlan.fromJson(Object? data) {
    final json = readMap(data);
    if (json case {'status': 'missing_data', 'missing': final List<Object?> missing}
        when missing.contains('balance')) {
      return const GuestPlan.withoutBalance();
    }
    final total = json['deducted'];
    final money = readMoney(json['money']);
    final deducted = readMoney(total is Map ? total['total'] : null);
    final free = readMoney(json['free']);
    final shortfall = readMoney(json['shortfall']);
    final until = readIsoDay(json['horizonEnd']);
    final firstStep = FirstStep.values.asNameMap()[json['firstStep']];
    if (money == null ||
        deducted == null ||
        free == null ||
        shortfall == null ||
        until == null ||
        firstStep == null) {
      throw const ContractException('La cifra del invitado llegó incompleta');
    }
    return GuestPlan(
      money: money,
      deducted: deducted,
      free: free,
      shortfall: shortfall,
      until: until,
      firstStep: firstStep,
    );
  }

  final bool needsBalance;
  final num money;

  /// Los pagos que se descontaron.
  final num deducted;
  final num free;

  /// Lo que falta para cubrir los pagos; 0 si alcanza.
  final num shortfall;

  /// AAAA-MM-DD hasta donde llega la cuenta.
  final String until;
  final FirstStep? firstStep;

  /// Lo mismo que lee [GuestPlan.fromJson].
  Map<String, dynamic> toJson() => needsBalance
      ? {
          'status': 'missing_data',
          'missing': ['balance'],
        }
      : {
          'money': money,
          'deducted': {'total': deducted},
          'free': free,
          'shortfall': shortfall,
          'horizonEnd': until,
          'firstStep': firstStep?.name,
        };
}

/// Las respuestas de las que sale la cifra y el texto que la acompaña.
String _answersOf(OnboardingDraft draft) {
  final json = draft.toJson();
  return jsonEncode([
    for (final key in const [
      'improveFirst',
      'usuallyEnoughChoice',
      'sources',
      'otherSource',
      'nextIncomeOn',
      'noFixedIncomeDate',
      'balance',
      'balanceSaidAt',
      'items',
    ])
      json[key],
  ]);
}

/// Lo que se guarda en el borrador para mostrar [plan] sin red (contrato B04-1 §2.5).
Map<String, dynamic> planToSave(GuestPlan plan, OnboardingDraft draft, DateTime now) => {
  'savedAt': now.toUtc().toIso8601String(),
  'answers': _answersOf(draft),
  'plan': plan.toJson(),
};

/// La última cifra, si todavía sirve: con otras respuestas pondría el nombre de un pago junto al valor de
/// otro, y después de su fecha ya no dice nada.
GuestPlan? savedPlan(OnboardingDraft draft, String today) {
  final saved = draft.guestPlan;
  if (saved == null || saved['answers'] != _answersOf(draft)) return null;
  try {
    final plan = GuestPlan.fromJson(saved['plan']);
    return !plan.needsBalance && plan.until.compareTo(today) >= 0 ? plan : null;
  } on ContractException {
    return null;
  }
}

/// Las variantes del resultado: P04A, P07A, P07B, P08A y P08B.
enum PlanView { installment, free, organize, short, noBalance }

/// Qué variante sale, en este orden (contrato B04-1 §5.3 y §5.6):
///
/// | Cuándo | Variante | Botón |
/// |---|---|---|
/// | Falta el saldo | P08B | Completar mi saldo |
/// | `pagos` y falta plata | P08A | Ver próximo pago |
/// | Objetivo cuotas y hay pagos | P04A | Revisar mi cuota |
/// | `repartir` | P07A | Crear mi primera meta |
/// | Lo demás | P07B | Revisar mis gastos |
PlanView planViewOf(GuestPlan plan, OnboardingDraft draft) {
  if (plan.needsBalance) return PlanView.noBalance;
  if (plan.firstStep == FirstStep.pagos && plan.shortfall > 0) return PlanView.short;
  if (draft.improveFirst == 'deudas' && draft.items.isNotEmpty) return PlanView.installment;
  return plan.firstStep == FirstStep.repartir ? PlanView.free : PlanView.organize;
}
