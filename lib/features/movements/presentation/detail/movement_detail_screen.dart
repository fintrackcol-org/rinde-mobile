import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_spinner.dart';
import '../../../auth/application/session_controller.dart';
import '../../../cards/application/cards_providers.dart' show cardsProvider;
import '../../../home/application/home_providers.dart';
import '../../../home/presentation/widgets/home_money.dart';
import '../../../onboarding/presentation/demo_panel.dart';
import '../../../plan/application/plan_providers.dart';
import '../../../onboarding/presentation/widgets/onboarding_shell.dart';
import '../../application/movement_saver.dart';
import '../../application/movements_controller.dart';
import '../../../../core/network/api_exception.dart';
import '../../domain/movement.dart';
import '../list/movement_dates.dart';
import '../list/movement_row.dart';
import '../widgets/reflection_pickers.dart';
import '../../../../design/widgets/rinde_sheet.dart';
import '../widgets/attachments_panel.dart';
import '../widgets/linked_origin.dart';
import '../../data/attachments_repository.dart';

/// La copia que trajo la lista, sin crear la lista si no existe: con ella se ve y se edita sin conexión.
Movement? listedMovement(WidgetRef ref, String id) => ref.read(movementsControllerProvider.exists)
    ? ref.read(movementsControllerProvider).server.where((m) => m.id == id).firstOrNull
    : null;

/// Un movimiento (TransactionDetail.jsx): tipo y categoría, descripción, monto, cuándo y con qué se
/// pagó, en qué presupuesto cuenta, cómo se sintió y su grupo Kakeibo, y las acciones de editar y
/// eliminar. Siempre pide la versión del servidor; si falla y la
/// lista ya lo traía, muestra esa copia marcada como posiblemente desactualizada. Con un cambio hecho
/// sin conexión que aún espera, se ve como quedará.
class MovementDetailScreen extends ConsumerStatefulWidget {
  const MovementDetailScreen({super.key, required this.movementId});

  final String movementId;

  @override
  ConsumerState<MovementDetailScreen> createState() => _MovementDetailScreenState();
}

class _MovementDetailScreenState extends ConsumerState<MovementDetailScreen> {
  void _back() => context.canPop() ? context.pop() : context.go(Routes.movements);

  Future<void> _confirmDelete(Movement m, HomeMoney money) async {
    final deleted = await showRindeSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DeleteMovementSheet(movement: m, money: money),
    );
    // true a quien lo abrió (la lista): así muestra «Eliminado: …».
    if (deleted == true && mounted) context.canPop() ? context.pop(true) : context.go(Routes.movements);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final demo = ref.watch(sessionControllerProvider.select((s) => s.value?.session?.demo ?? false));
    final key = (ref.watch(accountProvider), widget.movementId);
    final async = ref.watch(movementDetailProvider(key));
    final money = HomeMoney(
      format: formatFor(ref.watch(appRegionProvider)),
      hidden: ref.watch(hiddenAmountsProvider),
      hiddenLabel: t('Monto oculto'),
    );
    // Con un 404 no se muestra ninguna copia (ni la anterior ni la de la lista): ya no existe.
    final gone = async.error is ApiException && (async.error! as ApiException).status == 404;
    // Si no, lo último del servidor se queda a la vista mientras se vuelve a pedir.
    final fresh = gone ? null : async.value;
    final fallback = fresh == null && async.hasError && !gone ? listedMovement(ref, widget.movementId) : null;
    // Una edición sin conexión que espera se ve como quedará; una rechazada no tapa la del servidor.
    final queue = ref.watch(pendingMovementsProvider).value;
    final open = queue?.openChangeOf(widget.movementId);
    final base = fresh ?? fallback;
    final shown = base == null ? null : (queue?.view(base) ?? base);

