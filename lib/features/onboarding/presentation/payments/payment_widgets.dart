import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/region/money_text.dart';
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/confirm_inline.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_checkbox.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_money_field.dart';
import '../../../../design/widgets/rinde_sheet.dart';
import '../../../../design/widgets/rinde_text_field.dart';
import '../../../debts/domain/debt_rules.dart' show debtShortDate;
import '../../../debts/presentation/widgets/debt_date_field.dart';
import '../../../home/application/home_providers.dart' show clockProvider;
import '../../../home/domain/home_dates.dart' show isoDay;
import '../../../money/data/money_models.dart' show CommitmentFrequency;
import '../../../money/domain/commitment_rules.dart' show commitmentFrequencyLabel;
import '../../application/onboarding_controller.dart';
import '../../domain/commitments.dart';
import '../../domain/onboarding_flow.dart';

RindeIcons paymentIcon(PaymentType type) => switch (type) {
  PaymentType.cuota => RindeIcons.smartphone,
  PaymentType.tarjeta => RindeIcons.creditCard,
  PaymentType.fijo => RindeIcons.house,
};

/// El próximo día del pago (AAAA-MM-DD). Uno de cada mes sin fecha vigente sale de su día, y en un mes
/// corto es el último. null si le falta el día.
String? nextPaymentDate(CommitmentItem item, String today) {
  final start = item.startDate;
  if (start != null && (item.cadence == CommitmentFrequency.once || start.compareTo(today) >= 0)) {
    return start;
  }
  final day = int.tryParse(item.dayOfMonth);
  if (day == null || day < 1 || day > 31) return start;
  final now = DateTime.parse(today);
  for (final month in [now.month, now.month + 1]) {
    final date = isoDay(DateTime(now.year, month, math.min(day, DateTime(now.year, month + 1, 0).day)));
    if (date.compareTo(today) >= 0) return date;
  }
  return null;
}

/// Un pago de «Tus próximos pagos» (P02A): nombre, fecha, valor y «Editar».
class PaymentRow extends ConsumerWidget {
  const PaymentRow({super.key, required this.item, required this.highlighted, required this.onEdit});

  final CommitmentItem item;

  /// Es el pago con el problema que impidió guardar.
  final bool highlighted;

  /// null: ya salió hacia el servidor y no se edita aquí.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final today = isoDay(ref.watch(clockProvider)());
    final date = nextPaymentDate(item, today);
    final cadence = item.cadence;
    final when = [
      if (date != null) debtShortDate(date, today, region),
      if (cadence != null && cadence != CommitmentFrequency.once) commitmentFrequencyLabel(t, cadence),
    ].join(' · ');
    // Un borrador de antes puede traer un pago sin nombre o sin monto: se ve que falta, nunca $0.
    final name = item.name.trim().isEmpty ? t('Nombre del pago') : item.name.trim();
    final amount = moneyValue(item.amount) ?? 0;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        RindeSpace.s4,
        RindeSpace.s3,
        RindeSpace.s2,
        RindeSpace.s3,
      ),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: RindeRadius.brX2,
        border: Border.all(color: highlighted ? p.negative : p.line, width: highlighted ? 1.5 : 1),
      ),
      child: Row(
        children: [
          RindeIcon(paymentIcon(item.type), size: 22, color: p.brand),
          const SizedBox(width: RindeSpace.s3),
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: RindeType.bodyMedium.copyWith(color: p.ink)),
                  if (when.isNotEmpty) Text(when, style: RindeType.small.copyWith(color: p.inkMuted)),
                  Text(
                    amount > 0 ? formatFor(region).money(amount) : '—',
                    style: RindeType.body.tabular.copyWith(color: p.ink),
                  ),
                ],
              ),
            ),
          ),
          if (onEdit != null)
            RindeTextLink(
              button: true,
              label: t('Editar'),
              semanticsLabel: t('Editar {name}', {'name': name}),
              color: p.brand,
              onPressed: onEdit,
            ),
        ],
      ),
    );
  }
}

/// Abre el formulario de un pago (P05A): uno nuevo del [type] o, con [item], el que ya existe.
Future<void> showPaymentSheet(
  BuildContext context, {
  required OnboardingMode mode,
  required PaymentType type,
  CommitmentItem? item,
}) => showRindeSheet<void>(
  context: context,
  builder: (_) => PaymentSheet(mode: mode, type: type, item: item),
);

class PaymentSheet extends ConsumerStatefulWidget {
  const PaymentSheet({super.key, required this.mode, required this.type, this.item});

  final OnboardingMode mode;
  final PaymentType type;
  final CommitmentItem? item;

  @override
  ConsumerState<PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<PaymentSheet> {
  late final _name = TextEditingController(text: widget.item?.name);
  final _nameFocus = FocusNode();
  final _amountFocus = FocusNode();
  final _dateFocus = FocusNode();
  late String _amount = widget.item?.amount ?? '';
  late final String? _openedDate = widget.item == null
      ? null
      : nextPaymentDate(widget.item!, isoDay(ref.read(clockProvider)()));
  late String? _date = _openedDate;

  /// Arriendo, servicios e internet se pagan cada mes; una cuota o la tarjeta, no siempre.
  late final bool _openedRepeats = widget.item == null
      ? widget.type == PaymentType.fijo
      : widget.item!.cadence != CommitmentFrequency.once;
  late bool _repeats = _openedRepeats;

  String? _nameError;
  String? _amountError;
  String? _dateError;

  OnboardingController get _controller => ref.read(onboardingControllerProvider(widget.mode).notifier);

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _amountFocus.dispose();
    _dateFocus.dispose();
    super.dispose();
  }

