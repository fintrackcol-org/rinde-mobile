import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_done_view.dart';
import '../../../home/application/home_providers.dart' show todayProvider;
import '../../../home/domain/home_dates.dart';
import '../../../home/presentation/widgets/home_money.dart' show MoneyText;
import '../../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../../movements/presentation/record/saved_view.dart' show BalanceNow;
import '../../data/debt_models.dart';
import '../../domain/debt_rules.dart';

enum DebtDoneAction { create, pay, settle }

/// Abre la pantalla de «hecho» en lugar de la hoja que guardó: quien abrió la hoja recibe null (sin
/// aviso) y, al salir, vuelve a donde estaba.
void showDebtDone(BuildContext context, DebtDoneView view) {
  if (ModalRoute.of(context)?.isActive ?? false) {
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => view));
  }
}

/// Nivel 1 de las confirmaciones (Punto 9, F4) para crear una deuda o un crédito, abonar (o pagar una
/// cuota) y saldar. Las cifras son las que confirmó el servidor ([debt]; null si respondió algo que no
/// se pudo leer: queda hecho, sin filas). Deudas no tiene cola sin conexión: nunca va con el reloj.
class DebtDoneView extends ConsumerStatefulWidget {
  const DebtDoneView({
    super.key,
    required this.action,
    required this.kind,
    required this.person,
    this.amount = 0,
    this.debt,
    this.movement = false,
    this.movementId,
    this.date,
    this.replaced,
    this.inInstallments = false,
    this.back,
  });

  final DebtDoneAction action;
  final DebtKind kind;
  final String person;

  /// Lo que se abonó (solo el abono lo usa).
  final num amount;
  final Debt? debt;

  /// Si se pidió anotar el movimiento (abonar y saldar): entonces cambia el saldo.
  final bool movement;

  /// El movimiento anotado, si se sabe: «Ver el movimiento».
  final String? movementId;

  /// El día del movimiento (AAAA-MM-DD), para explicar un saldo que no cambió.
  final String? date;

  /// El nombre del pago fijo que el servidor quitó al crear el crédito.
  final String? replaced;

  /// Si se creó en cuotas: lo que se envió, para la nota de Mi plata aunque la respuesta no se lea.
  final bool inInstallments;

  /// El texto del botón principal; por defecto «Volver a Deudas».
  final String? back;

  @override
  ConsumerState<DebtDoneView> createState() => _DebtDoneViewState();
}

class _DebtDoneViewState extends ConsumerState<DebtDoneView> {
  final _balance = BalanceNow();

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final money = moneyOf(ref);
    final region = ref.watch(appRegionProvider);
    final today = isoDay(ref.watch(todayProvider));
    final w = widget;
    final debt = w.debt;
    final receivable = w.kind == DebtKind.receivable;
    final person = {'person': w.person};
    Widget amount(num value) => MoneyText(money(value), money: money, style: RindeDoneRow.valueStyle);
    Widget text(String value) => Text(value, style: RindeDoneRow.valueStyle);
    final note = RindeType.control.copyWith(color: RindeBrand.white);

    // La próxima cuota, o la fecha límite de una de una vez (nunca «cuota 1 de 1»).
    final next = debt == null || debt.settled ? null : debt.nextInstallment;
    final installments = debt?.installments;
    final nextRow = next == null
        ? null
        : installments == null
        ? RindeDoneRow(label: t('Fecha límite'), value: text(debtShortDate(next.date, today, region)))
        : RindeDoneRow(
            label: '${t('Próxima cuota')} · ${debtDueText(t, next.date, today, region)!.text}',
            value: amount(next.amount),
          );
    final balance = w.movement ? _balance.rows(ref, w.date ?? today) : const <Widget>[];
    final noMovement = w.action != DebtDoneAction.create && !w.movement
        ? Text(t('No se anotó en Movimientos: tu saldo no cambió.'), style: note)
        : null;

    final (title, summary, rows, notes) = switch (w.action) {
      DebtDoneAction.create => (
        t('Deuda guardada'),
        receivable ? t('{person} te debe', person) : t('Le debes a {person}', person),
        <Widget>[
          if (debt != null) ...[
            RindeDoneRow(label: t('Total'), value: amount(debt.amount)),
            if (installments != null)
              RindeDoneRow(
                label: [t('Cuotas'), if (debt.frequency case final f?) frequencyLabel(t, f)].join(' · '),
                value: text('$installments'),
              ),
            ?nextRow,
          ],
        ],
        <Widget>[
          if (w.replaced case final name?)
            Text(
              t('Quitamos «{name}» de tus pagos fijos para no contarlo dos veces.', {'name': name}),
              style: note,
            ),
          // La misma explicación de la hoja: crear no mueve el saldo.
          Text(
            !receivable && w.inInstallments
                ? t(
                    'Mi plata aparta las cuotas que vencen antes de tu próximo ingreso. Tu saldo baja cuando registras un abono.',
                  )
                : t('Esto no cambia lo que tienes en Mi plata hasta que registres un abono.'),
            style: note,
          ),
        ],
      ),
      DebtDoneAction.pay => (
        debt?.settled ?? false ? t('Deuda saldada') : t('Abono registrado'),
        '${receivable ? t('Abono de {person}', person) : t('Abono a {person}', person)} · ${money(w.amount)}',
        <Widget>[
          ...balance,
          if (debt != null && !debt.settled) ...[
            RindeDoneRow(label: debtWords(t, w.kind).left, value: amount(debt.pending)),
            if (installments != null)
              RindeDoneRow(
                label: t('Cuotas pagadas'),
                value: text('${debt.paidInstallments} ${t('de')} $installments'),
              ),
            ?nextRow,
          ],
        ],
        <Widget>[?noMovement],
      ),
      DebtDoneAction.settle => (
        t('Deuda saldada'),
        receivable ? t('{person} te pagó todo', person) : t('Le pagaste todo a {person}', person),
        <Widget>[
          ...balance,
          // Lo que faltaba: el servidor anota el movimiento por amount − paid.
          if (debt != null)
            RindeDoneRow(
              label: receivable ? t('Te pagó') : t('Pagaste'),
              value: amount(debt.amount - debt.paid),
            ),
        ],
        <Widget>[?noMovement],
      ),
    };

    final movementId = w.movementId;
    return RindeDoneView(
      title: title,
      haptic: true,
      summary: [
        MoneyText(
          summary,
          money: money,
          style: RindeType.lead.copyWith(color: RindeBrand.white),
        ),
      ],
      rows: rows,
      notes: notes,
      primary: (label: w.back ?? t('Volver a Deudas'), onPressed: () => Navigator.of(context).pop()),
      secondary: movementId == null
          ? null
          : (
              label: t('Ver el movimiento'),
              onPressed: () {
                // Primero se sale de aquí: al volver del movimiento se llega a Deudas.
                final router = GoRouter.of(context);
                Navigator.of(context).pop();
                router.push(Routes.movement(movementId));
              },
            ),
    );
  }
}