    final Widget body;
    if (open != null && open.waiting && open.op == 'delete') {
      // Ya se eliminó sin conexión (en la lista no está): no se edita ni se vuelve a eliminar.
      body = Padding(
        padding: const EdgeInsets.all(RindeSpace.s4),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            t('Eliminado sin conexión: se borra en el servidor al volver internet.'),
            style: RindeType.body.copyWith(color: p.inkMuted),
          ),
        ),
      );
    } else if (shown != null) {
      body = _Body(
        movement: shown,
        money: money,
        stale: fallback != null,
        sync: open == null ? null : (open.waiting ? MovementSync.pending : MovementSync.rejected),
        onEdit: () => context.push(Routes.editMovement(shown.id)),
        onDelete: () => _confirmDelete(shown, money),
      );
    } else if (async.hasError) {
      body = Padding(
        padding: const EdgeInsets.all(RindeSpace.s4),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: RindeSpace.s2,
            children: [
              Text(movementErrorText(async.error, t), style: RindeType.small.copyWith(color: p.negative)),
              RindeTextLink(
                label: t('Reintentar'),
                onPressed: () => ref.invalidate(movementDetailProvider(key)),
              ),
            ],
          ),
        ),
      );
    } else {
      body = Padding(
        padding: const EdgeInsets.all(RindeSpace.s4),
        child: Row(
          children: [
            RindeSpinner(color: p.inkMuted),
            const SizedBox(width: RindeSpace.s2),
            Flexible(
              child: Text(t('Cargando…'), style: RindeType.body.copyWith(color: p.inkMuted)),
            ),
          ],
        ),
      );
    }

    return PopScope(
      // Abierta sin pantalla anterior (un enlace directo): atrás lleva a Movimientos, no cierra la app.
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(Routes.movements);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (p.brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: p.canvas,
          body: Column(
            children: [
              if (demo) DemoStrip(onTap: () => showDemoPanel(context)),
              Expanded(
                child: SafeArea(
                  top: !demo,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(RindeSpace.s1, RindeSpace.s2, RindeSpace.s1, 0),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: IconButton(
                            onPressed: _back,
                            tooltip: t('Volver'),
                            style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                            icon: RindeIcon(RindeIcons.chevronLeft, size: 24, color: p.ink),
                          ),
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(
                            RindeSpace.s4,
                            RindeSpace.s2,
                            RindeSpace.s4,
                            RindeSpace.s6,
                          ),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: RindeSpace.readableColumn),
                              child: body,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({
    required this.movement,
    required this.money,
    required this.stale,
    required this.onEdit,
    required this.onDelete,
    this.sync,
  });

  final Movement movement;
  final HomeMoney money;
  final bool stale;

  /// Tiene un cambio sin conexión que espera o que se rechazó.
  final MovementSync? sync;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final now = ref.watch(clockProvider)();
    final names = ref.watch(movementCategoriesProvider(ref.watch(accountProvider))).value?.names ?? const {};
    final m = movement;
    final income = m.isIncome;
    final category = movementCategoryName(m, names, t);
    final kind = income ? t('Ingreso') : (m.category == 'ahorro_inversion' ? t('Ahorro') : t('Gasto'));

    // El presupuesto del mes del gasto, si su categoría tiene uno.
    final month = m.date.substring(0, 7);
    final budget = income || m.category == null
        ? null
        : ref
              .watch(budgetsMonthProvider((ref.watch(accountProvider), month)))
              .value
              ?.where((b) => b.category == m.category)
              .firstOrNull;

    final rows = <(String, String, VoidCallback?)>[
      (t('Cuándo'), longDay(m.date, now, region, t), null),
      if (!income)
        (
          t('Pagado con'),
          switch (m.card) {
            null => t('Efectivo o débito'),
            final c when c.deleted => t('Tarjeta eliminada'),
            // En un cambio guardado sin conexión el nombre no se guarda en el teléfono, solo el id: se
            // busca en las tarjetas (como cardMark(previewCard) de la web) y, si no está, «Tarjeta».
            final c when c.name.isEmpty && c.last4.isEmpty => switch (ref
                .watch(cardsProvider(ref.watch(accountProvider)))
                .value
                ?.where((k) => k.id == c.id)
                .firstOrNull) {
              final k? => k.name.contains('••${k.last4}') ? k.name : '${k.name} ••${k.last4}',
              null => t('Tarjeta'),
            },
            // cardMark de la web: el nombre ya puede traer «••1234».
            final c => c.name.contains('••${c.last4}') ? c.name : '${c.name} ••${c.last4}',
          },
          null,
        ),
      if (m.card != null && (m.installments ?? 0) > 1) (t('Cuotas'), '${m.installments}', null),
      if (m.original case final o?)
        (
          income ? t('Recibido allá') : t('Pagado allá'),
          '${money.hidden ? money(o.amount) : _inCurrency(o.amount, o.currency, region)}'
              ' · 1 ${o.currency} = ${money.format.money(o.rate)}',
          null,
        ),
      // En qué presupuesto cuenta el gasto y cómo va, con enlace al presupuesto.
      if (budget != null)
        (
          t('Cuenta en el presupuesto'),
          '$category · ${budget.percentage.round()} %',
          () => context.push(Routes.budget(budget.category, month)),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stale) ...[
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              t('Lo que ves puede estar desactualizado: es lo último que llegó.'),
              style: RindeType.small.copyWith(color: p.inkMuted),
            ),
          ),
          const SizedBox(height: RindeSpace.s3),
        ],
        if (sync != null) ...[
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              sync == MovementSync.pending ? t('Pendiente de sincronizar') : t('No se pudo sincronizar'),
              style: RindeType.small
                  .w(FontWeight.w500)
                  .copyWith(color: sync == MovementSync.rejected ? p.negative : p.brand),
            ),
          ),
          const SizedBox(height: RindeSpace.s2),
        ],
        // Con categoría, su nombre va en la pastilla de abajo: aquí no se repite.
        Text(
          m.category == null ? '$kind · $category' : kind,
          style: RindeType.meta.copyWith(color: p.inkMuted),
        ),
        const SizedBox(height: RindeSpace.s2),
        Semantics(
          header: true,
          child: Text(m.description, style: RindeType.headline.copyWith(color: p.ink)),
        ),
        const SizedBox(height: RindeSpace.s2),
        MoneyText(
          signedAmount(m, money, gap: ' '),
          money: money,
          fit: true,
          style: RindeType.amount.copyWith(color: income ? p.positive : p.negative),
        ),
        if (m.category != null) ...[
          const SizedBox(height: RindeSpace.s2),
          // Parece un botón, así que lo es: abre la edición para cambiar la categoría.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              button: true,
              child: Material(
                color: p.brandSolid,
                borderRadius: BorderRadius.circular(RindeRadius.sm),
                child: InkWell(
                  onTap: onEdit,
                  borderRadius: BorderRadius.circular(RindeRadius.sm),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: RindeSize.tapTarget),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: RindeSpace.s2,
                        children: [
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                text: category,
                                children: [
                                  if (m.source == 'ia')
                                    TextSpan(
                                      text: ' ${t('· sugerida por la IA')}',
                                      style: const TextStyle(fontWeight: FontWeight.w400),
                                    ),
                                ],
                              ),
                              style: RindeType.meta.w(FontWeight.w600).copyWith(color: RindeBrand.white),
                            ),
                          ),
                          const RindeIcon(RindeIcons.pencil, size: 14, color: RindeBrand.white),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: RindeSpace.s6),
        RindeCard(
          padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s5),
          // stretch: el nombre a la izquierda y el valor a la derecha (justify-between de la web).
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, (label, value, onTap)) in rows.indexed) ...[
                if (i > 0) Divider(height: 1, color: p.line),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: RindeSpace.s3),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: RindeSpace.s4,
                      children: [
                        Text(label, style: RindeType.control.copyWith(color: p.inkMuted)),
                        if (onTap == null)
                          Text(
                            value,
                            textAlign: TextAlign.end,
                            semanticsLabel: money.spoken(value),
                            style: RindeType.control.tabular.copyWith(color: p.ink),
                          )
                        else
                          RindeTextLink(label: value, onPressed: onTap),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        // Corregir queda junto a los datos, no después de la reflexión y los soportes.
        const SizedBox(height: RindeSpace.s4),
        RindeButton(
          label: income ? t('Editar ingreso') : t('Editar gasto'),
          leading: const RindeIcon(RindeIcons.pencil, size: 18, color: RindeBrand.white),
          onPressed: onEdit,
        ),
        const SizedBox(height: RindeSpace.s2),
        // Lo creó otra sección (RIN-009): se borra y se corrige su monto desde allá.
        if (m.link case final link?)
          RindeBanner(
            tone: RindeBannerTone.info,
            message: t(linkedMovementMessage(link)),
            action: switch (linkedOrigin(link)) {
              final origin? => RindeTextLink(
                label: t(origin.label),
                onPressed: () => context.push(origin.route),
              ),
              null => null,
            },
          )
        else
          _DangerButton(label: income ? t('Eliminar ingreso') : t('Eliminar gasto'), onPressed: onDelete),
        if (!income) ...[
          const SizedBox(height: RindeSpace.s6),
          _Reflection(key: ValueKey(m.id), movement: m),
        ],
        // Recibos (FT-0044): solo de movimientos que ya están en el servidor.
        AttachmentsPanel(key: ValueKey('soportes-${m.id}'), movementId: m.id, framed: true),
      ],
    );
  }

  /// formatIn de la web: el monto con el formato del país de esa moneda. Sin un país que la use, el
  /// número con su código (nunca el símbolo de otra moneda).
  static String _inCurrency(num amount, String currency, Region region) {
    if (!kCountries.any((c) => c.currency == currency)) return '$amount $currency';
    return formatFor(Region(country: '', currency: currency, language: region.language)).money(amount);
  }
}

