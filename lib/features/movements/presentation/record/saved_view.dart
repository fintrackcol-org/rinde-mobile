import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../auth/application/session_controller.dart';
import '../../../home/application/home_providers.dart';
import '../../../home/data/home_models.dart';
import '../../../home/domain/home_dates.dart';
import '../../../home/presentation/widgets/home_money.dart';
import '../../../../core/region/region_provider.dart';
import '../../../money/application/money_providers.dart' show moneyProfileProvider;
import '../../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../../plan/application/plan_providers.dart';
import '../../application/movement_saver.dart';
import '../../application/movements_controller.dart';
import '../../domain/movement.dart';
import '../list/movement_row.dart' show movementErrorText;
import '../widgets/reflection_pickers.dart';
import '../widgets/attachments_panel.dart' show attachedText;

const _onViolet = RindeBrand.white;

/// El presupuesto de la categoría de un gasto en su mes: el mismo estado que el servidor manda como
/// `alert` en POST y PUT /transactions (getTransactionAlert). null si no es gasto, no tiene categoría,
/// está pendiente o esa categoría no tiene presupuesto.
BudgetStatus? movementBudget(WidgetRef ref, Movement m) {
  final category = m.category;
  if (m.pending || m.isIncome || category == null) return null;
  return ref
      .watch(budgetsMonthProvider((ref.watch(accountProvider), m.date.substring(0, 7))))
      .value
      ?.where((b) => b.category == category)
      .firstOrNull;
}

final _box = RindeBrand.white.withValues(alpha: 0.15);

/// «Gasto guardado» / «Ingreso guardado» (el cierre de Anotar.jsx): lo anotado, el saldo de ahora,
/// cuánto queda en el presupuesto de la categoría (o la categoría que eligió la IA), la alerta de
/// presupuesto, «¿Cómo te sentiste?» y «Volver al inicio» / «Anotar otro». Las cifras son del
/// servidor y llegan después: «listo» no las espera.
class SavedView extends ConsumerWidget {
  const SavedView({super.key, required this.saved, required this.onAgain, this.attached});

  final Movement saved;
  final VoidCallback onAgain;

  /// Cómo quedó la subida de los soportes elegidos al anotar; null si no se eligió ninguno.
  final ({int uploaded, List<String> failed})? attached;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final account = ref.watch(accountProvider);
    final money = moneyOf(ref);
    final names = ref.watch(movementCategoriesProvider(account)).value?.names ?? const <String, String>{};
    final expense = !saved.isIncome;
    ref.watch(_feelingSnoozeProvider);
    final snoozed = ref.read(_feelingSnoozeProvider.notifier).active;
    final category = saved.category;
    final categoryName = category == null ? null : t(names[category] ?? category);

    // Saldo: el plan recién pedido (afterMovementChange lo invalida), nunca el de antes de guardar.
    final plan = saved.pending ? null : ref.watch(homePlanProvider(account));
    final balance = plan == null || plan.isLoading || !plan.hasValue ? null : plan.value!;
    // El saldo que dijo ya incluía lo de antes de ese día: el servidor no lo vuelve a contar.
    // shortcut: el día va en la zona del teléfono, no en la de la cuenta; si llegan a diferir, usar la
    // de la cuenta.
    final balanceAt = saved.pending ? null : ref.watch(moneyProfileProvider(account)).value?.balanceAt;
    final balanceDay = balanceAt == null ? null : DateTime.tryParse(balanceAt)?.toLocal();
    final beforeBalance = balanceDay != null && saved.date.compareTo(isoDay(balanceDay)) < 0;
    final month = saved.date.substring(0, 7);
    final budget = movementBudget(ref, saved);
    // «Te quedan» solo si el gasto es de este mes, como la web.
    final left = budget != null && month == isoMonth(ref.watch(todayProvider))
        ? (budget.amount - budget.consumed).clamp(0, double.infinity)
        : null;

