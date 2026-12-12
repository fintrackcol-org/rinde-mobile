import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../application/debts_writer.dart';
import '../../data/debt_models.dart';
import '../../domain/debt_rules.dart';
import '../../../home/presentation/widgets/home_money.dart' show MoneyText;
import '../../../../design/widgets/rinde_done_view.dart' show showRindeDone;
import 'debt_done_view.dart';
import 'debt_payment_sheet.dart' show DebtMovementBox;
import '../../../../design/widgets/rinde_sheet.dart';

/// Abre «Ya me pagó todo» / «Ya pagué todo» («Ya pagué toda la deuda» con cuotas). Al saldar da paso a
/// «Deuda saldada» (nivel 1). Devuelve el aviso para la pantalla (ya no existe o ya estaba saldada) o
/// null. [back]: el botón principal de «Deuda saldada» (por defecto «Volver a Deudas»).
Future<String?> showSettleSheet(BuildContext context, {required Debt debt, String? back}) =>
    showRindeSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SettleSheet(debt: debt, back: back),
    );

/// SettleForm de Debts.jsx: salda lo que falta y, con la casilla (marcada), registra el movimiento por
/// lo que faltaba. No manda fecha, como la web: el servidor usa el hoy del usuario. Avisa que no se puede
/// deshacer (una saldada no se reabre) y, con cuotas, cuántas quedan; tiene «Cancelar».
class SettleSheet extends ConsumerStatefulWidget {
  const SettleSheet({super.key, required this.debt, this.back});

  final Debt debt;
  final String? back;

  @override
  ConsumerState<SettleSheet> createState() => _SettleSheetState();
}

class _SettleSheetState extends ConsumerState<SettleSheet> {
  bool _record = true;
  bool _busy = false;
  String? _error;

  Future<void> _confirm() async {
    if (_busy) return;
    final t = ref.read(trProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final debt = widget.debt;
      final record = _record;
      final settled = await ref.read(debtsWriterProvider).settle(debt.id, createTransaction: record);
      if (mounted) {
        showRindeDone(
          context,
          DebtDoneView(
            action: DebtDoneAction.settle,
            kind: debt.kind,
            person: settled?.person ?? debt.person,
            debt: settled,
            movement: record,
            movementId: settled?.transactionId,
            back: widget.back,
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      // Ya no existe o ya la saldaron en otro lado: se cierra y la lista, ya recargada, lo dice.
      if (e.status == 404 || e.status == 409) {
        Navigator.of(context).pop(moneyErrorText(e, t));
        return;
      }
      setState(() => _error = moneyErrorText(e, t));
    } on Object catch (e) {
      if (mounted) setState(() => _error = moneyErrorText(e, t));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final money = moneyOf(ref);
    final debt = widget.debt;
    final words = debtWords(t, debt.kind);
    final receivable = debt.kind == DebtKind.receivable;
    final lead = receivable
        ? t('{person} te pagó lo que faltaba: ', {'person': debt.person})
        : t('Le pagaste a {person} lo que faltaba: ', {'person': debt.person});
    final text = '$lead${money(debt.pending)}.';
    final label = debtSettleLabel(t, debt);
    final installments = debt.installments;
    final warning = !receivable && installments != null
        ? t('Te quedan {n} cuotas por {amount}. Esto cierra la deuda y no se puede deshacer.', {
            'n': installments - debt.paidInstallments,
            'amount': money(debt.pending),
          })
        : t('Esto cierra la deuda y no se puede deshacer.');

    return PopScope(
      canPop: !_busy,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s6, RindeSpace.s4, RindeSpace.s6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(label, style: RindeType.title.copyWith(color: p.ink)),
            ),
            const SizedBox(height: RindeSpace.s4),
            // El monto en negrita (Debts.jsx).
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: lead),
                  TextSpan(
                    text: money(debt.pending),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
              semanticsLabel: money.spoken(text),
              style: RindeType.body.tabular.copyWith(color: p.ink),
            ),
            const SizedBox(height: RindeSpace.s2),
            MoneyText(
              warning,
              money: money,
              style: RindeType.small.copyWith(color: p.inkMuted),
            ),
            const SizedBox(height: RindeSpace.s4),
            DebtMovementBox(
              title: words.movement,
              detail:
                  '${t('Así tu saldo de hoy queda bien. Va en')} '
                  '${receivable ? t('Otros ingresos') : t('Otros')}'
                  '${t('; puedes cambiar la categoría después.')}',
              enabled: !_busy,
              onChanged: (value) => _record = value,
            ),
            if (_error case final error?) ...[
              const SizedBox(height: RindeSpace.s4),
              RindeBanner(message: error),
            ],
            const SizedBox(height: RindeSpace.s5),
            RindeButtonRow(
              primary: RindeButton(label: label, loading: _busy, onPressed: _confirm),
              secondary: RindeButton(
                label: t('Cancelar'),
                variant: RindeButtonVariant.outline,
                expand: false,
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
