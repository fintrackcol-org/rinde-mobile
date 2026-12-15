import 'dart:math' as math;

import '../../../../app/routes.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_skeleton.dart';
import '../../../../design/widgets/rinde_spinner.dart';
import '../../../auth/application/session_controller.dart';
import '../../../home/application/home_providers.dart';
import '../../../home/domain/home_dates.dart';
import '../../../home/presentation/widgets/home_money.dart';
import '../../../money/application/money_providers.dart';
import '../../../money/data/money_models.dart';
import '../../../period/application/period_providers.dart';
import '../../../shell/presentation/rinde_tab_scaffold.dart';
import '../../application/movement_saver.dart';
import '../../application/movements_controller.dart';
import '../../domain/conflict_message.dart';
import '../../domain/movement.dart';
import 'adjustment_row.dart';
import 'movement_dates.dart';
import 'movement_row.dart';
import 'period_bar.dart';
import '../widgets/category_icon.dart';
import '../detail/movement_detail_screen.dart' show DeleteMovementSheet;
import 'swipe_hint_store.dart';
import 'swipe_row.dart';
import '../../../../design/widgets/rinde_sheet.dart';

/// Pausa tras dejar de escribir antes de buscar (SEARCH_DELAY_MS de la web).
const _searchDelay = Duration(milliseconds: 300);

/// Pestaña Movimientos (Movements.jsx + MovementList standalone): periodo, buscador, filtros y la
/// lista por día. Cada vez que se abre arranca en el mes actual sin filtros, como la web.
class MovementsScreen extends ConsumerStatefulWidget {
  const MovementsScreen({super.key});

  @override
  ConsumerState<MovementsScreen> createState() => _MovementsScreenState();
}