    Widget row(String label, String value) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: RindeSpace.s2),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: RindeType.control.copyWith(color: _onViolet)),
            ),
            const SizedBox(width: RindeSpace.s4),
            MoneyText(
              value,
              money: money,
              style: RindeType.lead.w(FontWeight.w600).copyWith(color: _onViolet),
            ),
          ],
        ),
      ),
    );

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
        if (balance case MoneyPlan(ready: true, money: final m)) row(t('Tu saldo ahora'), money(m)),
        // Solo una posible razón: el servidor descuenta lo anterior al saldo según el perfil, y la app no lo sabe.
        if (beforeBalance)
          Padding(
            padding: const EdgeInsets.only(bottom: RindeSpace.s4),
            child: Text(
              t(
                'Si tu saldo no cambió, es porque este movimiento es de antes del {day}, cuando nos dijiste cuánto tenías.',
                {'day': dayAndMonth(isoDay(balanceDay), ref.watch(appRegionProvider))},
              ),
              style: RindeType.control.copyWith(color: _onViolet),
            ),
          ),
        if (left != null)
          row('${t('Te quedan en')} $categoryName', money(left))
        else if (categoryName != null)
          row(saved.source == 'ia' ? t('Categoría (sugerida por IA)') : t('Categoría'), categoryName),
      ],
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: RindeBrand.violet,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.all(RindeSpace.s4),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - RindeSpace.s4 * 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: RindeSpace.s6),
                        Container(
                          width: 64,
                          height: 64,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: RindeBrand.white, shape: BoxShape.circle),
                          child: const RindeIcon(RindeIcons.checkBold, size: 32, color: RindeBrand.violet),
                        ),
                        const SizedBox(height: RindeSpace.s6),
                        Semantics(
                          liveRegion: true,
                          header: true,
                          child: Text(
                            expense ? t('Gasto guardado') : t('Ingreso guardado'),
                            style: RindeType.display.copyWith(color: _onViolet),
                          ),
                        ),
                        const SizedBox(height: RindeSpace.s2),
                        MoneyText(
                          '${saved.description} · ${money(saved.amount)}',
                          money: money,
                          style: RindeType.lead.copyWith(color: _onViolet),
                        ),
                        // Sin conexión aún no tiene id en el servidor: no hay qué abrir.
                        if (!saved.pending)
                          RindeTextLink(
                            label: t('Cambiar'),
                            color: _onViolet,
                            onPressed: () => context.pushReplacement(Routes.editMovement(saved.id)),
                          ),
                        if (rows.isNotEmpty) ...[
                          const SizedBox(height: RindeSpace.s8),
                          DecoratedBox(
                            decoration: BoxDecoration(color: _box, borderRadius: RindeRadius.brX2),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4),
                              child: Column(
                                children: [
                                  for (final (i, r) in rows.indexed) ...[
                                    if (i > 0)
                                      Divider(height: 1, color: RindeBrand.white.withValues(alpha: 0.3)),
                                    r,
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (attached case final a?) ...[
                          const SizedBox(height: RindeSpace.s4),
                          Semantics(
                            liveRegion: a.failed.isNotEmpty,
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: _box, borderRadius: RindeRadius.brX2),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: RindeSpace.s4,
                                  vertical: RindeSpace.s3,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 2),
                                      child: RindeIcon(
                                        RindeIcons.paperclip,
                                        size: 16,
                                        color: RindeBrand.white,
                                      ),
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
                          ),
                        ],
                        if (budget != null && budget.level != BudgetLevel.none) ...[
                          const SizedBox(height: RindeSpace.s4),
                          BudgetAlertNote(budget: budget, categoryName: categoryName),
                        ],
                        // Solo con el gasto ya en el servidor (sin conexión aún no tiene id) y si hoy no
                        // dijo «Ahora no».
                        if (expense && !saved.pending && !snoozed) ...[
                          const SizedBox(height: RindeSpace.s4),
                          _FeelingPrompt(movement: saved),
                        ],
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: RindeSpace.s8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: RindeSpace.s2,
                        children: [
                          RindeButton(
                            label: t('Volver al inicio'),
                            variant: RindeButtonVariant.onBrand,
                            size: RindeButtonSize.lg,
                            onPressed: () => context.go(Routes.app),
                          ),
                          TextButton(
                            onPressed: onAgain,
                            style: TextButton.styleFrom(
                              foregroundColor: _onViolet,
                              minimumSize: const Size.fromHeight(RindeSize.buttonLg),
                              textStyle: RindeType.buttonLg,
                            ),
                            child: Text(t('Anotar otro')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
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

/// «¿Cómo te sentiste?» del cierre (FeelingPrompt.jsx): opcional, «Ahora no» la quita por hoy. Elegir
/// una cara la guarda de una vez; tocarla otra vez la quita. Si falla, vuelve a como estaba. El tipo de
/// gasto (Kakeibo) es el segundo paso: aparece cuando ya se guardó una cara.
class _FeelingPrompt extends ConsumerStatefulWidget {
  const _FeelingPrompt({required this.movement});

  final Movement movement;

  @override
  ConsumerState<_FeelingPrompt> createState() => _FeelingPromptState();
}

class _FeelingPromptState extends ConsumerState<_FeelingPrompt> {
  late Movement _current = widget.movement;
  late String? _emotion = widget.movement.emotion;
  late String? _kakeibo = widget.movement.kakeibo;
  // Una vez a la vista, el segundo paso se queda aunque se quite la cara (no salta la pantalla).
  late bool _second = widget.movement.emotion != null || widget.movement.kakeibo != null;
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
          if (emotion != null) _second = true;
        });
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
    final chosen = kEmotions.where((e) => e.$1 == _emotion).firstOrNull;
    return DecoratedBox(
      decoration: BoxDecoration(color: _box, borderRadius: RindeRadius.brX2),
      child: Padding(
        padding: const EdgeInsets.all(RindeSpace.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      t('¿Cómo te sentiste?'),
                      style: RindeType.lead.w(FontWeight.w600).copyWith(color: _onViolet),
                    ),
                  ),
                ),
                TextButton.icon(
                  // Silencia el día solo a quien no quiso responder; si ya eligió cara, cierra solo este.
                  onPressed: _emotion == null
                      ? ref.read(_feelingSnoozeProvider.notifier).snooze
                      : () => setState(() => _closed = true),
                  style: TextButton.styleFrom(
                    foregroundColor: _onViolet.withValues(alpha: 0.8),
                    minimumSize: const Size(44, 44),
                  ),
                  icon: RindeIcon(RindeIcons.x, size: 16, color: _onViolet.withValues(alpha: 0.8)),
                  label: Text(t('Ahora no'), style: RindeType.control),
                ),
              ],
            ),
            const SizedBox(height: RindeSpace.s3),
            EmotionPicker(
              value: _emotion,
              onChanged: (e) => _pick(emotion: e, kakeibo: _kakeibo),
              enabled: !_saving,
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
                        : chosen == null
                        ? ''
                        : t('Anotado como «{label}». Lo verás en tu reflexión de la semana.', {
                            'label': t(chosen.$2),
                          })),
                style: RindeType.meta.copyWith(color: _onViolet.withValues(alpha: 0.85)),
              ),
            ),
            // El Kakeibo salió del formulario: segundo paso, opcional, después de la cara.
            if (_second) ...[
              const SizedBox(height: RindeSpace.s4),
              Semantics(
                header: true,
                child: Text.rich(
                  TextSpan(
                    text: t('¿Qué tipo de gasto fue?'),
                    children: [
                      TextSpan(
                        text: ' ${t('(opcional)')}',
                        style: RindeType.meta.copyWith(color: _onViolet),
                      ),
                    ],
                  ),
                  style: RindeType.control.w(FontWeight.w600).copyWith(color: _onViolet),
                ),
              ),
              const SizedBox(height: RindeSpace.s2),
              KakeiboChips(
                value: _kakeibo,
                onChanged: (k) => _pick(emotion: _emotion, kakeibo: k),
                enabled: !_saving,
                light: true,
              ),
              const SizedBox(height: RindeSpace.s2),
              // La pista del grupo elegido, como la tenía el formulario.
              Semantics(
                liveRegion: true,
                child: Text(
                  t(
                    kKakeibo.where((k) => k.$1 == _kakeibo).firstOrNull?.$3 ??
                        'Necesidad, deseo, cultura o imprevisto: te ayuda a ver en qué podrías ahorrar.',
                  ),
                  style: RindeType.meta.copyWith(color: _onViolet),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
