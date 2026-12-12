import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_line.dart';
import '../../../home/presentation/widgets/home_money.dart';
import '../../../home/presentation/widgets/home_tap.dart' show HomeSurface, HomeTap;
import '../../data/debt_models.dart';
import '../../domain/debt_rules.dart';

/// El avatar con las iniciales (Avatar de Debts.jsx). Decorativo: el nombre va al lado.
class DebtAvatar extends StatelessWidget {
  const DebtAvatar({super.key, required this.name, required this.kind});

  final String name;
  final DebtKind kind;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final receivable = kind == DebtKind.receivable;
    return ExcludeSemantics(
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(RindeSpace.s1),
        decoration: BoxDecoration(
          color: receivable ? p.brandSoft : p.caution.withValues(alpha: 0.15),
          shape: BoxShape.circle,
        ),
        // Con la letra grande las iniciales se achican: el círculo no crece.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            debtInitials(name),
            style: RindeType.small.w(FontWeight.w600).copyWith(color: receivable ? p.brand : p.ink),
          ),
        ),
      ),
    );
  }
}

/// Una cuenta pendiente en la lista, compacta (fase 2 de UI/UX): quién, cuánto falta, la próxima cuota
/// (vencida en rojo y con texto), la línea de avance y una sola acción, «Registrar abono». Tocar el resto
/// abre su detalle, donde están editar, saldar y los abonos.
class DebtCard extends ConsumerWidget {
  const DebtCard({
    super.key,
    required this.debt,
    required this.money,
    required this.today,
    required this.onOpen,
    required this.onPay,
  });

  final Debt debt;
  final HomeMoney money;

  /// AAAA-MM-DD del teléfono, como `todayIso()` de la web.
  final String today;
  final VoidCallback onOpen;

  /// null: desactivado (la lista está vieja: sus montos ya no son verdad).
  final VoidCallback? onPay;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final words = debtWords(t, debt.kind);
    final next = debtNextText(t, debt, money, today, region);
    final progress = debtProgressText(t, debt, money.call);
    // El lector oye todo junto en el botón que abre el detalle.
    final label = money.spoken(
      [
        debt.person,
        '${words.left} ${money(debt.pending)}',
        if (next == null)
          t('Sin fecha límite')
        else if (debt.installments == null)
          debtDueOnly(next.suffix)
        else
          next.text,
        progress,
      ].join('. '),
    );
    return HomeSurface(
      radius: RindeRadius.brX3,
      padding: const EdgeInsets.all(RindeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeTap(
            onTap: onOpen,
            label: label,
            radius: RindeRadius.brX2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    DebtAvatar(name: debt.person, kind: debt.kind),
                    const SizedBox(width: RindeSpace.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            debt.person,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink),
                          ),
                          if (next != null)
                            DebtNextLine(next: next, money: money, dateOnly: debt.installments == null)
                          else
                            Text(t('Sin fecha límite'), style: RindeType.small.copyWith(color: p.inkMuted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: RindeSpace.s3),
                    Flexible(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: MoneyText(
                          money(debt.pending),
                          money: money,
                          fit: true,
                          style: RindeType.bodyMedium.w(FontWeight.w600).tabular.copyWith(color: p.ink),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: RindeSpace.s3),
                RindeLine(value: debtPaidShare(debt)),
                const SizedBox(height: RindeSpace.s2),
                MoneyText(
                  progress,
                  money: money,
                  style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.7)),
                ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s3),
          RindeButton(
            label: t('Registrar abono'),
            variant: RindeButtonVariant.outline,
            size: RindeButtonSize.md,
            onPressed: onPay,
          ),
        ],
      ),
    );
  }
}

