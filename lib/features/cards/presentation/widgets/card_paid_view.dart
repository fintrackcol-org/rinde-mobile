import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_done_view.dart';
import '../../../home/presentation/widgets/home_money.dart' show MoneyText;
import '../../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../../movements/presentation/record/saved_view.dart' show BalanceNow;
import '../../data/card_models.dart';

/// Nivel 1 de las confirmaciones (Punto 9, F5) para «Ya pagué» de una tarjeta. Las cifras de la tarjeta
/// son las que devolvió el servidor ([card]; null si respondió algo que no se pudo leer: queda hecho,
/// sin esas filas). El pago resta de Mi plata pero no crea un movimiento. Tarjetas no tiene cola sin
/// conexión: nunca va con el reloj.
class CardPaidView extends ConsumerStatefulWidget {
  const CardPaidView({super.key, required this.label, required this.amount, required this.date, this.card});

  /// La tarjeta como la nombra la lista («Visa ••1234»).
  final String label;
  final num amount;

  /// El día del pago (AAAA-MM-DD), para explicar un saldo que no cambió.
  final String date;
  final CreditCard? card;

  @override
  ConsumerState<CardPaidView> createState() => _CardPaidViewState();
}

class _CardPaidViewState extends ConsumerState<CardPaidView> {
  final _balance = BalanceNow();

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final money = moneyOf(ref);
    final card = widget.card;
    Widget amount(num value) => MoneyText(money(value), money: money, style: RindeDoneRow.valueStyle);
    return RindeDoneView(
      title: t('Pago registrado'),
      haptic: true,
      summary: [
        MoneyText(
          '${t('Pago a {card}', {'card': widget.label})} · ${money(widget.amount)}',
          money: money,
          style: RindeType.lead.copyWith(color: RindeBrand.white),
        ),
      ],
      rows: [
        ..._balance.rows(ref, widget.date, payment: true),
        if (card != null) ...[
          RindeDoneRow(label: t('Lo que debes'), value: amount(card.used)),
          RindeDoneRow(label: t('Disponible'), value: amount(card.available)),
        ],
      ],
      notes: [
        Text(
          t('No aparece en Movimientos: lo ves en el historial de la tarjeta.'),
          style: RindeType.control.copyWith(color: RindeBrand.white),
        ),
      ],
      primary: (label: t('Volver a la tarjeta'), onPressed: () => Navigator.of(context).pop()),
    );
  }
}
