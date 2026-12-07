import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_money_field.dart';
import '../../../../design/widgets/rinde_segmented.dart';
import '../../../debts/presentation/widgets/debt_date_field.dart';
import '../../../movements/presentation/record/movement_form.dart' show ChoiceChipButton;
import '../../../../design/widgets/rinde_spinner.dart';
import '../../../../design/widgets/rinde_text_field.dart';
import '../../../home/application/home_providers.dart' show todayProvider;
import '../../../home/data/home_models.dart' show readMoney;
import '../../../home/domain/home_dates.dart';
import '../../../notifications/application/push_controller.dart';
import '../../../onboarding/domain/commitments.dart';
import '../../application/money_writer.dart';
import '../../data/money_models.dart';
import '../../domain/commitment_rules.dart' show commitmentFrequencyLabel, commitmentOccurrences;
import 'paid_button.dart' show moneyErrorText;
import '../../../../design/widgets/rinde_sheet.dart';
import 'reminder_block.dart';

/// Abre «Nuevo pago» o, con [commitment], «Editar pago». Devuelve el aviso para la pantalla con su tono:
/// lo guardado (nivel 2 del Punto 9) o el pago que cambió en otro lado y se está recargando; null si se
/// canceló o ya no existe. [date] (AAAA-MM-DD) precarga uno nuevo: su día, su
/// mes si se vuelve anual y la fecha si se vuelve de fecha (el «Agregar a este día» del Calendario).
Future<(String, RindeBannerTone)?> showCommitmentSheet(
  BuildContext context, {
  Commitment? commitment,
  String? date,
}) => showRindeSheet<(String, RindeBannerTone)>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => CommitmentSheet(commitment: commitment, date: date),
);

/// El formulario de un pago fijo o suscripción (CommitmentDialog de MiPlata.jsx) con «Avisarme»: uno
/// nuevo nace con «1 día antes» por notificación; al editar se ve y se cambia el aviso que tenga.
class CommitmentSheet extends ConsumerStatefulWidget {
  const CommitmentSheet({super.key, this.commitment, this.date});

  final Commitment? commitment;

  /// AAAA-MM-DD con que arranca uno nuevo.
  final String? date;

  @override
  ConsumerState<CommitmentSheet> createState() => _CommitmentSheetState();
}

class _CommitmentSheetState extends ConsumerState<CommitmentSheet> {
  /// Qué campo marca cada mensaje de readCommitment.
  static const _fieldOf = {
    'Escribe el nombre del pago.': 'name',
    'Escribe cuánto pagas por {cleanName}.': 'amount',
    'Escribe un día entre 1 y 31 para {cleanName}.': 'dayOfMonth',
    'Elige en qué mes se cobra {cleanName}.': 'month',
    'Escribe el segundo día (entre 1 y 31) de {cleanName}.': 'secondDay',
    'Los dos días de {cleanName} tienen que ser distintos.': 'secondDay',
    'Elige cuándo es el próximo pago de {cleanName}.': 'startDate',
    'Elige qué día pagas {cleanName}.': 'startDate',
  };

  late final _name = TextEditingController(text: widget.commitment?.name ?? '');
  late final _day = TextEditingController(
    text:
        '${widget.commitment?.dayOfMonth ?? (widget.date == null ? '' : int.parse(widget.date!.substring(8)))}',
  );
  late final _second = TextEditingController(text: '${widget.commitment?.secondDay ?? ''}');
  late String _amount = widget.commitment == null ? '' : '${readMoney(widget.commitment!.amount)}';
  late String _kind = widget.commitment?.kind ?? 'fixed';

  /// Tal como llegó: una desconocida se conserva (y se manda igual) sin poder cambiarla.
  late String _frequency = widget.commitment?.frequency ?? 'monthly';
  late final bool _unknown = CommitmentFrequency.fromWire(_frequency) == null;
  late int? _month =
      widget.commitment?.month ?? (widget.date == null ? null : int.parse(widget.date!.substring(5, 7)));