/// «¿Cómo te sentiste?» y «¿Qué tipo de gasto fue?» de un gasto (FT-0070), ambos opcionales. El cambio se
/// ve al instante y se guarda solo con lo que cambió; sin conexión queda en la cola, como Editar
/// (saveTransactionChanges.js); si falla, vuelve a como estaba.
class _Reflection extends ConsumerStatefulWidget {
  const _Reflection({super.key, required this.movement});

  final Movement movement;

  @override
  ConsumerState<_Reflection> createState() => _ReflectionState();
}

class _ReflectionState extends ConsumerState<_Reflection> {
  late String? _emotion = widget.movement.emotion;
  late String? _kakeibo = widget.movement.kakeibo;
  bool _saving = false;
  String? _notice;
  String? _error;

  @override
  void didUpdateWidget(_Reflection old) {
    super.didUpdateWidget(old);
    // Llegó la versión del servidor (tras guardar o al recargar): manda ella.
    if (!_saving) {
      _emotion = widget.movement.emotion;
      _kakeibo = widget.movement.kakeibo;
    }
  }

  Future<void> _save({required String? emotion, required String? kakeibo}) async {
    if (_saving) return;
    final t = ref.read(trProvider);
    final before = (_emotion, _kakeibo);
    final m = widget.movement;
    setState(() {
      _emotion = emotion;
      _kakeibo = kakeibo;
      _saving = true;
      _notice = _error = null;
    });
    try {
      final saved = await ref
          .read(movementSaverProvider)
          .update(
            m.id,
            MovementInput.of(m).withReflection(emotion: emotion, kakeibo: kakeibo),
            from: m,
          );
      if (mounted) {
        setState(
          () => _notice = saved.pending
              ? t('Guardado sin conexión. Se sincronizará cuando vuelva internet.')
              : t('Guardado.'),
        );
      }
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _emotion = before.$1;
          _kakeibo = before.$2;
          _error = movementErrorText(e, t);
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final heading = RindeType.control.w(FontWeight.w600).copyWith(color: p.ink);
    return Semantics(
      container: true,
      label: t('Reflexión del gasto'),
      child: RindeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(t('¿Cómo te sentiste?'), style: heading)),
            const SizedBox(height: RindeSpace.s3),
            EmotionPicker(
              value: _emotion,
              enabled: !_saving,
              onChanged: (e) => _save(emotion: e, kakeibo: _kakeibo),
            ),
            const SizedBox(height: RindeSpace.s5),
            Semantics(header: true, child: Text(t('¿Qué tipo de gasto fue?'), style: heading)),
            Text(
              t('El grupo Kakeibo del gasto. Cámbialo cuando quieras.'),
              style: RindeType.meta.copyWith(color: p.inkMuted),
            ),
            const SizedBox(height: RindeSpace.s3),
            KakeiboCards(
              value: _kakeibo,
              enabled: !_saving,
              onChanged: (k) => _save(emotion: _emotion, kakeibo: k),
            ),
            const SizedBox(height: RindeSpace.s3),
            Semantics(
              liveRegion: true,
              child: Text(
                _error ?? _notice ?? '',
                style: RindeType.meta.copyWith(color: _error == null ? p.inkMuted : p.negative),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Borde y texto en rojo (outline de la web con border-negative/30).
class _DangerButton extends StatelessWidget {
  const _DangerButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: RindeIcon(RindeIcons.trash2, size: 18, color: p.negative),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(RindeSize.buttonLg),
        foregroundColor: p.negative,
        side: BorderSide(color: p.negative.withValues(alpha: 0.3)),
        shape: const RoundedRectangleBorder(borderRadius: RindeRadius.brXl),
        textStyle: RindeType.buttonLg,
      ),
      label: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// Hoja «¿Eliminar este movimiento?». Devuelve true si el servidor lo borró o, sin conexión, si quedó
/// en la cola (removeTransaction.js). Si falla, se queda abierta con el motivo y el movimiento sigue
/// intacto. No hay deshacer, como en la web.
class DeleteMovementSheet extends ConsumerStatefulWidget {
  const DeleteMovementSheet({super.key, required this.movement, required this.money});

  final Movement movement;
  final HomeMoney money;

  @override
  ConsumerState<DeleteMovementSheet> createState() => _DeleteMovementSheetState();
}

class _DeleteMovementSheetState extends ConsumerState<DeleteMovementSheet> {
  bool _removing = false;
  String? _error;

  /// Los soportes que se van con él; si no se pudieron contar, la hoja no los nombra.
  int _files = 0;

  @override
  void initState() {
    super.initState();
    unawaited(
      ref
          .read(attachmentsRepositoryProvider)
          .list(widget.movement.id)
          .then((l) => mounted ? setState(() => _files = l.items.length) : null, onError: (_) {}),
    );
  }

  Future<void> _remove() async {
    final t = ref.read(trProvider);
    setState(() => (_removing = true, _error = null));
    try {
      await ref.read(movementSaverProvider).delete(widget.movement.id, from: widget.movement);
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (e) {
      if (mounted) setState(() => (_removing = false, _error = movementErrorText(e, t)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final m = widget.movement;
    final vars = {'description': m.description, 'v2': widget.money(m.amount), 'n': _files};
    final description = switch (_files) {
      0 => t('{description} · {v2}. Se borra para siempre.', vars),
      1 => t('{description} · {v2}. Se borra para siempre, con su soporte.', vars),
      _ => t('{description} · {v2}. Se borra para siempre, con sus {n} soportes.', vars),
    };
    return PopScope(
      // Mientras borra no se cierra: el resultado tiene que verse.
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
                child: Text(t('¿Eliminar este movimiento?'), style: RindeType.title.copyWith(color: p.ink)),
              ),
              const SizedBox(height: RindeSpace.s2),
              Text(
                description,
                semanticsLabel: widget.money.spoken(description),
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
                    Flexible(child: Text(t('Sí, eliminar'), textAlign: TextAlign.center)),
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
