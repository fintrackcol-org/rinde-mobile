import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../core/region/money_text.dart';
import '../../../core/region/region.dart';
import '../../../core/region/region_provider.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_sheet.dart';
import '../../debts/domain/debt_rules.dart' show debtShortDate;
import '../../home/application/home_providers.dart' show clockProvider;
import '../../home/domain/home_dates.dart' show isoDay;
import '../../rin/rin.dart';
import '../application/onboarding_controller.dart';
import '../domain/income_sources.dart';
import '../domain/onboarding_flow.dart';
import 'payments/payment_widgets.dart';
import 'widgets/goals.dart';
import 'widgets/onboarding_shell.dart';
import 'widgets/option_card.dart';

/// «¿Quedó todo bien?» (P03B): una fila por respuesta, cada una con su lápiz. Sin cifra libre. Los textos
/// salen de `ml/contenido/bienvenida_rin.md` §3.4 (fintrack).
class SummaryView extends ConsumerWidget {
  const SummaryView({super.key, required this.mode});
  final OnboardingMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = onboardingControllerProvider(mode);
    final draft = ref.watch(provider.select((s) => s.draft));
    final controller = ref.read(provider.notifier);
    final t = ref.watch(trProvider);
    final region = ref.watch(appRegionProvider);
    final money = formatFor(region).money;
    final today = isoDay(ref.watch(clockProvider)());
    final pending = t('Por completar');
    final balance = moneyValue(draft.balance);
    final onlySalary = !draft.otherSource && draft.sources.keys.join() == IncomeKind.sueldo.toString();

    void edit(int step) => controller.edit(step);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepTitle(t('¿Quedó todo bien?'), subtitle: t('Puedes editar cualquier respuesta.')),
        const SizedBox(height: RindeSpace.s2),
        _Answer(
          label: t('Tu objetivo'),
          value: goalOptions(t).where((g) => g.$1 == draft.improveFirst).firstOrNull?.$3 ?? pending,
          onEdit: () => showRindeSheet<void>(
            context: context,
            builder: (_) => _GoalSheet(mode: mode),
          ),
        ),
        _Answer(
          label: t('Cómo sueles llegar'),
          value: switch (draft.usuallyEnoughChoice) {
            'justo' => t('Con lo justo'),
            'sobra' => t('Me suele sobrar'),
            'falta' => t('A veces me falta'),
            'no_se' => t('No estoy seguro'),
            _ => t('Sin responder'),
          },
          onEdit: () => edit(OnboardingSteps.enough),
        ),
        if (draft.items.isEmpty)
          _Answer(
            label: t('Tus próximos pagos'),
            value: draft.paymentsReviewed == true ? t('No tengo pagos pendientes') : pending,
            onEdit: () => edit(OnboardingSteps.payments),
          ),
        for (final item in draft.items)
          _Answer(
            label: item.name.trim().isEmpty ? t('Nombre del pago') : item.name.trim(),
            // A un pago de un borrador de antes le puede faltar el monto o el día.
            value: switch ((moneyValue(item.amount) ?? 0, nextPaymentDate(item, today))) {
              (final amount, final date?) when amount > 0 =>
                '${money(amount)} · ${debtShortDate(date, today, region)}',
              _ => pending,
            },
            onEdit: () => edit(OnboardingSteps.payments),
          ),
        _Answer(
          label: onlySalary ? t('Próximo sueldo') : t('Próximo ingreso'),
          value: switch (draft.nextIncomeOn) {
            final date? => debtShortDate(date, today, region),
            null when draft.noFixedIncomeDate => t('Sin fecha fija'),
            null => pending,
          },
          onEdit: () => edit(OnboardingSteps.income),
        ),
        _Answer(
          label: t('Tu saldo de hoy'),
          value: balance == null ? pending : money(balance),
          onEdit: () => edit(OnboardingSteps.balance),
        ),
        const SizedBox(height: RindeSpace.s5),
        RinNote(
          rin: const Rin(compact: true, emotion: RinEmotion.tranquilo),
          text: t('Puedes ver tu plan sin crear cuenta. Tu avance queda en este celular.'),
        ),
      ],
    );
  }
}

class _Answer extends ConsumerWidget {
  const _Answer({required this.label, required this.value, required this.onEdit});

  final String label;
  final String value;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: RindeSpace.s3),
      padding: const EdgeInsetsDirectional.fromSTEB(
        RindeSpace.s4,
        RindeSpace.s2,
        RindeSpace.s1,
        RindeSpace.s2,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: RindeRadius.brX2,
        border: Border.all(color: p.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: RindeType.small.copyWith(color: p.inkMuted)),
                  Text(value, style: RindeType.bodyMedium.tabular.copyWith(color: p.ink)),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: onEdit,
            tooltip: t('Editar {name}', {'name': label}),
            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
            icon: RindeIcon(RindeIcons.pencil, size: 20, color: p.brand),
          ),
        ],
      ),
    );
  }
}

/// Cambiar el objetivo sin salir del resumen: reordena las preguntas y conserva lo respondido.
class _GoalSheet extends ConsumerWidget {
  const _GoalSheet({required this.mode});
  final OnboardingMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = onboardingControllerProvider(mode);
    final goal = ref.watch(provider.select((s) => s.draft.improveFirst));
    final t = ref.watch(trProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s2, RindeSpace.s4, RindeSpace.s6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              t('¿Qué quieres resolver con tu plata hoy?'),
              style: RindeType.bodyMedium.copyWith(color: context.palette.ink),
            ),
          ),
          for (final (value, icon, label) in goalOptions(t))
            Padding(
              padding: const EdgeInsets.only(top: RindeSpace.s3),
              child: OptionCard(
                icon: icon,
                title: label,
                selected: goal == value,
                single: true,
                onTap: () {
                  ref.read(provider.notifier).setImproveFirst(value);
                  Navigator.of(context).pop();
                },
              ),
            ),
        ],
      ),
    );
  }
}