  bool get _dirty =>
      _name.text != (widget.item?.name ?? '') ||
      _amount != (widget.item?.amount ?? '') ||
      _date != _openedDate ||
      _repeats != _openedRepeats;

  void _save() {
    final t = ref.read(trProvider);
    final base = widget.item ?? CommitmentItem.create('', custom: true, type: widget.type);
    final edited = base.copyWith(name: _name.text.trim(), amount: _amount);
    final dated = edited.copyWith(frequency: CommitmentFrequency.once.wire, startDate: _date);

    // Con la fecha completa a la vista, los mensajes son los del pago de una sola vez.
    final problem = _date == null && edited.name.isNotEmpty && (moneyValue(_amount) ?? 0) > 0
        ? CommitmentProblem(base.key, 'Elige qué día pagas {cleanName}.', {'cleanName': edited.name})
        : readCommitment(dated).problem;
    // El servidor guarda uno solo por nombre, sin avisar.
    final repeated = ref
        .read(onboardingControllerProvider(widget.mode))
        .draft
        .items
        .any((i) => i.key != base.key && i.name.trim().toLowerCase() == edited.name.toLowerCase());
    if (problem != null || repeated) {
      final text = problem == null
          ? t('Ya agregaste {name}. Cambia el nombre o quítalo.', {'name': edited.name})
          : t(problem.message, problem.vars);
      final focus = problem == null || edited.name.isEmpty
          ? _nameFocus
          : (moneyValue(_amount) ?? 0) > 0
          ? _dateFocus
          : _amountFocus;
      setState(() {
        _nameError = focus == _nameFocus ? text : null;
        _amountError = focus == _amountFocus ? text : null;
        _dateError = focus == _dateFocus ? text : null;
      });
      focus.requestFocus();
      return;
    }

    // Un borrador de antes puede traer uno de cada semana o de dos veces al mes, que aquí no se ofrecen:
    // si no se tocó cuándo se paga, sigue igual.
    final sameSchedule = widget.item != null && _date == _openedDate && _repeats == _openedRepeats;
    final day = '${int.parse(_date!.substring(8))}';
    if (_repeats && !sameSchedule) {
      // De uno de cada mes solo viaja el día: el servidor lo descuenta desde el primero que llegue, aunque
      // la persona haya elegido uno más adelante.
      final first = nextPaymentDate(
        CommitmentItem(key: base.key, name: '', dayOfMonth: day),
        isoDay(ref.read(clockProvider)()),
      );
      if (first != null && _date!.compareTo(first) > 0) {
        setState(
          () => _dateError = t('Este pago empieza en un mes o más. Guárdalo sin «Se repite cada mes».'),
        );
        _dateFocus.requestFocus();
        return;
      }
    }
    _controller.savePayment(
      sameSchedule
          ? edited
          : _repeats
          ? dated.copyWith(frequency: CommitmentFrequency.monthly.wire, dayOfMonth: day)
          : dated,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final item = widget.item;
    final amountLabel = t(
      widget.type == PaymentType.cuota
          ? 'Valor de esta cuota ({currency})'
          : 'Valor de este pago ({currency})',
      {'currency': region.currency},
    );
    const gap = SizedBox(height: RindeSpace.s4);
    return RindeSheetGuard(
      busy: false,
      dirty: () => _dirty,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s6, RindeSpace.s4, RindeSpace.s6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  item != null
                      ? t('Editar pago')
                      : switch (widget.type) {
                          PaymentType.cuota => t('Agrega una cuota'),
                          PaymentType.tarjeta => t('Agrega el pago de tu tarjeta'),
                          PaymentType.fijo => t('Agrega un pago fijo'),
                        },
                  style: RindeType.title.copyWith(color: p.ink),
                ),
              ),
              gap,
              RindeTextField(
                label: t('¿Qué vas a pagar?'),
                controller: _name,
                focusNode: _nameFocus,
                maxLength: commitmentNameMax,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _amountFocus.requestFocus(),
                serverError: _nameError,
                onChanged: (_) {
                  if (_nameError != null) setState(() => _nameError = null);
                },
              ),
              gap,
              RindeMoneyField(
                value: _amount,
                onChanged: (raw) => setState(() {
                  _amount = raw;
                  _amountError = null;
                }),
                format: formatFor(region),
                label: amountLabel,
                semanticLabel: amountLabel,
                focusNode: _amountFocus,
                errorText: _amountError,
              ),
              gap,
              DebtDateField(
                label: t('Fecha de pago'),
                value: _date,
                firstIsToday: true,
                focusNode: _dateFocus,
                error: _dateError,
                onChanged: (date) => setState(() {
                  _date = date;
                  _dateError = null;
                }),
              ),
              const SizedBox(height: RindeSpace.s2),
              RindeCheckboxField(
                initialValue: _repeats,
                semanticLabel: t('Se repite cada mes'),
                label: Text(t('Se repite cada mes')),
                onChanged: (value) => setState(() {
                  _repeats = value;
                  _dateError = null;
                }),
              ),
              gap,
              RindeButton(label: t('Guardar pago'), onPressed: _save),
              if (item != null) ...[
                const SizedBox(height: RindeSpace.s2),
                ConfirmInline(
                  label: t('Eliminar pago'),
                  question: t('¿Quitar este pago de tu lista?'),
                  confirmLabel: t('Sí, eliminar'),
                  cancelLabel: t('Cancelar'),
                  errorText: (_) => '',
                  onConfirm: () async {
                    _controller.removeItem(item.key);
                    Navigator.of(context).pop();
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
