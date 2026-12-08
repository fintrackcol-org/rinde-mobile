import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/confirm_inline.dart';
import '../../../home/presentation/widgets/home_money.dart';
import '../../../home/presentation/widgets/home_tap.dart' show HomeLink;
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../data/debt_models.dart';
import '../../domain/debt_rules.dart';

/// Los abonos de una cuenta en su detalle (PaymentHistory de Debts.jsx): fecha, monto, «Ver el
/// movimiento» si se anotó con la casilla y «Borrar abono» en línea. Sin [onDelete] (cuenta saldada o
/// lista vieja) no se ofrece borrar.
class DebtPaymentList extends ConsumerWidget {
  const DebtPaymentList({
    super.key,
    required this.debt,
    required this.money,
    required this.today,
    required this.onOpenMovement,
    this.onDelete,
  });

  final Debt debt;
  final HomeMoney money;
  final String today;
  final ValueChanged<String> onOpenMovement;
  final Future<void> Function(DebtPayment payment)? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final delete = onDelete;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final payment in debt.payments)
          Padding(
            // Si la lista cambia con una confirmación abierta, esta sigue con SU abono.
            key: ValueKey('abono-${payment.id}'),
            padding: const EdgeInsets.only(top: RindeSpace.s2),
            child: DecoratedBox(
              decoration: BoxDecoration(color: p.wash, borderRadius: RindeRadius.brXl),
              child: Padding(
                padding: const EdgeInsets.all(RindeSpace.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: RindeSpace.s3,
                      children: [
                        Text(
                          debtShortDate(payment.date, today, region),
                          style: RindeType.small.copyWith(color: p.ink),
                        ),
                        MoneyText(
                          money(payment.amount),
                          money: money,
                          style: RindeType.small.w(FontWeight.w600).copyWith(color: p.ink),
                        ),
                      ],
                    ),
                    if (payment.transactionId case final id?)
                      HomeLink(label: t('Ver el movimiento'), onTap: () => onOpenMovement(id)),
                    if (delete != null)
                      ConfirmInline(
                        compact: true,
                        label: t('Borrar abono'),
                        question: _question(t, payment),
                        questionSemantics: money.spoken(_question(t, payment)),
                        confirmLabel: t('Sí, borrar'),
                        cancelLabel: t('Cancelar'),
                        onConfirm: () => delete(payment),
                        errorText: (e) => moneyErrorText(e, t),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _question(Tr t, DebtPayment payment) => t('¿Borrar el abono de {amount}?{v2}', {
    'amount': money(payment.amount),
    'v2': payment.transactionId == null ? '' : t(' También se borra el movimiento que se anotó con él.'),
  });
}
