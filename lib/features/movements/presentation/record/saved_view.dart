import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_done_view.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../auth/application/session_controller.dart';
import '../../../home/application/home_providers.dart';
import '../../../home/data/home_models.dart';
import '../../../home/domain/home_dates.dart';
import '../../../home/presentation/widgets/home_money.dart';
import '../../../onboarding/data/onboarding_repository.dart' show welcomeStatusProvider;
import '../../../../core/region/region_provider.dart';
import '../../../money/application/money_providers.dart' show moneyProfileProvider;
import '../../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../../plan/application/plan_providers.dart';
import '../../application/movement_saver.dart';
import '../../application/movements_controller.dart';
import '../../domain/movement.dart';
import '../list/movement_dates.dart' show relativeDayInline;
import '../list/movement_row.dart' show movementErrorText;
import '../widgets/reflection_pickers.dart';
import '../widgets/attachments_panel.dart' show attachedText;

const _onViolet = RindeBrand.white;

/// Los presupuestos del mes de un gasto, si aplica: null si no es gasto, no tiene categoría o está
/// pendiente (sin conexión la alerta la daría el servidor).
AsyncValue<List<BudgetStatus>>? _monthBudgets(WidgetRef ref, Movement m) =>
    m.pending || m.isIncome || m.category == null
    ? null
    : ref.watch(budgetsMonthProvider((ref.watch(accountProvider), m.date.substring(0, 7))));

/// El presupuesto de la categoría de un gasto en su mes: el mismo estado que el servidor manda como
/// `alert` en POST y PUT /transactions (getTransactionAlert). null si no es gasto, no tiene categoría,
/// está pendiente, esa categoría no tiene presupuesto o la cifra nueva aún no llega (tras guardar se
/// vuelve a pedir: nunca se muestra la de antes).
BudgetStatus? movementBudget(WidgetRef ref, Movement m) {
  final budgets = _monthBudgets(ref, m);
  if (budgets == null || budgets.isLoading || budgets.hasError) return null;
  return budgets.value?.where((b) => b.category == m.category).firstOrNull;
}

/// «Gasto guardado» / «Ingreso guardado» (el cierre de Anotar.jsx), nivel 1 de las confirmaciones: lo
/// anotado, el saldo de ahora, cuánto queda en el presupuesto de la categoría (o la categoría que eligió
/// la IA), la alerta de presupuesto, «¿Cómo te sentiste?» y «Volver al inicio» / «Anotar otro». Las
/// cifras son del servidor y llegan después: mientras tanto se ve el bloque de carga.
class SavedView extends ConsumerStatefulWidget {
  const SavedView({super.key, required this.saved, required this.onAgain, this.attached, this.onUndo});

  final Movement saved;
  final VoidCallback onAgain;

  /// «Deshacer»: borra lo guardado y vuelve al formulario lleno. null: no se ofrece (sin conexión o con
  /// soportes). Si falla, lanza el error y la pantalla lo muestra.
  final Future<void> Function()? onUndo;

  /// Cómo quedó la subida de los soportes elegidos al anotar; null si no se eligió ninguno.
  final ({int uploaded, List<String> failed})? attached;

  @override
  ConsumerState<SavedView> createState() => _SavedViewState();
}

class _SavedViewState extends ConsumerState<SavedView> {
  final _balance = BalanceNow();
  bool _budgetsSeen = false;
  bool _undoing = false;
  String? _undoError;

  /// Ya respondió la pregunta del cierre: deshacer también lo borra, y se avisa antes.
  bool _reflected = false;

  /// La única pregunta opcional de este gasto (o ninguna), decidida una vez al abrir el cierre.
  late final ReflectionAsk _ask = _decideAsk();

  ReflectionAsk _decideAsk() {
    final saved = widget.saved;
    // Sin id del servidor no hay dónde guardarla; un ingreso nunca la lleva.
    if (saved.isIncome || saved.pending) return ReflectionAsk.none;
    // El primer gasto de la persona no se interroga. Sin saber si lo es (el estado aún no llegó), se
    // pregunta por turno: en la app el Inicio ya lo trajo.
    final account = ref.read(accountProvider);
    final status = ref.read(welcomeStatusProvider(account).exists)
        ? ref.read(welcomeStatusProvider(account)).value
        : null;
    if (status != null && !status.hasTransactions) return ReflectionAsk.none;
    return ref.read(reflectionTurnProvider).take();
  }

