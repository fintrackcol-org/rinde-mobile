import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../debts/presentation/widgets/debt_date_field.dart';
import '../../application/onboarding_controller.dart';
import '../../domain/income_sources.dart';
import '../../domain/onboarding_flow.dart';
import '../widgets/onboarding_shell.dart';
import '../widgets/option_card.dart';

/// Posición 7: cómo le entra la plata y cuándo vuelve a recibir (P02B, P06B). Varias fuentes a la vez y
/// sin montos: esos se dicen después en Mi plata.
class IncomeStep extends ConsumerWidget {
  const IncomeStep({super.key, required this.mode});
  final OnboardingMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = onboardingControllerProvider(mode);
    final draft = ref.watch(provider.select((s) => s.draft));
    final controller = ref.read(provider.notifier);
    final t = ref.watch(trProvider);
    final p = context.palette;

    Widget option(RindeIcons icon, String title, bool selected, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s3),
      child: OptionCard(icon: icon, title: title, selected: selected, onTap: onTap),
    );
    Widget source(IncomeKind kind, RindeIcons icon, String title) =>
        option(icon, title, draft.sources.containsKey(kind), () => controller.toggleSource(kind));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepTitle(t('¿Cómo te entra la plata?'), subtitle: t('Elige todas tus fuentes de ingreso.')),
        const SizedBox(height: RindeSpace.s2),
        source(IncomeKind.sueldo, RindeIcons.briefcaseBusiness, t('Sueldo')),
        source(IncomeKind.mesada, RindeIcons.gift, t('Mesada o ayuda')),
        source(IncomeKind.proyectos, RindeIcons.laptop, t('Trabajo por mi cuenta')),
        option(RindeIcons.coins, t('Otra fuente'), draft.otherSource, controller.toggleOtherSource),
        // Ya no se ofrecen, pero un borrador de antes puede traerlas: se ven y se pueden quitar.
        for (final kind in [IncomeKind.comisiones, IncomeKind.diario])
          if (draft.sources.containsKey(kind)) source(kind, RindeIcons.handCoins, t(kind.title)),
        const SizedBox(height: RindeSpace.s6),
        DebtDateField(
          label: t('¿Cuándo vuelves a recibir plata?'),
          value: draft.nextIncomeOn,
          firstIsToday: true,
          withinMonth: true,
          onChanged: (date) {
            if (date != null) controller.setNextIncome(date);
          },
        ),
        option(
          RindeIcons.calendarClock,
          t('No tengo una fecha fija'),
          draft.noFixedIncomeDate,
          controller.toggleNoFixedDate,
        ),
        if (draft.noFixedIncomeDate) ...[
          const SizedBox(height: RindeSpace.s2),
          Semantics(
            liveRegion: true,
            child: Text(
              t('Usaremos un periodo de referencia. Podrás ajustar la fecha después.'),
              style: RindeType.small.copyWith(color: p.inkMuted),
            ),
          ),
        ],
      ],
    );
  }
}