/// La próxima cuota escrita: «Cuota 2: $20.000 · vence el 15 dic» (o «· venció hace 3 días»). null si
/// la cuenta no tiene fecha.
({String prefix, String amount, String suffix, bool late, String text})? debtNextText(
  Tr t,
  Debt debt,
  HomeMoney money,
  String today,
  Region region,
) {
  final next = debt.nextInstallment;
  final due = next == null ? null : debtDueText(t, next.date, today, region);
  if (next == null || due == null) return null;
  final prefix = debt.installments == null ? '' : t('Cuota {number}: ', {'number': next.number});
  final amount = money(next.amount);
  // Como la web: «· vence el 15 dic», «· venció hace 3 días» con minúscula inicial; solo la primera
  // letra, para no dejar «dec» en inglés.
  final suffix = ' · ${due.text[0].toLowerCase()}${due.text.substring(1)}';
  return (prefix: prefix, amount: amount, suffix: suffix, late: due.late, text: '$prefix$amount$suffix');
}

/// Solo la fecha de [debtNextText] («Vence el 30 dic»): sin cuotas, la próxima es todo lo que falta y
/// el monto ya está a la vista.
String debtDueOnly(String suffix) => '${suffix[3].toUpperCase()}${suffix.substring(4)}';

/// La línea de la próxima cuota, en rojo y en negrita si ya venció. Con [dateOnly], solo la fecha.
class DebtNextLine extends StatelessWidget {
  const DebtNextLine({super.key, required this.next, required this.money, this.dateOnly = false});

  final ({String prefix, String amount, String suffix, bool late, String text}) next;
  final HomeMoney money;
  final bool dateOnly;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = next.late
        ? RindeType.small.w(FontWeight.w500).copyWith(color: p.negative)
        : RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.8));
    if (dateOnly) return Text(debtDueOnly(next.suffix), style: style);
    return _NextInstallment(
      prefix: next.prefix,
      amount: next.amount,
      suffix: next.suffix,
      money: money,
      style: style,
    );
  }
}

/// «Cuota 2: **$20.000** · vence el 15 dic», con el monto en negrita y la máscara para el lector.
class _NextInstallment extends StatelessWidget {
  const _NextInstallment({
    required this.prefix,
    required this.amount,
    required this.suffix,
    required this.money,
    required this.style,
  });

  final String prefix;
  final String amount;
  final String suffix;
  final HomeMoney money;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: prefix),
        TextSpan(
          text: amount,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        TextSpan(text: suffix),
      ],
    ),
    semanticsLabel: money.spoken('$prefix$amount$suffix'),
    style: style.tabular,
  );
}

/// Una cuenta saldada (SettledRow de Debts.jsx): compacta, con el monto tachado. Tocarla abre su detalle,
/// con sus abonos y, si se saldó con «Ya me pagó todo» / «Ya pagué todo», el movimiento.
class SettledDebtRow extends ConsumerWidget {
  const SettledDebtRow({super.key, required this.debt, required this.money, required this.onOpen});

  final Debt debt;
  final HomeMoney money;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final muted = p.ink.withValues(alpha: 0.6);
    return HomeTap(
      onTap: onOpen,
      label: money.spoken('${debt.person}. ${t('Saldada')}. ${money(debt.amount)}'),
      child: Opacity(
        opacity: 0.8,
        child: HomeSurface(
          padding: const EdgeInsets.all(RindeSpace.s3),
          child: Row(
            children: [
              DebtAvatar(name: debt.person, kind: debt.kind),
              const SizedBox(width: RindeSpace.s3),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      debt.person,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: RindeType.bodyMedium.copyWith(color: p.ink),
                    ),
                    Text(t('Saldada'), style: RindeType.small.copyWith(color: muted)),
                  ],
                ),
              ),
              const SizedBox(width: RindeSpace.s3),
              Flexible(
                flex: 2,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: MoneyText(
                    money(debt.amount),
                    money: money,
                    fit: true,
                    style: RindeType.bodyMedium
                        .w(FontWeight.w600)
                        .copyWith(
                          color: muted,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: muted,
                        ),
                  ),
                ),
              ),
              const SizedBox(width: RindeSpace.s2),
              RindeIcon(RindeIcons.chevronRight, size: 16, color: muted),
            ],
          ),
        ),
      ),
    );
  }
}