  Future<void> _undo(Future<void> Function() undo) async {
    if (_undoing) return;
    final t = ref.read(trProvider);
    setState(() {
      _undoing = true;
      _undoError = null;
    });
    try {
      await undo();
    } on Object catch (e) {
      if (mounted) setState(() => _undoError = movementErrorText(e, t));
    } finally {
      if (mounted) setState(() => _undoing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.saved;
    final t = ref.watch(trProvider);
    final account = ref.watch(accountProvider);
    final money = moneyOf(ref);
    final names = ref.watch(movementCategoriesProvider(account)).value?.names ?? const <String, String>{};
    final expense = !saved.isIncome;
    ref.watch(_feelingSnoozeProvider);
    final snoozed = ref.read(_feelingSnoozeProvider.notifier).active;
    final category = saved.category;
    final categoryName = category == null ? null : t(names[category] ?? category);

    final today = ref.watch(todayProvider);
    final month = saved.date.substring(0, 7);
    final budgets = _monthBudgets(ref, saved);
    if (budgets != null && !budgets.isLoading && !budgets.hasError) _budgetsSeen = true;
    final budget = _budgetsSeen ? budgets?.value?.where((b) => b.category == category).firstOrNull : null;
    // «Te quedan» solo si el gasto es de este mes, como la web.
    final left = budget != null && month == isoMonth(today)
        ? (budget.amount - budget.consumed).clamp(0, double.infinity)
        : null;

    Widget amount(String value) => MoneyText(value, money: money, style: RindeDoneRow.valueStyle);

    final rows = <Widget>[
      if (saved.pending)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: RindeSpace.s4),
          child: Text(
            t('Guardado sin conexión. Se sincronizará cuando vuelva internet.'),
            style: RindeType.control.copyWith(color: _onViolet),
          ),
        )
      else ...[
        ..._balance.rows(ref, saved.date),
        if (left != null)
          RindeDoneRow(label: '${t('Te quedan en')} $categoryName', value: amount(money(left)))
        else
          // Si la IA no pudo clasificarlo, se dice: así se sabe que hay que elegirla con «Cambiar».
          RindeDoneRow(
            label: saved.source == 'ia' ? t('Categoría (sugerida por IA)') : t('Categoría'),
            value: Text(categoryName ?? t('Sin clasificar'), style: RindeDoneRow.valueStyle),
          ),
      ],
    ];

    // Mientras se deshace, atrás tampoco saca: el resultado del borrado tiene que verse aquí.
    return PopScope(
      canPop: !_undoing,
      child: RindeDoneView(
        title: switch ((expense, saved.pending)) {
          (true, false) => t('Gasto guardado'),
          (true, true) => t('Gasto guardado en tu celular'),
          (false, false) => t('Ingreso guardado'),
          (false, true) => t('Ingreso guardado en tu celular'),
        },
        pending: saved.pending,
        // Vibra al confirmar, pero no si el gasto prendió una alerta del presupuesto: no se celebra pasarse.
        // Primero isLoading: al recargar tras un error, el estado tiene error y carga a la vez.
        haptic: budgets == null
            ? true
            : _budgetsSeen
            ? (budget?.level ?? BudgetLevel.none) == BudgetLevel.none
            : budgets.isLoading
            ? null
            : true,
        summary: [
          MoneyText(
            // El día solo si no es hoy: lo de ayer se confirma con su fecha.
            [
              saved.description,
              money(saved.amount),
              if (saved.date != isoDay(today))
                relativeDayInline(saved.date, today, ref.watch(appRegionProvider), t),
            ].join(' · '),
            money: money,
            style: RindeType.lead.copyWith(color: _onViolet),
          ),
          // Sin conexión aún no tiene id en el servidor: no hay qué abrir ni qué borrar.
          if (!saved.pending)
            Wrap(
              spacing: RindeSpace.s5,
              children: [
                RindeTextLink(
                  label: t('Cambiar'),
                  color: _onViolet,
                  onPressed: _undoing ? null : () => context.pushReplacement(Routes.editMovement(saved.id)),
                ),
                if (widget.onUndo case final undo?)
                  RindeTextLink(
                    label: _undoing ? t('Deshaciendo…') : t('Deshacer'),
                    color: _onViolet,
                    onPressed: _undoing ? null : () => _undo(undo),
                  ),
              ],
            ),
          if (widget.onUndo != null && _reflected && _undoError == null)
            Text(
              t('Deshacer también borra cómo te sentiste.'),
              style: RindeType.meta.copyWith(color: RindeBrand.onVioletMuted),
            ),
          if (_undoError case final error?)
            Semantics(
              liveRegion: true,
              child: Text(error, style: RindeType.control.copyWith(color: _onViolet)),
            ),
        ],
        rows: rows,
        notes: [
          if (widget.attached case final a?)
            Semantics(
              liveRegion: a.failed.isNotEmpty,
              child: RindeDoneBox(
                padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: RindeIcon(RindeIcons.paperclip, size: 16, color: RindeBrand.white),
                    ),
                    const SizedBox(width: RindeSpace.s2),
                    Expanded(
                      child: Text(
                        attachedText(a, t),
                        style: RindeType.lead.copyWith(color: RindeBrand.white),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (budget != null && budget.level != BudgetLevel.none)
            BudgetAlertNote(budget: budget, categoryName: categoryName),
          // Solo con el gasto ya en el servidor (sin conexión aún no tiene id) y si hoy no dijo «Ahora no».
          if (_ask != ReflectionAsk.none && !snoozed)
            _FeelingPrompt(
              kind: _ask,
              movement: saved,
              locked: _undoing,
              onSaved: (m) => setState(() => _reflected = m.emotion != null || m.kakeibo != null),
            ),
        ],
        // Mientras se deshace no se sale: el formulario lleno o el error tienen que verse aquí.
        primary: (label: t('Volver al inicio'), onPressed: _undoing ? null : () => context.go(Routes.app)),
        secondary: (label: t('Anotar otro'), onPressed: _undoing ? null : widget.onAgain),
      ),
    );
  }
}

/// «Tu saldo ahora» de una pantalla de nivel 1: el plan recién pedido (quien guardó ya lo invalidó),
/// nunca el de antes de guardar. Manda la primera respuesta: antes no se muestra ninguna cifra vieja;
/// las recargas siguientes (tocar una cara vuelve a pedir todo) dejan a la vista lo ya confirmado.
class BalanceNow {
  bool _seen = false;

  /// La fila (el bloque de carga mientras llega; sin fila si falló o aún no hay saldo) y, si [date] es
  /// de antes del día en que dijo su saldo, por qué puede no haber cambiado. [payment]: lo guardado es un
  /// pago de tarjeta, que no es un movimiento.
  List<Widget> rows(WidgetRef ref, String date, {bool payment = false}) {
    final t = ref.watch(trProvider);
    final account = ref.watch(accountProvider);
    final money = moneyOf(ref);
    final plan = ref.watch(homePlanProvider(account));
    if (!plan.isLoading && !plan.hasError) _seen = true;
    // El saldo que dijo ya incluía lo de antes de ese día: el servidor no lo vuelve a contar.
    // shortcut: el día va en la zona del teléfono, no en la de la cuenta; si llegan a diferir, usar la
    // de la cuenta.
    final balanceAt = ref.watch(moneyProfileProvider(account)).value?.balanceAt;
    final balanceDay = balanceAt == null ? null : DateTime.tryParse(balanceAt)?.toLocal();
    return [
      if (!_seen && plan.isLoading)
        RindeDoneRow(label: t('Tu saldo ahora'))
      else if (plan.value case MoneyPlan(ready: true, money: final m) when _seen)
        RindeDoneRow(
          label: t('Tu saldo ahora'),
          value: MoneyText(money(m), money: money, style: RindeDoneRow.valueStyle),
        ),
      // Solo una posible razón: el servidor descuenta lo anterior al saldo según el perfil, y la app no lo sabe.
      if (balanceDay != null && date.compareTo(isoDay(balanceDay)) < 0)
        Padding(
          padding: const EdgeInsets.only(bottom: RindeSpace.s4),
          child: Text(
            payment
                ? t(
                    'Si tu saldo no cambió, es porque este pago es de antes del {day}, cuando nos dijiste cuánto tenías.',
                    {'day': dayAndMonth(isoDay(balanceDay), ref.watch(appRegionProvider))},
                  )
                : t(
                    'Si tu saldo no cambió, es porque este movimiento es de antes del {day}, cuando nos dijiste cuánto tenías.',
                    {'day': dayAndMonth(isoDay(balanceDay), ref.watch(appRegionProvider))},
                  ),
            style: RindeType.control.copyWith(color: _onViolet),
          ),
        ),
    ];
  }
}

/// «Cerca del límite» / «Presupuesto superado» / «Ya usaste todo tu presupuesto» (BudgetAlert.jsx,
/// RN-04): llevas el N % del presupuesto de la categoría este mes. Va sobre una tarjeta clara para
/// leerse sobre el violeta.
class BudgetAlertNote extends ConsumerWidget {
  const BudgetAlertNote({super.key, required this.budget, this.categoryName});

  final BudgetStatus budget;
  final String? categoryName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final exceeded = budget.displayLevel == BudgetLevel.exceeded;
    // Gastó exactamente el límite: no se pasó, pero ya no le queda (isAtLimit de la web).
    final atLimit = budget.level == BudgetLevel.exceeded && !exceeded;
    final color = exceeded ? p.negative : p.caution;
    final title = exceeded
        ? t('Presupuesto superado')
        : atLimit
        ? t('Ya usaste todo tu presupuesto')
        : t('Cerca del límite');
    // Hasta 2 decimales, con el separador de la región (numberLocale de la web).
    final rounded = (budget.percentage * 100).round() / 100;
    final percent = (rounded == rounded.truncate() ? '${rounded.truncate()}' : '$rounded').replaceAll(
      '.',
      moneyOf(ref).format.decimal,
    );
    final of = categoryName == null ? '' : ' de $categoryName';
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: RindeRadius.brXl,
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(RindeSpace.s3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: RindeSpace.s3,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: RindeIcon(
                  exceeded ? RindeIcons.octagonAlert : RindeIcons.triangleAlert,
                  size: 20,
                  color: color,
                ),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$title. ',
                        style: TextStyle(fontWeight: FontWeight.w600, color: color),
                      ),
                      TextSpan(
                        text:
                            '${t('Llevas el')} $percent '
                            '${t('% del presupuesto')}$of ${t('de este mes.')}',
                      ),
                    ],
                  ),
                  style: RindeType.small.copyWith(color: p.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «Ahora no» en «Gasto guardado»: no vuelve a preguntar hasta el día siguiente, para que quien anota
/// varios gastos seguidos no vea la pregunta en cada uno. Vive en memoria (cerrar la app lo reinicia)
/// y se borra al cambiar de cuenta.
class _FeelingSnooze extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    ref.watch(accountProvider.select((s) => s?.user.id));
    return null;
  }

  DateTime _today() {
    final now = ref.read(clockProvider)();
    return DateTime(now.year, now.month, now.day);
  }

  void snooze() => state = _today();

  bool get active => state == _today();
}

final _feelingSnoozeProvider = NotifierProvider<_FeelingSnooze, DateTime?>(_FeelingSnooze.new);

/// Qué pregunta opcional lleva el cierre de un gasto.
enum ReflectionAsk { none, feeling, kakeibo }

/// El turno de las preguntas del cierre: como máximo UNA por gasto, y nunca en dos gastos seguidos
/// (pregunta de cara, nada, Kakeibo, nada…). Vive en memoria (cerrar la app lo reinicia) y se borra
/// al cambiar de cuenta.
class ReflectionTurn {
  /// Cuántos gastos con id ya tomaron turno. Mutable a propósito: se toma al abrir el cierre, en pleno
  /// dibujo, donde un proveedor con estado no se puede cambiar.
  int taken = 0;