  /// Lo que muestra la fecha al abrir. En uno de cada semana o cada 15 días es el próximo cobro desde hoy
  /// (lo que pregunta el campo), no el primero guardado, que puede ser de hace meses.
  late final String? _shownStart = _nextStart();
  late String? _startDate = _shownStart;
  late Reminder _reminder = widget.commitment == null
      ? newPaymentReminder
      : widget.commitment!.reminder ?? (daysBefore: const <int>[], time: null, channel: 'push');
  final _focus = {for (final field in _fieldOf.values.toSet()) field: FocusNode()};

  String? _nextStart() {
    final c = widget.commitment;
    final start = c?.startDate;
    if (c == null || start == null) return start ?? widget.date;
    if (c.cadence != CommitmentFrequency.weekly && c.cadence != CommitmentFrequency.biweekly) return start;
    final today = ref.read(todayProvider);
    final from = isoDay(today);
    if (start.compareTo(from) >= 0) return start;
    return commitmentOccurrences(c, from, isoDay(DateTime(today.year, today.month, today.day + 15))).first;
  }

  /// La fecha que se manda: si no se tocó ni la frecuencia, la guardada. Correrla al próximo cobro
  /// quitaría los cobros de este mes ya pasados y cambiaría cuáles cuentan como pagados.
  String? get _sentStart => _startDate == _shownStart && _frequency == widget.commitment?.frequency
      ? widget.commitment?.startDate ?? _startDate
      : _startDate;

  /// Problema por campo (`name`, `amount`, `dayOfMonth`, `month`): local o del servidor.
  Map<String, String> _errors = const {};
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _day.dispose();
    _second.dispose();
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _clear(String field) {
    if (_errors.containsKey(field)) setState(() => _errors = {..._errors}..remove(field));
  }

  void _show(Map<String, String> errors, String? error) {
    setState(() {
      _errors = errors;
      _error = error;
    });
    if (errors.isNotEmpty) _focus[_fieldOf.values.firstWhere(errors.containsKey)]!.requestFocus();
  }

