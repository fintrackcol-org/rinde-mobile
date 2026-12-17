import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/region/money_text.dart' show moneyRaw, moneyValue;
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_checkbox.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_money_field.dart';
import '../../../home/application/home_providers.dart' show clockProvider;
import '../../../home/domain/home_dates.dart';
import '../../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../application/debts_writer.dart';
import '../../data/debt_models.dart';
import '../../domain/debt_rules.dart';
import 'debt_date_field.dart';
import '../../../../design/widgets/rinde_done_view.dart' show showRindeDone;
import 'debt_done_view.dart';
import '../../../../design/widgets/rinde_sheet.dart';

/// Abre «Registrar abono». Al registrarlo da paso a «Abono registrado» (nivel 1). Devuelve el aviso
/// para la pantalla (en duda sin confirmar, ya saldada, ya no existe) o null. [back]: el botón principal
/// de «Abono registrado» (por defecto «Volver a Deudas»).
Future<String?> showDebtPaymentSheet(BuildContext context, {required Debt debt, String? back}) =>
    showRindeSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DebtPaymentSheet(debt: debt, back: back),
    );

/// «Registrar abono» (PaymentForm.jsx): propone la próxima cuota (o lo pendiente) y ofrece «Todo lo que
/// falta»; no deja pasar de lo pendiente; la fecha es hoy por defecto y como máximo; la casilla de
/// anotar el movimiento viene marcada. El monto precargado se ve aunque los montos estén ocultos,
/// como la web: es un campo que se va a editar.
class DebtPaymentSheet extends ConsumerStatefulWidget {
  const DebtPaymentSheet({super.key, required this.debt, this.back});

  final Debt debt;
  final String? back;

  @override
  ConsumerState<DebtPaymentSheet> createState() => _DebtPaymentSheetState();
}

class _DebtPaymentSheetState extends ConsumerState<DebtPaymentSheet> {
  late final num _suggested = widget.debt.nextInstallment?.amount ?? widget.debt.pending;
  late String _amount = moneyRaw(_suggested);
  late String _date = isoDay(ref.read(clockProvider)());
  bool _record = true;
  Map<String, String> _errors = const {};
  String? _error;
  bool _saving = false;
  final _amountFocus = FocusNode();