  /// La pregunta que toca en este gasto; el siguiente gasto ya no pregunta.
  ReflectionAsk take() => switch (taken++ % 4) {
    0 => ReflectionAsk.feeling,
    2 => ReflectionAsk.kakeibo,
    _ => ReflectionAsk.none,
  };
}

final reflectionTurnProvider = Provider<ReflectionTurn>((ref) {
  ref.watch(accountProvider.select((s) => s?.user.id));
  return ReflectionTurn();
});

/// «¿Cómo te sentiste?» o «¿Qué representó esta compra para ti?» del cierre (FeelingPrompt.jsx): opcional, «Ahora no» la quita por hoy. Elegir
/// una opción la guarda de una vez; tocarla otra vez la quita. Si falla, vuelve a como estaba.
class _FeelingPrompt extends ConsumerStatefulWidget {
  const _FeelingPrompt({
    required this.kind,
    required this.movement,
    required this.onSaved,
    this.locked = false,
  });

  /// Cuál de las dos preguntas es (nunca [ReflectionAsk.none]).
  final ReflectionAsk kind;
  final Movement movement;

  /// Lo guardado tras elegir o quitar una cara o el tipo de gasto.
  final ValueChanged<Movement> onSaved;

  /// Se está deshaciendo: no se responde sobre un gasto que se borra.
  final bool locked;

