import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../data/home_models.dart';
import '../../domain/home_dates.dart';
import 'home_tap.dart';

/// Las advertencias de «libre hasta tu próximo ingreso» (contrato B03-1, R16): no cambian la cifra;
/// cada una lleva a completar su dato. Una que esta versión no conoce no se muestra.
class FreeWarnings extends ConsumerWidget {
  const FreeWarnings({super.key, required this.free});
  final FreeMoney free;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final month = int.parse(free.today.substring(5, 7));
    final lastMonth = monthName(month == 1 ? 12 : month - 1, ref.watch(appRegionProvider));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final warning in free.warnings)
          if (switch (warning) {
                'card_without_statement' => (t('Agrega el extracto de tu tarjeta para afinar'), Routes.cards),
                'debt_without_due_date' => (t('Pon la fecha de tu deuda para afinar'), Routes.debtsPayable),
                'overdue' => (t('Tienes un pago vencido'), Routes.calendar),
                'commitments_history_incomplete' => (
                  t('Puede faltar algún pago anterior al 1 de {month}. Revisa tus atrasos', {
                    'month': lastMonth,
                  }),
                  Routes.payments,
                ),
                _ => null,
              }
              case (final text, final route)?)
            Padding(
              padding: const EdgeInsets.only(top: RindeSpace.s1),
              child: HomeLink(
                label: text,
                style: RindeType.small
                    .w(FontWeight.w500)
                    .copyWith(color: context.palette.ink.withValues(alpha: 0.7)),
                underline: true,
                onTap: () => context.push(route),
              ),
            ),
      ],
    );
  }
}