  @override
  void dispose() {
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final t = ref.read(trProvider);
    final debt = widget.debt;
    final money = moneyOf(ref);
    final problems = debtPaymentProblems(
      t,
      amount: _amount,
      pending: debt.pending,
      // Oculto dice «Monto oculto» (también al lector), no la máscara: va dentro del error del campo.
      pendingText: money.spoken(money(debt.pending)),
    );
    if (problems.isNotEmpty) {
      setState(() => _errors = problems);
      _amountFocus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _errors = const {};
      _error = null;
    });
    try {
      final amount = moneyValue(_amount)!;
      final (date, record) = (_date, _record);
      final (paid, movementId) = await ref
          .read(debtsWriterProvider)
          .pay(debt.id, amount: amount, date: date, createTransaction: record);
      if (mounted) {
        showRindeDone(
          context,
          DebtDoneView(
            action: DebtDoneAction.pay,
            kind: debt.kind,
            person: paid?.person ?? debt.person,
            amount: amount,
            debt: paid,
            movement: record,
            movementId: movementId,
            date: date,
            back: widget.back,
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      // Sin confirmar: se cierra para no repetirlo a ciegas (los abonos quedan en el detalle de la cuenta). Ya
      // saldada o ya no existe: se cierra y la lista, ya recargada, muestra el mensaje del servidor.
      if (e.code == ApiCodes.unconfirmed || e.status == 404 || e.status == 409) {
        Navigator.of(context).pop(moneyErrorText(e, t));
        return;
      }
      final fields = {
        for (final MapEntry(:key, :value) in e.fields.entries)
          if (key == 'amount' || key == 'date') key: t(value),
      };
      setState(() {
        _errors = fields;
        _error = fields.length == e.fields.length && fields.isNotEmpty ? null : moneyErrorText(e, t);
      });
      if (fields.containsKey('amount')) _amountFocus.requestFocus();
    } on Object catch (e) {
      if (mounted) setState(() => _error = moneyErrorText(e, t));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final money = moneyOf(ref);
    final debt = widget.debt;
    final receivable = debt.kind == DebtKind.receivable;
    final next = debt.nextInstallment;
    final lead = receivable
        ? t('{person} te debe ', {'person': debt.person})
        : t('Le debes a {person} ', {'person': debt.person});
    final tail = [
      if (next != null && debt.installments != null)
        ' ${t('· cuota')} ${next.number} ${t('de')} ${debt.installments}',
      '.',
    ].join();
    final header = '$lead${money(debt.pending)}$tail';
    final all = '${t('Todo lo que falta (')}${money(debt.pending)})';
    // Con lo que falta la deuda queda saldada y sus abonos ya no se pueden borrar: se avisa antes, como
    // en «Ya pagué todo».
    final settles = debtPaymentSettles(moneyValue(_amount), debt.pending);

    return PopScope(
      canPop: !_saving,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s6, RindeSpace.s4, RindeSpace.s6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(t('Registrar abono'), style: RindeType.title.copyWith(color: p.ink)),
              ),
              const SizedBox(height: RindeSpace.s3),
              // El monto en negrita y oscuro (PaymentForm.jsx).
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: lead),
                    TextSpan(
                      text: money(debt.pending),
                      style: TextStyle(fontWeight: FontWeight.w600, color: p.ink),
                    ),
                    TextSpan(text: tail),
                  ],
                ),
                semanticsLabel: money.spoken(header),
                style: RindeType.small.tabular.copyWith(color: p.ink.withValues(alpha: 0.7)),
              ),
              const SizedBox(height: RindeSpace.s4),
              RindeMoneyField(
                value: _amount,
                format: formatFor(region),
                label: receivable ? t('¿Cuánto te pagó?') : t('¿Cuánto pagaste?'),
                semanticLabel: receivable ? t('¿Cuánto te pagó?') : t('¿Cuánto pagaste?'),
                enabled: !_saving,
                focusNode: _amountFocus,
                errorText: _errors['amount'],
                onChanged: (raw) => setState(() {
                  _amount = raw;
                  _errors = {..._errors}..remove('amount');
                }),
              ),
              if ((_suggested * 100).round() != (debt.pending * 100).round())
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: RindeTextLink(
                    button: true,
                    label: all,
                    // Con montos ocultos el lector oye «Monto oculto», no la máscara.
                    semanticsLabel: money.spoken(all),
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                            _amount = moneyRaw(debt.pending);
                            _errors = {..._errors}..remove('amount');
                          }),
                  ),
                ),
              if (settles) ...[
                const SizedBox(height: RindeSpace.s2),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    t('Con este abono la deuda queda saldada. Después no podrás borrar sus abonos.'),
                    style: RindeType.small.w(FontWeight.w500).copyWith(color: p.ink),
                  ),
                ),
              ],
              const SizedBox(height: RindeSpace.s4),
              DebtDateField(
                label: t('¿Cuándo?'),
                value: _date,
                lastIsToday: true,
                enabled: !_saving,
                error: _errors['date'],
                onChanged: (date) => setState(() {
                  if (date != null) _date = date;
                  _errors = {..._errors}..remove('date');
                }),
              ),
              const SizedBox(height: RindeSpace.s4),
              DebtMovementBox(
                title: receivable
                    ? t('Anotar el ingreso en Movimientos')
                    : t('Anotar el gasto en Movimientos'),
                detail: receivable
                    ? t(
                        'Entra como ingreso y sube tu saldo de hoy. Si ya lo anotaste, desmárcala para no duplicarlo.',
                      )
                    : t(
                        'Entra como gasto y baja tu saldo de hoy. Si ya lo anotaste, desmárcala para no duplicarlo.',
                      ),
                enabled: !_saving,
                onChanged: (value) => _record = value,
              ),
              if (_error case final error?) ...[
                const SizedBox(height: RindeSpace.s4),
                RindeBanner(message: error),
              ],
              const SizedBox(height: RindeSpace.s5),
              RindeButton(
                label: settles
                    ? t('Registrar y saldar')
                    : switch (moneyValue(_amount)) {
                        final amount? when amount > 0 => t('Registrar abono de {amount}', {
                          'amount': money(amount),
                        }),
                        _ => t('Registrar abono'),
                      },
                loading: _saving,
                loadingLabel: t('Guardando…'),
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La casilla marcada de «Anotar el ingreso/gasto en Movimientos» en su caja gris (abonar y saldar).
class DebtMovementBox extends StatelessWidget {
  const DebtMovementBox({
    super.key,
    required this.title,
    required this.detail,
    required this.onChanged,
    this.enabled = true,
  });

  final String title;
  final String detail;
  final ValueChanged<bool> onChanged;

  /// Mientras guarda no se cambia (como la web): el envío ya salió con lo que estaba marcado.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.wash, borderRadius: RindeRadius.brXl),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3),
        child: IgnorePointer(
          ignoring: !enabled,
          child: RindeCheckboxField(
            initialValue: true,
            semanticLabel: title,
            onChanged: onChanged,
            label: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: RindeType.small.w(FontWeight.w500).copyWith(color: p.ink)),
                Text(detail, style: RindeType.small.copyWith(color: p.inkMuted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