  @override
  ConsumerState<_FeelingPrompt> createState() => _FeelingPromptState();
}

class _FeelingPromptState extends ConsumerState<_FeelingPrompt> {
  late Movement _current = widget.movement;
  late String? _emotion = widget.movement.emotion;
  late String? _kakeibo = widget.movement.kakeibo;
  bool _closed = false;
  bool _saving = false;
  String? _error;

  /// Guarda la cara o el Kakeibo sobre el gasto ya guardado (por su id: nunca crea otro).
  Future<void> _pick({required String? emotion, required String? kakeibo}) async {
    if (_saving) return;
    final t = ref.read(trProvider);
    final before = _current;
    setState(() {
      _emotion = emotion;
      _kakeibo = kakeibo;
      _saving = true;
      _error = null;
    });
    try {
      final saved = await ref
          .read(movementSaverProvider)
          .update(
            before.id,
            MovementInput.of(before).withReflection(emotion: emotion, kakeibo: kakeibo),
            from: before,
          );
      if (mounted) {
        setState(() {
          _current = saved;
        });
        widget.onSaved(saved);
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _emotion = before.emotion;
          _kakeibo = before.kakeibo;
          _error = movementErrorText(e, t);
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    final t = ref.watch(trProvider);
    final feeling = widget.kind == ReflectionAsk.feeling;
    final chosen = kEmotions.where((e) => e.$1 == _emotion).firstOrNull;
    final enabled = !_saving && !widget.locked;
    final hint = feeling
        ? (chosen == null
              ? ''
              : t('Anotado como «{label}». Lo verás en tu reflexión de la semana.', {'label': t(chosen.$2)}))
        : t(
            kKakeibo.where((k) => k.$1 == _kakeibo).firstOrNull?.$3 ??
                'Necesidad, deseo, cultura o imprevisto: te ayuda a ver en qué podrías ahorrar.',
          );
    return RindeDoneBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    feeling ? t('¿Cómo te sentiste?') : t('¿Qué representó esta compra para ti?'),
                    style: RindeType.lead.w(FontWeight.w600).copyWith(color: _onViolet),
                  ),
                ),
              ),
              RindeTextLink(
                button: true,
                label: t('Ahora no'),
                leading: RindeIcons.x,
                color: RindeBrand.onVioletMuted,
                style: RindeType.control,
                // Silencia el día solo a quien no quiso responder; si ya eligió, cierra solo este.
                onPressed: widget.locked
                    ? null
                    : (feeling ? _emotion : _kakeibo) == null
                    ? ref.read(_feelingSnoozeProvider.notifier).snooze
                    : () => setState(() => _closed = true),
              ),
            ],
          ),
          const SizedBox(height: RindeSpace.s3),
          if (feeling)
            EmotionPicker(
              value: _emotion,
              onChanged: (e) => _pick(emotion: e, kakeibo: _kakeibo),
              enabled: enabled,
              light: true,
            )
          else
            KakeiboChips(
              value: _kakeibo,
              onChanged: (k) => _pick(emotion: _emotion, kakeibo: k),
              enabled: enabled,
              light: true,
            ),
          const SizedBox(height: RindeSpace.s3),
          Semantics(
            liveRegion: true,
            child: Text(
              _error ??
                  // Si se cayó la red al tocar, la respuesta quedó en la cola: decirlo, no «Anotado».
                  (_current.pending
                      ? t('Guardado sin conexión. Se sincronizará cuando vuelva internet.')
                      : hint),
              style: RindeType.meta.copyWith(color: feeling ? RindeBrand.onVioletMuted : _onViolet),
            ),
          ),
        ],
      ),
    );
  }
}