  Future<void> _save() async {
    if (_saving) return;
    final t = ref.read(trProvider);
    final read = readCommitment(
      CommitmentItem(
        key: 'pago',
        name: clipCommitmentName(_name.text),
        amount: _amount,
        dayOfMonth: _day.text.replaceAll(RegExp(r'\D'), ''),
        kind: _kind,
        frequency: _frequency,
        month: _month,
        startDate: _sentStart,
        secondDay: _second.text.replaceAll(RegExp(r'\D'), ''),
      ),
    );
    if (read.problem case final problem?) {
      _show({_fieldOf[problem.message]!: t(problem.message, problem.vars)}, null);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _errors = const {};
      _error = null;
    });
    final writer = ref.read(moneyWriterProvider);
    final opened = widget.commitment;
    // Sin días, null: el pago queda sin aviso (también quita el que tenía).
    final body = {...read.data!, 'reminder': reminderJson(_reminder)};
    try {
      if (opened == null) {
        await writer.createCommitment(body);
      } else {
        await writer.updateCommitment(opened, body);
      }
      // Si nunca se preguntó en este teléfono (dijo «Ahora no»), ahora sí: sin permiso el aviso no suena.
      if (_reminder.daysBefore.isNotEmpty && _reminder.channel != 'whatsapp') {
        unawaited(ref.read(pushControllerProvider).askFromSettings());
      }
      if (mounted) {
        final done = opened != null
            ? t('Cambios guardados.')
            : _kind == 'subscription'
            ? t('Suscripción creada.')
            : t('Pago fijo creado.');
        Navigator.of(context).pop((done, RindeBannerTone.confirm));
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      // Lo borraron o lo cambiaron en otro lado: la hoja se cierra y la lista ya se está recargando.
      if (opened != null && (e.status == 404 || e.code == ApiCodes.profileChanged)) {
        Navigator.of(context).pop(e.status == 404 ? null : (moneyErrorText(e, t), RindeBannerTone.error));
        return;
      }
      final fields = {
        for (final MapEntry(:key, :value) in e.fields.entries)
          if (_focus.containsKey(key)) key: t(value),
        // El nombre identifica el pago: el repetido se marca en su campo.
        if (e.code == 'COMMITMENT_EXISTS') 'name': moneyErrorText(e, t),
      };
      final unplaced = fields.isEmpty || e.fields.keys.any((key) => !_focus.containsKey(key));
      _show(fields, unplaced ? moneyErrorText(e, t) : null);
    } on Object catch (e) {
      if (mounted) _show(const {}, moneyErrorText(e, t));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Cambia la frecuencia; los errores de los campos que se van, también. En una semanal no se avisa 7
  /// días antes (sería el mismo día del cobro anterior).
  void _pick(CommitmentFrequency f) => setState(() {
    _frequency = f.wire;
    _errors = {..._errors}
      ..removeWhere((key, _) => const {'dayOfMonth', 'secondDay', 'startDate', 'month'}.contains(key));
    if (f == CommitmentFrequency.weekly && _reminder.daysBefore.contains(7)) {
      _reminder = (
        daysBefore: [..._reminder.daysBefore.where((d) => d != 7)],
        time: _reminder.time,
        channel: _reminder.channel,
      );
    }
  });

  Future<void> _delete() async {
    final deleted = await showRindeSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DeleteCommitmentSheet(commitment: widget.commitment!),
    );
    if (deleted == true && mounted) {
      final t = ref.read(trProvider);
      showRindeNotice(context, t('Pago fijo borrado.'));
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final editing = widget.commitment != null;
    final subscription = _kind == 'subscription';

    final amount = RindeMoneyField(
      value: _amount,
      onChanged: (raw) {
        _amount = raw;
        _clear('amount');
      },
      format: formatFor(region),
      label: t('Monto'),
      semanticLabel: t('Monto'),
      focusNode: _focus['amount'],
      errorText: _errors['amount'],
    );
    Widget dayField(String label, String field, TextEditingController controller, String hint) =>
        RindeTextField(
          label: label,
          controller: controller,
          hint: hint,
          keyboardType: TextInputType.number,
          maxLength: 2,
          focusNode: _focus[field],
          serverError: _errors[field],
          onChanged: (_) => _clear(field),
        );
    // En «Dos veces al mes» los ejemplos son la quincena de siempre: 15 y 30.
    final day = dayField(t('Día'), 'dayOfMonth', _day, _frequency == 'twice_monthly' ? '15' : '30');
    final cadence = CommitmentFrequency.fromWire(_frequency);
    // Con la letra agrandada (o en pantallas angostas) los dos días van uno debajo del otro.
    final twoDays = largeText(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              day,
              const SizedBox(height: RindeSpace.s4),
              dayField(t('Segundo día'), 'secondDay', _second, '30'),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: day),
              const SizedBox(width: RindeSpace.s3),
              Expanded(child: dayField(t('Segundo día'), 'secondDay', _second, '30')),
            ],
          );
    Widget date(String label) => DebtDateField(
      label: label,
      value: _startDate,
      enabled: !_saving,
      focusNode: _focus['startDate'],
      error: _errors['startDate'],
      onChanged: (date) => setState(() {
        _startDate = date;
        _errors = {..._errors}..remove('startDate');
      }),
    );
    // Solo los campos de la frecuencia elegida.
    final schedule = <Widget>[
      ...switch (cadence) {
        CommitmentFrequency.monthly || CommitmentFrequency.yearly => [day],
        CommitmentFrequency.twiceMonthly => [twoDays],
        CommitmentFrequency.weekly ||
        CommitmentFrequency.biweekly => [date(t('¿Cuándo es el próximo pago?'))],
        CommitmentFrequency.once => [date(t('¿Qué día?'))],
        // TEXTO NUEVO: una frecuencia de una versión más nueva se guarda como estaba.
        null => [
          Text(
            t(
              'Este pago se repite de una forma que esta versión de Rinde no conoce. Actualiza la app para cambiarla.',
            ),
            style: RindeType.small.copyWith(color: p.inkMuted),
          ),
        ],
      },
      if (cadence == CommitmentFrequency.yearly) ...[
        const SizedBox(height: RindeSpace.s4),
        _Label(t('Mes del cobro')),
        Semantics(
          label: t('Mes del cobro'),
          child: DropdownButtonFormField<int>(
            initialValue: _month,
            focusNode: _focus['month'],
            isExpanded: true,
            hint: Text(t('Elige el mes')),
            forceErrorText: _errors['month'],
            style: RindeType.body.copyWith(color: p.ink),
            dropdownColor: p.surface,
            decoration: InputDecoration(
              errorMaxLines: 3,
              errorStyle: RindeType.small.copyWith(color: p.negative),
              constraints: const BoxConstraints(minHeight: RindeSize.field),
              contentPadding: const EdgeInsetsDirectional.fromSTEB(RindeSpace.s4, 14, RindeSpace.s3, 14),
            ),
            items: [
              for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(monthName(m, region))),
            ],
            onChanged: _saving
                ? null
                : (m) => setState(() {
                    _month = m;
                    _clear('month');
                  }),
          ),
        ),
      ],
    ];