class _MovementsScreenState extends ConsumerState<MovementsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  MovementPeriod _period = MovementPeriod.month;
  late DateTime _date;
  String _q = '';
  MovementType? _type;
  String? _category;
  bool _retrying = false;
  bool _retryLeftItems = false;

  /// La pista de deslizar sale solo la primera vez (se queda mientras esta pantalla siga abierta).
  bool _showSwipeHint = false;

  /// Cuántos de la cola acaban de llegar al servidor (el aviso «Se sincronizó…» de la web).
  int _synced = 0;

  /// Se acaba de eliminar uno sin conexión: queda en la cola (el aviso de MovementList.jsx).
  bool _deletedOffline = false;

  /// El que se acaba de eliminar con conexión, para «Eliminado: …».
  Movement? _deleted;

  /// La consulta que esta pantalla pidió por última vez.
  MovementQuery? _wanted;

  @override
  void initState() {
    super.initState();
    _date = ref.read(clockProvider)();
    _reapply();
    unawaited(_loadSwipeHint());
  }

  Future<void> _loadSwipeHint() async {
    final store = ref.read(swipeHintStoreProvider);
    if (await store.seen() || !mounted) return;
    setState(() => _showSwipeHint = true);
  }

  /// Se marca vista cuando de verdad se dibuja (con al menos una fila), una sola vez.
  bool _hintMarked = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  bool get _filtered => _q.isNotEmpty || _type != null || _category != null;

  void _apply() {
    final range = periodRange(_period, _date);
    _wanted = MovementQuery(
      type: _type,
      category: _category,
      from: isoDay(range.from),
      to: isoDay(range.to),
      search: _q.isEmpty ? null : _q,
    );
    unawaited(ref.read(movementsControllerProvider.notifier).setQuery(_wanted!));
  }

  /// El controlador arranca (y vuelve a arrancar al cambiar la sesión) sin periodo y pide esa lista en
  /// una microtarea. Leerlo lo construye ya si hace falta; la consulta del periodo va en la microtarea
  /// siguiente: así es la última y la otra se descarta.
  void _reapply() {
    ref.read(movementsControllerProvider);
    Future.microtask(() {
      if (mounted) _apply();
    });
  }

  void _onSearch(String text) {
    _debounce?.cancel();
    _debounce = Timer(_searchDelay, () {
      final q = text.trim();
      if (!mounted || q == _q) return;
      _q = q;
      _apply();
    });
  }

  void _setPeriod(MovementPeriod period, DateTime date) {
    setState(() => (_period = period, _date = date));
    _apply();
  }

  /// Cambiar el tipo borra la categoría (pickType de la web).
  void _pickType(MovementType? type) {
    setState(() => (_type = type, _category = null));
    _apply();
  }

  void _pickCategory(String? key) {
    setState(() => _category = key);
    _apply();
  }

  /// Deslizar para recargar también reenvía los pendientes (con su mismo localId, sin duplicar).
  Future<void> _refresh() {
    ref.invalidate(balanceAdjustmentsProvider);
    return Future.wait([
      ref.read(pendingMovementsProvider.notifier).retryPending(),
      ref.read(movementsControllerProvider.notifier).refresh(),
    ]);
  }

  Future<void> _retryPending() async {
    setState(() => (_retrying = true, _retryLeftItems = false));
    await ref.read(pendingMovementsProvider.notifier).retryPending();
    if (!mounted) return;
    final left = (ref.read(pendingMovementsProvider).value?.waitingCount ?? 0) > 0;
    setState(() => (_retrying = false, _retryLeftItems = left));
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final now = ref.watch(clockProvider)();
    final s = ref.watch(movementsControllerProvider);
    // Al cambiar la sesión o el repositorio, el controlador vuelve a arrancar sin periodo.
    ref.listen(accountProvider, (_, _) => _reapply());
    ref.listen(movementsControllerProvider.select((s) => s.query), (_, query) {
      if (_wanted != null && query != _wanted) _reapply();
    });
    final pending = ref.watch(pendingMovementsProvider).value;
    // Lo que dejó de esperar sin pasar a rechazado, aviso o conflicto llegó: se avisa, también si fue el
    // reintento solo.
    ref.listen(pendingMovementsProvider, (before, now) {
      final a = before?.value, b = now.value;
      if (a == null || b == null) return;
      int settled(PendingState q) => q.rejected.length + q.changes.where((c) => !c.waiting).length;
      final synced = a.waitingCount - b.waitingCount - math.max<int>(0, settled(b) - settled(a));
      // Un aviso a la vez, el último (MovementList.jsx): algo nuevo en la cola empieza otra cuenta y lo
      // que llega reemplaza a «Eliminado sin conexión». Los de una pasada llegan de a uno: se suman.
      if (b.waitingCount > a.waitingCount && _synced > 0) setState(() => _synced = 0);
      if (synced > 0) setState(() => (_synced += synced, _deletedOffline = false, _deleted = null));
      // Un borrado que ya no espera (perdió el conflicto o se rechazó) tampoco se «borra al volver internet».
      if (_deletedOffline && !b.changes.any((c) => c.op == 'delete' && c.waiting)) {
        setState(() => _deletedOffline = false);
      }
    });
    final categories = ref.watch(movementCategoriesProvider(ref.watch(accountProvider)));
    final names = categories.value?.names ?? const <String, String>{};
    // El único camino de un monto a la pantalla y al lector: oculto, no sale ni un dígito.
    final money = HomeMoney(
      format: formatFor(region),
      hidden: ref.watch(hiddenAmountsProvider),
      hiddenLabel: t('Monto oculto'),
    );
    final label = periodLabel(_period, _date, now, region, t);
    final range = periodRange(_period, _date);
    // Un ajuste no tiene tipo, categoría ni descripción: con un filtro puesto no aparece. Si fallan,
    // la lista se ve igual, sin ellos (como la web).
    final adjustments = _filtered
        ? const <BalanceAdjustment>[]
        : ref
                  .watch(
                    balanceAdjustmentsProvider((
                      ref.watch(accountProvider),
                      isoDay(range.from),
                      isoDay(range.to),
                    )),
                  )
                  .value ??
              const <BalanceAdjustment>[];
    final loaded = s.total != null;
    // Totales del periodo para la línea de resumen (los del servidor, no sumas del teléfono). Con un
    // filtro o si fallan, la línea dice solo cuántos hay.
    final sums = _filtered
        ? null
        : ref.watch(periodSummaryProvider((ref.watch(accountProvider), _period, isoDay(_date)))).value;
    // Sin la primera página no se sabe cuáles van: ni sueltos mientras carga ni junto al error (la web
    // tampoco pinta filas sin respuesta).
    final shown = s.rows;
    final rows = withAdjustments(shown, adjustments, complete: loaded && !s.hasMore);
    final conflicts = pending?.changes.where((c) => c.resolution != null).toList() ?? const [];
    final entries = <Widget Function()>[
      () => _Header(
        t: t,
        period: _period,
        label: label,
        atCurrent: isCurrentPeriod(_period, _date, now),
        onPeriod: (period) => _setPeriod(period, now),
        onShift: (delta) => _setPeriod(_period, shiftPeriod(_period, _date, delta)),
        date: _date,
        now: now,
        region: region,
        onJump: (date) => _setPeriod(_period, date),
        search: _search,
        onSearch: _onSearch,
        type: _type,
        onType: _pickType,
        categoryName: _category == null ? null : (names[_category] ?? _category),
        onCategory: _openCategories,
      ),
      // Como la web: primero el aviso, después los conflictos y al final lo pendiente.
      if (_deletedOffline)
        () => Padding(
          padding: const EdgeInsets.only(top: RindeSpace.s3),
          child: RindeBanner(
            tone: RindeBannerTone.info,
            message: t('Eliminado sin conexión: se borra en el servidor al volver internet.'),
          ),
        ),
      if (_deleted case final d?)
        () {
          final message = t('Eliminado: {description} · {amount}', {
            'description': d.description,
            'amount': money(d.amount),
          });
          return Padding(
            padding: const EdgeInsets.only(top: RindeSpace.s3),
            child: RindeBanner(
              tone: RindeBannerTone.success,
              message: message,
              semanticsLabel: money.spoken(message),
            ),
          );
        },
      if (_synced > 0)
        () => Padding(
          padding: const EdgeInsets.only(top: RindeSpace.s3),
          child: RindeBanner(
            tone: RindeBannerTone.success,
            message: _synced == 1
                ? t('Se sincronizó 1 movimiento guardado sin conexión.')
                : t('Se sincronizaron {synced} movimientos guardados sin conexión.', {'synced': _synced}),
          ),
        ),
      if (conflicts.isNotEmpty)
        () => _ConflictPanel(
          t: t,
          conflicts: conflicts,
          onDismiss: (localId) => ref.read(pendingMovementsProvider.notifier).discardRejected(localId),
          onDismissAll: () => ref.read(pendingMovementsProvider.notifier).dismissConflicts(),
        ),
      if (pending != null &&
          (pending.waitingCount > 0 ||
              pending.rejected.isNotEmpty ||
              pending.changes.any((c) => c.rejected != null)))
        () => _PendingPanel(
          t: t,
          money: money,
          names: names,
          queue: pending,
          retrying: _retrying,
          retryLeftItems: _retryLeftItems,
          onRetry: _retryPending,
          onDiscard: (localId) => ref.read(pendingMovementsProvider.notifier).discardRejected(localId),
        ),
      if (s.error != null)
        () => _ErrorNote(
          message: movementErrorText(s.error, t),
          // Lo que se ve es lo último que llegó: se dice, no se presenta como fresco.
          stale: s.server.isNotEmpty,
          t: t,
          onRetry: _refresh,
        ),
      if (!loaded && s.error == null)
        () => const Padding(
          padding: EdgeInsets.symmetric(vertical: RindeSpace.s4),
          child: RindeSkeletonList(rows: 6),
        )
      else if (loaded && rows.isEmpty && !s.loading && s.error == null)
        () => Padding(
          padding: const EdgeInsets.symmetric(vertical: RindeSpace.s4),
          child: RindeEmptyState(
            icon: RindeIcons.inbox,
            // Se dice el periodo: la búsqueda no mira fuera de él.
            title: _filtered
                ? t('Ningún movimiento coincide en {period}.', {'period': label.toLowerCase()})
                : t('No hay movimientos en {toLowerCase}.', {'toLowerCase': label.toLowerCase()}),
            action: _filtered
                ? (_period != MovementPeriod.year
                      ? RindeButton(
                          label: t('Buscar en todo el año'),
                          variant: RindeButtonVariant.soft,
                          onPressed: () => _setPeriod(MovementPeriod.year, _date),
                        )
                      : null)
                : RindeButton(
                    label: t('Anotar un movimiento'),
                    variant: RindeButtonVariant.soft,
                    onPressed: () => context.push(Routes.record),
                  ),
          ),
        ),
      // «7 movimientos · gastos $ 144.600 · ingresos $ 700.000» (summaryLine de la web).
      if (s.total case final total? when shown.isNotEmpty)
        () {
          // Con todo cargado y cambios en la cola, cuenta y suma lo que se ve, como summaryLine de la web:
          // si no, no cuadraría con las filas.
          final queued = !s.hasMore && s.queue.changes.any((c) => c.waiting);
          num sum(bool income) => [
            for (final m in shown)
              if (m.isIncome == income) m.amount,
          ].fold<num>(0, (a, b) => a + b);
          final length = queued ? shown.length : total;
          final count = length == 1 ? t('1 movimiento') : t('{length} movimientos', {'length': length});
          return Padding(
            padding: const EdgeInsets.only(top: RindeSpace.s3),
            child: MoneyText(
              sums == null
                  ? count
                  : t('{count} · gastos {money} · ingresos {money2}', {
                      'count': count,
                      'money': money(queued ? sum(false) : sums.expense.total),
                      'money2': money(queued ? sum(true) : sums.income.total),
                    }),
              money: money,
              style: RindeType.meta.copyWith(color: p.inkMuted),
            ),
          );
        },
      // La pista va antes de las filas: al final no la ve quien no baja hasta allá.
      if (_showSwipeHint && rows.any((r) => r is Movement))
        () {
          if (!_hintMarked) {
            _hintMarked = true;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => mounted ? unawaited(ref.read(swipeHintStoreProvider).markSeen()) : null,
            );
          }
          return Padding(
            padding: const EdgeInsets.only(top: RindeSpace.s2),
            child: Text(
              t('Desliza una fila a la izquierda para editarla o eliminarla.'),
              textAlign: TextAlign.center,
              style: RindeType.meta.copyWith(color: p.inkMuted),
            ),
          );
        },
      ..._groups(rows, now, region, t, names, money, pending),
      if (s.hasMore && s.server.isNotEmpty)
        () => Padding(
          padding: const EdgeInsets.only(top: RindeSpace.s4),
          child: RindeButton(
            label: t('Ver más'),
            variant: RindeButtonVariant.soft,
            loading: s.loading,
            onPressed: () => ref.read(movementsControllerProvider.notifier).loadMore(),
          ),
        ),
    ];

    return RindeTabScaffold(
      current: RindeTab.movements,
      child: RefreshIndicator(
        color: p.brandSolid,
        backgroundColor: p.surface,
        onRefresh: _refresh,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            RindeSpace.s4,
            RindeSpace.s4,
            RindeSpace.s4,
            RindeTabScaffold.bottomInset(context),
          ),
          itemCount: entries.length,
          itemBuilder: (context, i) {
            // Cerca del final pide la página siguiente; si falló, espera a «Reintentar».
            if (i >= entries.length - 5 && s.hasMore && !s.loading && s.error == null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) unawaited(ref.read(movementsControllerProvider.notifier).loadMore());
              });
            }
            return entries[i]();
          },
        ),
      ),
    );
  }

  /// Encabezado de día y filas, en el orden del servidor (fecha y creación, de lo nuevo a lo viejo),
  /// con los ajustes de saldo al inicio de su día.
  List<Widget Function()> _groups(
    List<Object> items,
    DateTime now,
    Region region,
    Tr t,
    Map<String, String> names,
    HomeMoney money,
    PendingState? queue,
  ) {
    final out = <Widget Function()>[];
    String? last;
    for (final row in items) {
      final date = switch (row) {
        final Movement m => m.date,
        final BalanceAdjustment a => a.date,
        _ => throw ArgumentError(row),
      };
      if (date != last) {
        last = date;
        final day = relativeDay(date, now, region, t);
        final spoken = relativeDay(date, now, region, t, spoken: true);
        out.add(() => _DayHeader(day, spoken: spoken));
      }
      out.add(
        () => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: switch (row) {
            final BalanceAdjustment a => AdjustmentRow(adjustment: a, money: money, t: t),
            // Con un cambio que espera no se desliza, pero sí se abre (MovementList.jsx).
            final Movement m when queue?.openChangeOf(m.id) != null => MovementRow(
              movement: m,
              category: movementCategoryName(m, names, t),
              money: money,
              t: t,
              sync: queue!.openChangeOf(m.id)!.waiting ? MovementSync.pending : MovementSync.rejected,
              onTap: () => _open(m),
            ),
            // Se desliza a la izquierda para editar o eliminar (MovementList.jsx con SwipeRow).
            final m as Movement => SwipeRow(
              key: ValueKey(m.id),
              label: m.description,
              t: t,
              onEdit: () => context.push(Routes.editMovement(m.id)),
              // Uno vinculado se borra desde su sección: el detalle dice cuál (RIN-009).
              onDelete: () => m.link == null ? _delete(m, money) : _open(m),
              child: MovementRow(
                movement: m,
                category: movementCategoryName(m, names, t),
                money: money,
                t: t,
                onTap: () => _open(m),
              ),
            ),
          },
        ),
      );
    }
    return out;
  }

  Future<void> _delete(Movement m, HomeMoney money) async {
    final deleted = await showRindeSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => DeleteMovementSheet(movement: m, money: money),
    );
    if (deleted == true && mounted) _deletedNotice(m);
  }

  /// El detalle devuelve true si se eliminó desde allá.
  Future<void> _open(Movement m) async {
    final deleted = await context.push<bool>(Routes.movement(m.id));
    if (deleted == true && mounted) _deletedNotice(m);
  }

  /// Un aviso a la vez: sin conexión quedó en la cola y el servidor lo borra al volver internet; con
  /// conexión, «Eliminado: …» dice cuál se fue.
  void _deletedNotice(Movement m) {
    final queued = ref.read(pendingMovementsProvider).value?.openChangeOf(m.id) != null;
    setState(() => (_deletedOffline = queued, _deleted = queued ? null : m, _synced = 0));
  }

  Future<void> _openCategories() => showRindeSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => _CategorySheet(type: _type, selected: _category, onPick: _pickCategory),
  );
}

class _DayHeader extends StatelessWidget {
  const _DayHeader(this.day, {required this.spoken});
  final String day;

  /// Lo que oye el lector: «24 de noviembre» (en mayúsculas, «24 NOV» lo deletrea).
  final String spoken;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: RindeSpace.s4, bottom: RindeSpace.s1),
    child: Semantics(
      header: true,
      child: Text(
        day.toUpperCase(),
        semanticsLabel: spoken,
        style: RindeType.eyebrow.copyWith(color: context.palette.inkMuted),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.t,
    required this.period,
    required this.label,
    required this.atCurrent,
    required this.onPeriod,
    required this.onShift,
    required this.date,
    required this.now,
    required this.region,
    required this.onJump,
    required this.search,
    required this.onSearch,
    required this.type,
    required this.onType,
    required this.categoryName,
    required this.onCategory,
  });

  final Tr t;
  final MovementPeriod period;
  final String label;
  final bool atCurrent;
  final ValueChanged<MovementPeriod> onPeriod;
  final ValueChanged<int> onShift;
  final DateTime date;
  final DateTime now;
  final Region region;
  final ValueChanged<DateTime> onJump;
  final TextEditingController search;
  final ValueChanged<String> onSearch;
  final MovementType? type;
  final ValueChanged<MovementType?> onType;
  final String? categoryName;
  final VoidCallback onCategory;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // Cada pieza, su propio nodo: si no, la lista junta el título con el buscador y TalkBack anuncia todo
    // el encabezado (Exportar, periodo) como si fuera el campo de búsqueda.
    return Semantics(
      explicitChildNodes: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Con letra grande en un teléfono angosto, «Exportar» baja a la línea siguiente.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: RindeSpace.s2,
            runSpacing: RindeSpace.s2,
            children: [
              Semantics(
                header: true,
                child: Text(t('¿En qué se te fue?'), style: RindeType.headline.copyWith(color: p.ink)),
              ),
              RindeButton(
                label: t('Exportar'),
                variant: RindeButtonVariant.soft,
                expand: false,
                leading: RindeIcon(RindeIcons.download, size: 16, color: p.brand),
                onPressed: () => context.push(Routes.export),
              ),
            ],
          ),
          const SizedBox(height: RindeSpace.s4),
          PeriodBar(
            t: t,
            period: period,
            label: label,
            atCurrent: atCurrent,
            onPeriod: onPeriod,
            onShift: onShift,
            date: date,
            now: now,
            region: region,
            onJump: onJump,
          ),
          const SizedBox(height: RindeSpace.s2),
          // Sin Semantics encima: el campo ya se llama por su pista, y uno sin `container` subía al
          // encabezado y lo volvía entero un «campo» para TalkBack.
          TextField(
            controller: search,
            onChanged: onSearch,
            textInputAction: TextInputAction.search,
            style: RindeType.body.copyWith(color: p.ink),
            cursorColor: RindeBrand.violet,
            decoration: InputDecoration(
              hintText: t('Buscar movimiento'),
              hintStyle: RindeType.body.copyWith(color: p.inkMuted),
              filled: true,
              fillColor: p.wash,
              constraints: const BoxConstraints(minHeight: RindeSize.field),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              // Centrado: sin esto el ícono se estira a todo el alto del campo.
              prefixIcon: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: RindeIcon(RindeIcons.search, size: 18, color: p.inkMuted),
              ),
              prefixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              suffixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: search,
                builder: (_, value, _) => value.text.isEmpty
                    ? const SizedBox.shrink()
                    : IconButton(
                        tooltip: t('Borrar búsqueda'),
                        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                        onPressed: () {
                          search.clear();
                          onSearch('');
                        },
                        icon: RindeIcon(RindeIcons.x, size: 18, color: p.inkMuted),
                      ),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(RindeRadius.pill),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(RindeRadius.pill),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(RindeRadius.pill),
                borderSide: BorderSide(color: p.brand.withValues(alpha: 0.4), width: 2),
              ),
            ),
          ),
          const SizedBox(height: RindeSpace.s3),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: 6,
              children: [
                for (final (value, text) in [
                  (null, t('Todos')),
                  (MovementType.expense, t('Gastos')),
                  (MovementType.income, t('Ingresos')),
                ])
                  FilterPill(label: text, selected: type == value, onTap: () => onType(value)),
                FilterPill(
                  label: categoryName ?? t('Categoría'),
                  selected: categoryName != null,
                  trailing: RindeIcons.chevronDown,
                  onTap: onCategory,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hoja «Categoría»: todas, o una del tipo elegido (de los dos tipos con «Todos»).
class _CategorySheet extends ConsumerWidget {
  const _CategorySheet({required this.type, required this.selected, required this.onPick});

  final MovementType? type;
  final String? selected;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final async = ref.watch(movementCategoriesProvider(account));
    final lists = async.value;
    final options = lists == null
        ? const <CategoryOption>[]
        : (type == null ? [...lists.expense, ...lists.income] : lists.of(type!));

    // Cada categoría con su ícono; «Todas las categorías» sin él (MovementList.jsx).
    Widget option(String text, String? key, {bool icon = true}) => Semantics(
      button: true,
      selected: selected == key,
      label: text,
      excludeSemantics: true,
      onTap: () => _pick(context, key),
      child: InkWell(
        onTap: () => _pick(context, key),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s2),
            child: Row(
              spacing: RindeSpace.s3,
              children: [
                if (icon) CategoryIcon(category: key),
                Expanded(
                  child: Text(
                    text,
                    style: RindeType.bodyMedium.copyWith(color: selected == key ? p.brand : p.ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(RindeSpace.s4, 0, RindeSpace.s4, RindeSpace.s2),
              child: Semantics(
                header: true,
                child: Text(t('Categoría'), style: RindeType.title.copyWith(color: p.ink)),
              ),
            ),
            option(t('Todas las categorías'), null, icon: false),
            if (lists == null && async.hasError)
              Padding(
                padding: const EdgeInsets.all(RindeSpace.s4),
                child: Wrap(
                  spacing: RindeSpace.s2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      movementErrorText(async.error, t),
                      style: RindeType.small.copyWith(color: p.negative),
                    ),
                    RindeTextLink(
                      label: t('Reintentar'),
                      onPressed: () => ref.invalidate(movementCategoriesProvider(account)),
                    ),
                  ],
                ),
              )
            else if (lists == null)
              const Padding(
                padding: EdgeInsets.all(RindeSpace.s4),
                child: Center(child: RindeSpinner()),
              ),
            for (final c in options) option(c.name, c.key),
          ],
        ),
      ),
    );
  }

  void _pick(BuildContext context, String? key) {
    Navigator.of(context).pop();
    if (key != selected) onPick(key);
  }
}