    return PopScope(
      // Mientras guarda no se cierra: el resultado tiene que verse.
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
                child: Text(
                  editing ? t('Editar pago') : t('Nuevo pago'),
                  style: RindeType.title.copyWith(color: p.ink),
                ),
              ),
              const SizedBox(height: RindeSpace.s4),
              _Label(t('¿Qué es?')),
              RindeSegmented<String>(
                semanticLabel: t('¿Qué es?'),
                options: {'fixed': t('Pago fijo'), 'subscription': t('Suscripción')},
                value: _kind,
                onChanged: _saving ? null : (kind) => setState(() => _kind = kind),
              ),
              const SizedBox(height: 6),
              Text(
                subscription
                    ? t('Un servicio que se cobra solo y puedes cancelar: Netflix, Spotify, iCloud.')
                    : t('Lo que pagas sí o sí: arriendo, internet, la cuota del carro.'),
                style: RindeType.small.copyWith(color: p.inkMuted),
              ),
              const SizedBox(height: RindeSpace.s4),
              RindeTextField(
                label: t('Nombre'),
                controller: _name,
                hint: subscription ? t('Netflix') : t('Arriendo'),
                maxLength: commitmentNameMax,
                textCapitalization: TextCapitalization.sentences,
                focusNode: _focus['name'],
                serverError: _errors['name'],
                onChanged: (_) => _clear('name'),
              ),
              const SizedBox(height: RindeSpace.s4),
              amount,
              const SizedBox(height: RindeSpace.s4),
              _Label(t('¿Cada cuánto?')),
              if (!_unknown) ...[
                // Píldoras sueltas, como «¿Cada cuánto?» de las cuentas.
                Semantics(
                  container: true,
                  label: t('¿Cada cuánto?'),
                  child: Wrap(
                    spacing: RindeSpace.s2,
                    runSpacing: RindeSpace.s2,
                    children: [
                      for (final f in CommitmentFrequency.values)
                        ChoiceChipButton(
                          pill: true,
                          label: commitmentFrequencyLabel(t, f),
                          selected: cadence == f,
                          onTap: _saving ? null : () => _pick(f),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: RindeSpace.s4),
              ],
              ...schedule,
              const SizedBox(height: RindeSpace.s5),
              ReminderBlock(
                value: _reminder,
                weekly: cadence == CommitmentFrequency.weekly,
                onChanged: _saving ? null : (reminder) => setState(() => _reminder = reminder),
              ),
              if (_error case final error?) ...[
                const SizedBox(height: RindeSpace.s4),
                RindeBanner(message: error),
              ],
              const SizedBox(height: RindeSpace.s5),
              RindeButton(
                label: t('Guardar pago'),
                loading: _saving,
                loadingLabel: t('Guardando…'),
                onPressed: _save,
              ),
              const SizedBox(height: RindeSpace.s2),
              RindeButton(
                label: t('Cancelar'),
                variant: RindeButtonVariant.ghost,
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
              ),
              if (editing) ...[
                const SizedBox(height: RindeSpace.s2),
                TextButton(
                  onPressed: _saving ? null : _delete,
                  style: TextButton.styleFrom(
                    foregroundColor: p.negative,
                    minimumSize: const Size.fromHeight(RindeSize.button),
                    textStyle: RindeType.bodyMedium,
                  ),
                  child: Text(t('Eliminar pago')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Etiqueta de un grupo del formulario (la que el lector ya oye en el control).
class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: RindeSpace.s2),
    child: ExcludeSemantics(
      child: Text(text, style: RindeType.label.copyWith(color: context.palette.inkLabel)),
    ),
  );
}

/// «¿Eliminar {name}?»: la web borra sin preguntar; aquí se confirma. Devuelve true si se borró. Si
/// falla, se queda abierta con el motivo y el pago sigue igual.
class DeleteCommitmentSheet extends ConsumerStatefulWidget {
  const DeleteCommitmentSheet({super.key, required this.commitment});

  final Commitment commitment;

  @override
  ConsumerState<DeleteCommitmentSheet> createState() => _DeleteCommitmentSheetState();
}

class _DeleteCommitmentSheetState extends ConsumerState<DeleteCommitmentSheet> {
  bool _removing = false;
  String? _error;

  Future<void> _remove() async {
    final t = ref.read(trProvider);
    setState(() => (_removing = true, _error = null));
    try {
      await ref.read(moneyWriterProvider).deleteCommitment(widget.commitment.id);
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => (_removing = false, _error = moneyErrorText(e, t)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return PopScope(
      canPop: !_removing,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s6, RindeSpace.s4, RindeSpace.s4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  // TEXTO NUEVO
                  t('¿Eliminar {name}?', {'name': widget.commitment.name}),
                  style: RindeType.title.copyWith(color: p.ink),
                ),
              ),
              const SizedBox(height: RindeSpace.s2),
              Text(
                // TEXTO NUEVO
                t('Se borra el pago y su aviso. Los gastos que ya anotaste no cambian.'),
                style: RindeType.small.copyWith(color: p.inkMuted),
              ),
              const SizedBox(height: RindeSpace.s4),
              if (_error case final error?) ...[
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(error, style: RindeType.small.copyWith(color: p.negative)),
                ),
                const SizedBox(height: RindeSpace.s3),
              ],
              FilledButton(
                onPressed: _removing ? null : _remove,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(RindeSize.buttonLg),
                  backgroundColor: p.negativeSolid,
                  foregroundColor: RindeBrand.white,
                  disabledBackgroundColor: p.negativeSolid.withValues(alpha: 0.6),
                  disabledForegroundColor: RindeBrand.white,
                  shape: const RoundedRectangleBorder(borderRadius: RindeRadius.brXl),
                  textStyle: RindeType.buttonLg,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: RindeSpace.s2,
                  children: [
                    if (_removing) const RindeSpinner(color: RindeBrand.white),
                    Flexible(child: Text(t('Eliminar pago'), textAlign: TextAlign.center)),
                  ],
                ),
              ),
              const SizedBox(height: RindeSpace.s2),
              RindeButton(
                label: t('Cancelar'),
                variant: RindeButtonVariant.ghost,
                onPressed: _removing ? null : () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