/// Error de la lista y, si hay algo cargado, que puede estar desactualizado.
class _ErrorNote extends StatelessWidget {
  const _ErrorNote({required this.message, required this.stale, required this.t, required this.onRetry});

  final String message;
  final bool stale;
  final Tr t;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s3),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: RindeSpace.s2,
              children: [
                Text(message, style: RindeType.small.copyWith(color: p.negative)),
                RindeTextLink(label: t('Reintentar'), onPressed: onRetry),
              ],
            ),
            if (stale)
              Text(
                t('Lo que ves puede estar desactualizado: es lo último que llegó.'),
                style: RindeType.small.copyWith(color: p.inkMuted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lo guardado sin conexión (PendingList de la web): lo nuevo, lo editado («Editar:») y lo eliminado
/// («Eliminar:», tachado) espera al servidor, con «Reintentar». Lo que el servidor rechazó al
/// reintentar se muestra con su motivo y se puede descartar.
class _PendingPanel extends StatelessWidget {
  const _PendingPanel({
    required this.t,
    required this.money,
    required this.names,
    required this.queue,
    required this.retrying,
    required this.retryLeftItems,
    required this.onRetry,
    required this.onDiscard,
  });

  final Tr t;
  final HomeMoney money;
  final Map<String, String> names;
  final PendingState queue;
  final bool retrying;
  final bool retryLeftItems;
  final VoidCallback onRetry;

  /// Descarta un rechazado por su localId.
  final ValueChanged<String> onDiscard;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final waiting = queue.items;
    final changes = queue.changes.where((c) => c.waiting).toList();
    // (localId, descripción, motivo, se aplicó igual, prefijo): los nuevos y los cambios. Una edición o
    // un borrado lleva su «Editar:»/«Eliminar:», como en PendingList.jsx.
    final rejected = [
      for (final r in queue.rejected)
        (r.movement.localId, r.movement.input.description, r.message, r.cardDropped, ''),
      for (final c in queue.changes)
        if (c.rejected case final message?)
          (
            c.localId,
            c.preview.description,
            message,
            c.applied,
            '${c.op == 'delete' ? t('Eliminar:') : t('Editar:')} ',
          ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s4),
      child: DecoratedBox(
        decoration: BoxDecoration(color: p.brandSoft.withValues(alpha: 0.6), borderRadius: RindeRadius.brXl),
        child: Padding(
          padding: const EdgeInsets.all(RindeSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RindeSpace.s2,
            children: [
              if (queue.waitingCount > 0) ...[
                Semantics(
                  header: true,
                  child: Text(
                    '${t('Pendientes de sincronizar (')}${queue.waitingCount})',
                    style: RindeType.label.copyWith(color: p.brand),
                  ),
                ),
                // Del más nuevo al más viejo, como la lista.
                for (final item in waiting.reversed)
                  MovementRow(
                    movement: item.toMovement(),
                    category: movementCategoryName(item.toMovement(), names, t),
                    money: money,
                    t: t,
                    sync: MovementSync.pending,
                  ),
                // En una edición o un borrado se ve cómo queda el movimiento, no solo lo que cambió.
                for (final c in changes.reversed)
                  MovementRow(
                    movement: c.preview,
                    category: movementCategoryName(c.preview, names, t),
                    money: money,
                    t: t,
                    sync: MovementSync.pending,
                    prefix: c.op == 'delete' ? t('Eliminar:') : t('Editar:'),
                    struck: c.op == 'delete',
                  ),
                RindeButton(
                  label: t('Reintentar'),
                  variant: RindeButtonVariant.soft,
                  size: RindeButtonSize.md,
                  loading: retrying,
                  onPressed: onRetry,
                ),
                if (retryLeftItems && !retrying)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      t('No se pudo sincronizar'),
                      style: RindeType.small.copyWith(color: p.negative),
                    ),
                  ),
              ],
              // Cada rechazado con su «Descartar» (SyncNotices.jsx), no todos de una vez.
              for (final (localId, description, message, applied, prefix) in rejected)
                Row(
                  spacing: RindeSpace.s3,
                  children: [
                    Expanded(
                      child: Semantics(
                        container: true,
                        liveRegion: true,
                        child: Text(
                          // cardDropped o dateClamped NO son un rechazo: quedó guardado, con el ajuste.
                          applied
                              ? '$prefix$description · ${t(message)}'
                              : '$prefix$description · ${t('No se pudo sincronizar:')} ${t(message)}',
                          style: RindeType.small.copyWith(color: applied ? p.ink : p.negative),
                        ),
                      ),
                    ),
                    Semantics(
                      label: '${t('Descartar')} $description',
                      excludeSemantics: true,
                      button: true,
                      onTap: () => onDiscard(localId),
                      child: RindeButton(
                        label: t('Descartar'),
                        variant: RindeButtonVariant.outline,
                        size: RindeButtonSize.sm,
                        expand: false,
                        onPressed: () => onDiscard(localId),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Conflictos de sincronización que la persona aún no ha visto (ConflictList.jsx): un cambio hecho sin
/// conexión chocó con otro de un dispositivo distinto y el servidor dejó el más reciente. Cada aviso se
/// queda hasta «Entendido».
class _ConflictPanel extends StatelessWidget {
  const _ConflictPanel({
    required this.t,
    required this.conflicts,
    required this.onDismiss,
    required this.onDismissAll,
  });

  final Tr t;
  final List<PendingChange> conflicts;
  final ValueChanged<String> onDismiss;
  final VoidCallback onDismissAll;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: RindeRadius.brXl,
          border: Border.all(color: p.line),
        ),
        child: Padding(
          padding: const EdgeInsets.all(RindeSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RindeSpace.s2,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: RindeSpace.s2,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      '${t('Conflictos de sincronización (')}${conflicts.length})',
                      style: RindeType.label.copyWith(color: p.ink),
                    ),
                  ),
                  if (conflicts.length > 1)
                    RindeButton(
                      label: t('Entendido todos'),
                      variant: RindeButtonVariant.ghost,
                      size: RindeButtonSize.sm,
                      expand: false,
                      onPressed: onDismissAll,
                    ),
                ],
              ),
              Text(
                t(
                  'Cambiaste estos movimientos sin conexión y otro dispositivo también los cambió. Se conserva el cambio más reciente.',
                ),
                style: RindeType.small.copyWith(color: p.inkMuted),
              ),
              for (final c in conflicts)
                Builder(
                  builder: (context) {
                    final message = conflictMessage(
                      op: c.op,
                      resolution: c.resolution!,
                      removed: c.removed,
                      name: c.name,
                      t: t,
                    );
                    return Row(
                      spacing: RindeSpace.s3,
                      children: [
                        RindeIcon(
                          message.warning ? RindeIcons.triangleAlert : RindeIcons.info,
                          size: 16,
                          color: message.warning ? p.caution : p.brand,
                        ),
                        Expanded(
                          child: Semantics(
                            container: true,
                            liveRegion: true,
                            child: Text(message.text, style: RindeType.small.copyWith(color: p.ink)),
                          ),
                        ),
                        Semantics(
                          label: '${t('Entendido')}: ${message.text}',
                          excludeSemantics: true,
                          button: true,
                          onTap: () => onDismiss(c.localId),
                          child: RindeButton(
                            label: t('Entendido'),
                            variant: RindeButtonVariant.outline,
                            size: RindeButtonSize.sm,
                            expand: false,
                            onPressed: () => onDismiss(c.localId),
                          ),
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
