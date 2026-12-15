import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/region/region.dart';
import '../../../core/region/region_provider.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_art.dart';
import '../../movements/presentation/widgets/category_icon.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_line.dart';
import '../../../design/widgets/rinde_segmented.dart';
import '../../../design/widgets/rinde_skeleton.dart';
import '../../../design/widgets/rinde_text_field.dart';
import '../../auth/application/session_controller.dart';
import '../../home/application/home_providers.dart' show homeTotalsProvider, todayProvider;
import '../../home/domain/home_dates.dart';
import '../../home/presentation/widgets/home_money.dart';
import '../../home/presentation/widgets/home_tap.dart';
import '../../money/application/money_providers.dart' show moneyProfileProvider;
import '../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../shell/presentation/pushed_frame.dart';
import '../application/vacas_providers.dart';
import '../data/vaca_models.dart';
import '../domain/vaca_rules.dart';
import 'widgets/contribution_sheet.dart';
import 'widgets/vaca_sheet.dart';
import 'widgets/vaca_widgets.dart';
import '../../../design/widgets/rinde_sheet.dart';
import '../../../design/widgets/rinde_row_group.dart';

/// Aviso que el detalle muestra al abrirse (el `state` de la navegación de la web).
enum VacaArrival { created, joined, movedToMetas }

/// Lo común a Metas y Vacas: la misma lista (GET /vacas) filtrada, pedida otra vez al entrar (la copia
/// puede ser de antes de un aporte hecho en otro lado), con la carga, el error con «Reintentar» y lo
/// último que llegó si falla la recarga.
mixin _VacasList<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  late bool _stale = ref.read(vacasProvider(ref.read(accountProvider)).exists);
  String? notice;

  @override
  void initState() {
    super.initState();
    if (_stale) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.invalidate(vacasProvider(ref.read(accountProvider)), asReload: true);
        setState(() => _stale = false);
      });
    }
  }

  void setNotice(String? value) {
    if (mounted) setState(() => notice = value);
  }

  Widget frame({
    required String title,
    String? lead,
    required List<Widget> Function(List<Vaca>) body,
    List<Widget> Function(List<Vaca>?)? header,
    ValueChanged<bool>? onSwipe,
  }) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final async = _stale ? const AsyncLoading<List<Vaca>>() : ref.watch(vacasProvider(account));
    final data = async.value;
    final money = moneyOf(ref);
    Widget retry() => RindeBanner(
      message: moneyErrorText(async.error!, t),
      action: RindeTextLink(label: t('Reintentar'), onPressed: () => ref.invalidate(vacasProvider(account))),
    );
    final children = <Widget>[
      Semantics(
        header: true,
        child: Text(title, style: RindeType.headline.copyWith(color: p.ink)),
      ),
      if (lead != null) ...[
        const SizedBox(height: RindeSpace.s1),
        Text(lead, style: RindeType.lead.copyWith(color: p.ink.withValues(alpha: 0.7))),
      ],
      const SizedBox(height: RindeSpace.s5),
      ...?header?.call(data),
      if (notice case final notice?) ...[
        Semantics(
          container: true,
          liveRegion: true,
          label: money.spoken(notice),
          excludeSemantics: true,
          child: RindeBanner(tone: RindeBannerTone.success, message: notice),
        ),
        const SizedBox(height: RindeSpace.s4),
      ],
      if (data == null && async.hasError && !async.isLoading)
        retry()
      else if (data == null)
        Semantics(
          container: true,
          label: t('Cargando…'),
          child: const ExcludeSemantics(
            child: Column(
              children: [
                RindeSkeleton(width: double.infinity, height: 160, radius: RindeRadius.x3),
                SizedBox(height: RindeSpace.s3),
                RindeSkeleton(width: double.infinity, height: 160, radius: RindeRadius.x3),
              ],
            ),
          ),
        )
      else ...[
        if (async.hasError) ...[retry(), const SizedBox(height: RindeSpace.s4)],
        ...body(data),
      ],
    ];
    final list = RefreshIndicator(
      color: p.brandSolid,
      backgroundColor: p.surface,
      onRefresh: () => ref.refresh(vacasProvider(account).future).then<void>((_) {}, onError: (_) {}),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s2, RindeSpace.s4, RindeSpace.s6),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 672),
              // Cada texto, su propio nodo: si no, la lista los junta en uno y TalkBack los lee antes que
              // los títulos y botones de arriba.
              child: Semantics(
                explicitChildNodes: true,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
            ),
          ),
        ],
      ),
    );
    return PushedFrame(
      fallback: Routes.plan,
      child: onSwipe == null
          ? list
          // Deslizar de lado es un atajo del selector, que sigue siendo el control (también para TalkBack).
          : GestureDetector(
              excludeFromSemantics: true,
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() > 300) onSwipe(v < 0);
              },
              child: list,
            ),
    );
  }
}

/// `/app/metas`: Metas con el selector «Personales | Grupales» arriba, para que las vacas no queden
/// escondidas al final (plan de UI/UX, fase 1). Personales: «Nueva meta», el colchón y las metas con su
/// plan y «Apartar plata». Grupales: «Nueva vaca», «Tengo un código» y las vacas (FT-0014). Las
/// cumplidas van aparte, al final. Aportar deja el gasto de ahorro en Movimientos y saca la plata de Mi
/// plata. Sin pantalla anterior, atrás va a Planear.
class MetasScreen extends ConsumerStatefulWidget {
  const MetasScreen({super.key, this.initialGroup = false});

  /// Abre en Grupales (`/app/vacas`: enlaces del Calendario, de una invitación y «Volver» de una vaca).
  final bool initialGroup;

  @override
  ConsumerState<MetasScreen> createState() => _MetasScreenState();
}

/// `/app/vacas`: la misma pantalla de Metas, abierta en Grupales.
class VacasScreen extends MetasScreen {
  const VacasScreen({super.key}) : super(initialGroup: true);
}

class _MetasScreenState extends ConsumerState<MetasScreen> with _VacasList {
  late bool _group = widget.initialGroup;

  void _show(bool group) {
    if (group == _group) return;
    // El aviso era del otro lado (por ejemplo «Apartaste …» de una meta): no se queda encima de este.
    setState(() {
      _group = group;
      notice = null;
    });
  }

  /// «Nueva vaca» ya es en grupo: lo que es solo para ti se crea con «Nueva meta» en Personales.
  Future<void> _createVaca() async {
    setNotice(null);
    final vaca = await showVacaSheet(context);
    if (vaca == null || !mounted) return;
    unawaited(context.push(Routes.vaca(vaca.id), extra: VacaArrival.created));
  }

  Future<void> _code() async {
    setNotice(null);
    final code = await showRindeSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _JoinByCode(),
    );
    if (code != null && mounted) unawaited(context.push(Routes.vacaJoin(code)));
  }

  ({num? balance, num? income, num? expense, num fixed}) _money() {
    final account = ref.watch(accountProvider);
    final profile = ref.watch(moneyProfileProvider(account)).value;
    final totals = ref.watch(homeTotalsProvider(account)).value;
    return (
      balance: profile?.money,
      income: totals?.income,
      expense: totals?.expense,
      fixed: monthlyFixed(profile?.commitments ?? const []),
    );
  }

  Future<void> _create({String? name, num? goal}) async {
    setNotice(null);
    final plata = _money();
    final income = plata.income ?? 0;
    final day = ref.read(todayProvider).day;
    final meta = await showVacaSheet(
      context,
      personal: true,
      prefillName: name,
      prefillGoal: goal,
      weeklyIncome: income > 0 ? (income / (day / 7 < 1 ? 1 : day / 7)).round() : null,
    );
    if (meta != null && mounted) unawaited(context.push(Routes.goal(meta.id), extra: VacaArrival.created));
  }

  Future<void> _save(Vaca meta) async {
    setNotice(null);
    final plata = _money();
    final saved = await showContributionSheet(
      context,
      vaca: meta,
      quick: true,
      balance: plata.balance,
      monthExpense: plata.expense,
    );
    if (saved != null && mounted) {
      setNotice(
        ref.read(trProvider)('Apartaste {value}. También quedó en tus movimientos.', {
          'value': pesos(moneyOf(ref), saved),
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    String tab(String label, List<Vaca>? all, bool group) {
      final n = all?.where((v) => v.personal != group && v.status != VacaStatus.completed).length;
      return n == null ? label : '$label ($n)';
    }

    return frame(
      title: t('¿Para qué estás ahorrando?'),
      onSwipe: _show,
      header: (all) => [
        RindeSegmented<bool>(
          options: {false: tab(t('Personales'), all, false), true: tab(t('Grupales'), all, true)},
          value: _group,
          semanticLabel: t('Metas personales o en grupo'),
          onChanged: _show,
        ),
        // La explicación de cada lado va bajo el selector: arriba cambiaría de largo y lo movería.
        const SizedBox(height: RindeSpace.s3),
        Text(
          _group
              ? '${t('Una vaca es una meta entre varias personas.')} ${t('Rinde no guarda la plata: solo lleva la cuenta de lo que pone cada uno.')}'
              : t('Cada peso que apartas sale de tu plata disponible.'),
          style: RindeType.body.copyWith(color: p.ink.withValues(alpha: 0.7)),
        ),
        const SizedBox(height: RindeSpace.s4),
        // La acción principal de cada lado, en el mismo lugar, antes de la lista.
        Wrap(
          spacing: RindeSpace.s2,
          runSpacing: RindeSpace.s2,
          children: [
            if (!_group)
              RindeButton(
                label: t('Nueva meta'),
                leading: const RindeIcon(RindeIcons.plus, size: 16, color: RindeBrand.white),
                size: RindeButtonSize.md,
                expand: false,
                onPressed: _create,
              )
            else ...[
              RindeButton(
                label: t('Nueva vaca'),
                leading: const RindeIcon(RindeIcons.plus, size: 16, color: RindeBrand.white),
                size: RindeButtonSize.md,
                expand: false,
                onPressed: _createVaca,
              ),
              RindeButton(
                label: t('Tengo un código'),
                variant: RindeButtonVariant.ghost,
                leading: RindeIcon(RindeIcons.keyRound, size: 16, color: p.ink),
                size: RindeButtonSize.md,
                expand: false,
                onPressed: _code,
              ),
            ],
          ],
        ),
        const SizedBox(height: RindeSpace.s5),
      ],
      body: _group ? _vacas : _metas,
    );
  }

  /// Las cumplidas, al final y aparte (como «Saldadas» en Deudas), con la misma tarjeta.
  List<Widget> _done(List<Widget> cards) => [
    if (cards.isNotEmpty) ...[
      const SizedBox(height: RindeSpace.s6),
      Semantics(
        header: true,
        child: Text(
          ref.watch(trProvider)('Cumplidas'),
          style: RindeType.small.w(FontWeight.w500).copyWith(color: context.palette.inkMuted),
        ),
      ),
      const SizedBox(height: RindeSpace.s2),
      for (final (i, card) in cards.indexed) ...[if (i > 0) const SizedBox(height: RindeSpace.s4), card],
    ],
  ];

  List<Widget> _metas(List<Vaca> all) {
    final t = ref.watch(trProvider);
    final plata = _money();
    final metas = all.where((v) => v.personal).toList();
    // Sin pagos fijos la tarjeta del colchón no muestra la meta: esa meta va con las demás, si no
    // quedaría sin forma de abrirla para aportar o ver lo ahorrado.
    final cushionMeta = plata.fixed > 0 ? metas.where(isCushionGoal).firstOrNull : null;
    final rest = metas.where((m) => m != cushionMeta);
    final others = rest.where((m) => m.status != VacaStatus.completed).toList();
    final completed = rest.where((m) => m.status == VacaStatus.completed);
    // Sin Mi plata leída no se sabe si hay pagos fijos: mejor no pedirlos a quien ya los tiene.
    final profileRead = ref.watch(moneyProfileProvider(ref.watch(accountProvider))).hasValue;
    return [
      if (others.isEmpty)
        HomeSurface(
          radius: RindeRadius.brX3,
          padding: const EdgeInsets.all(RindeSpace.s5),
          child: Text(
            t(
              'Ponle nombre y fecha a lo que quieres (la moto, el semestre, un viaje) y Rinde te dice cuánto apartar cada semana.',
            ),
            style: RindeType.body.copyWith(color: context.palette.ink.withValues(alpha: 0.7)),
          ),
        )
      else
        Semantics(
          container: true,
          label: t('Mis metas'),
          explicitChildNodes: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, meta) in others.indexed) ...[
                if (i > 0) const SizedBox(height: RindeSpace.s4),
                _MetaCard(meta: meta, onSave: () => _save(meta)),
              ],
            ],
          ),
        ),
      // Opción secundaria: va después de las metas propias.
      if (profileRead) ...[
        const SizedBox(height: RindeSpace.s4),
        _CushionCard(
          fixed: plata.fixed,
          meta: cushionMeta,
          onCreate: () => _create(name: t('Fondo de emergencia'), goal: plata.fixed * 3),
        ),
      ],
      ..._done([for (final meta in completed) _MetaCard(meta: meta, onSave: () => _save(meta))]),
    ];
  }

  List<Widget> _vacas(List<Vaca> all) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final vacas = all.where((v) => !v.personal && v.status != VacaStatus.completed).toList();
    final completed = all.where((v) => !v.personal && v.status == VacaStatus.completed);
    return [
      // «Aún no tienes vacas» solo si no hay ninguna: con solo cumplidas, la lista empieza en «Cumplidas».
      if (vacas.isEmpty && completed.isEmpty)
        HomeSurface(
          radius: RindeRadius.brX3,
          padding: const EdgeInsets.all(RindeSpace.s5),
          child: Column(
            children: [
              RindeIcon(RindeIcons.piggyBank, size: 40, color: p.brand),
              const SizedBox(height: RindeSpace.s3),
              Text(
                t('Aún no tienes vacas'),
                textAlign: TextAlign.center,
                style: RindeType.title.copyWith(color: p.ink),
              ),
              const SizedBox(height: RindeSpace.s1),
              Text(
                t(
                  'Crea una para el paseo, el regalo o el mercado del mes e invita a los demás. Rinde reparte la meta y les dice si van a tiempo.',
                ),
                textAlign: TextAlign.center,
                style: RindeType.small.copyWith(color: p.inkMuted),
              ),
              const SizedBox(height: RindeSpace.s4),
              RindeButton(label: t('Crear mi primera vaca'), expand: false, onPressed: _createVaca),
            ],
          ),
        )
      else if (vacas.isNotEmpty)
        Semantics(
          container: true,
          label: t('Mis vacas'),
          explicitChildNodes: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, vaca) in vacas.indexed) ...[
                if (i > 0) const SizedBox(height: RindeSpace.s4),
                _VacaCard(vaca: vaca),
              ],
            ],
          ),
        ),
      ..._done([for (final vaca in completed) _VacaCard(vaca: vaca)]),
    ];
  }
}

/// El colchón (lienzo «Metas»): 3 meses de gastos fijos y cuántos días se aguanta hoy sin ingresos.
/// Compacto (decisión del 8-dic): cifra de 20 y una sola línea; sin pagos fijos, solo una fila que lleva
/// a Pagos fijos.
class _CushionCard extends ConsumerWidget {
  const _CushionCard({required this.fixed, required this.meta, required this.onCreate});

  final num fixed;
  final Vaca? meta;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final money = moneyOf(ref);
    const white = RindeBrand.white;
    final muted = white.withValues(alpha: 0.75);
    final saved = meta?.total ?? 0;
    final c = cushion(fixed: fixed, saved: saved);
    final eyebrow = Text(
      t('Tu colchón').toUpperCase(),
      style: RindeType.eyebrow.copyWith(color: RindeBrand.success),
    );
    Widget card(List<Widget> children) => DecoratedBox(
      decoration: const BoxDecoration(color: RindeBrand.obsidian, borderRadius: RindeRadius.brX3),
      child: Padding(
        padding: const EdgeInsets.all(RindeSpace.s5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
    if (c == null) {
      return RindeRowGroup(
        label: t('Tu colchón'),
        children: [
          RindeLinkRow(
            icon: RindeIcons.piggyBank,
            label: t('Fondo de emergencia'),
            detail: t('Anota tus pagos fijos para calcularlo'),
            onTap: () => context.push(Routes.payments),
          ),
        ],
      );
    }
    final goal = meta?.goal ?? c.goal;
    final days = c.days == 1 ? t('1 día') : t('{days} días', {'days': c.days});
    final body = <Widget>[
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                eyebrow,
                const SizedBox(height: RindeSpace.s1),
                Text(meta?.name ?? t('Fondo de emergencia'), style: RindeType.title.copyWith(color: white)),
              ],
            ),
          ),
          if (!largeText(context)) const RindeArtImage(RindeArt.shield, size: 48),
        ],
      ),
      const SizedBox(height: RindeSpace.s2),
      VacaAmount(saved: saved, goal: goal, money: money, size: 20, onBrand: true),
      const SizedBox(height: RindeSpace.s2),
      RindeLine(value: goal > 0 ? saved / goal : 0, tone: RindeLineTone.brand),
      const SizedBox(height: RindeSpace.s2),
      Text(
        saved > 0
            ? t('Hoy aguantas {days} · meta: 3 meses de fijos', {'days': days})
            : t('Aún no tienes colchón · meta: 3 meses de fijos'),
        style: RindeType.small.copyWith(color: muted),
      ),
    ];
    final current = meta;
    if (current != null) {
      return HomeTap(
        onTap: () => context.push(Routes.goal(current.id)),
        radius: RindeRadius.brX3,
        child: card(body),
      );
    }
    return card([
      ...body,
      const SizedBox(height: RindeSpace.s4),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: RindeButton(
          label: t('Crear mi colchón'),
          variant: RindeButtonVariant.onBrand,
          expand: false,
          pill: true,
          onPressed: onCreate,
        ),
      ),
    ]);
  }
}

/// Tarjeta de una meta: para cuándo, cuánto lleva, si va a tiempo, qué hacer y «Apartar plata».
class _MetaCard extends ConsumerWidget {
  const _MetaCard({required this.meta, required this.onSave});

  final Vaca meta;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final money = moneyOf(ref);
    final region = ref.watch(appRegionProvider);
    final today = isoDay(ref.watch(todayProvider));
    final chip = paceChip(t, meta);
    final pace = chip == null ? null : VacaChip(chip.label, color: chip.good ? p.positive : p.brand);
    // Con la letra agrandada el chip baja debajo del nombre: al lado, en portugués no cabía a 320.
    final stacked = largeText(context);
    final days = meta.projection.daysLeft ?? 0;
    final when = meta.deadline != null
        ? t('Para el {deadline}{v2}', {
            'deadline': vacaDate(meta.deadline!, today, region),
            'v2': days > 0
                ? ' · ${_lower(days == 1 ? t('Falta 1 día') : t('Faltan {days} días', {'days': days}))}'
                : '',
          })
        : deadlineText(t, meta, today, region, withDate: false);
    return HomeSurface(
      radius: RindeRadius.brX3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeTap(
            onTap: () => context.push(Routes.goal(meta.id)),
            radius: const BorderRadius.vertical(top: Radius.circular(RindeRadius.x3)),
            scale: 1,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(RindeSpace.s5, RindeSpace.s5, RindeSpace.s5, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // shortcut: la meta no guarda un objeto elegido; se deduce del nombre. Añadir el
                      // campo al servidor cuando se quiera elegir a mano.
                      if (!stacked) ...[
                        CategoryBadge(
                          art: suggestCategoryArt(meta.name) ?? RindeArt.star,
                          colorKey: 'emerald',
                          size: 44,
                        ),
                        const SizedBox(width: RindeSpace.s3),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              meta.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: RindeType.title.copyWith(color: p.ink),
                            ),
                            Text(when, style: RindeType.small.copyWith(color: p.inkMuted)),
                            if (stacked && pace != null) ...[const SizedBox(height: RindeSpace.s1), pace],
                          ],
                        ),
                      ),
                      if (!stacked) ?pace,
                    ],
                  ),
                  const SizedBox(height: RindeSpace.s4),
                  VacaAmount(saved: meta.total, goal: meta.goal, money: money, size: 26),
                  const SizedBox(height: RindeSpace.s2),
                  // La meta lleva la línea de Rinde, como Metas.jsx (RindeLine tone="surface").
                  Semantics(
                    label: t('Avance:'),
                    value: formatPercent(meta.percentage, formatFor(region)),
                    child: RindeLine(value: meta.goal > 0 ? meta.total / meta.goal : 0),
                  ),
                  if (meta.status != VacaStatus.completed && meta.projection.remaining > 0) ...[
                    const SizedBox(height: RindeSpace.s2),
                    MoneyText(
                      t('Te faltan {value}', {'value': pesos(money, meta.projection.remaining)}),
                      money: money,
                      style: RindeType.small.tabular.w(FontWeight.w500).copyWith(color: p.ink),
                    ),
                  ],
                  const SizedBox(height: RindeSpace.s3),
                  MoneyText(
                    metaAdvice(t, meta, money, today, region),
                    money: money,
                    style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.7)),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(RindeSpace.s5, RindeSpace.s3, RindeSpace.s5, RindeSpace.s5),
            child: meta.status == VacaStatus.active
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: RindeButton(
                      label: t('Apartar plata'),
                      variant: RindeButtonVariant.outline,
                      expand: false,
                      pill: true,
                      onPressed: onSave,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de una vaca: avance del grupo y lo que le falta al usuario.
class _VacaCard extends ConsumerWidget {
  const _VacaCard({required this.vaca});

  final Vaca vaca;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final money = moneyOf(ref);
    final region = ref.watch(appRegionProvider);
    final today = isoDay(ref.watch(todayProvider));
    final format = formatFor(region);
    return HomeTap(
      onTap: () => context.push(Routes.vaca(vaca.id)),
      radius: RindeRadius.brX2,
      child: HomeSurface(
        padding: const EdgeInsets.all(RindeSpace.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!largeText(context)) ...[
                  const CategoryBadge(art: RindeArt.group, colorKey: 'fuchsia', size: 40),
                  const SizedBox(width: RindeSpace.s3),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        vaca.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink),
                      ),
                      // Íconos de personas y de calendario, como Vacas.jsx: el número dice que son miembros.
                      Wrap(
                        spacing: RindeSpace.s3,
                        runSpacing: 2,
                        children: [
                          for (final (icon, text) in [
                            (RindeIcons.users, '${vaca.membersCount}'),
                            (RindeIcons.calendarClock, deadlineText(t, vaca, today, region, withDate: false)),
                          ])
                            // El ícono va dentro del texto: con letra grande el plazo se parte, no se corta.
                            Text.rich(
                              TextSpan(
                                children: [
                                  WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: RindeIcon(icon, size: 14, color: p.inkMuted),
                                  ),
                                  TextSpan(text: ' $text'),
                                ],
                              ),
                              style: RindeType.small.copyWith(color: p.inkMuted),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                VacaChip(vacaStatusLabel(t, vaca.status), color: vacaStatusColor(p, vaca.status)),
              ],
            ),
            const SizedBox(height: RindeSpace.s4),
            VacaAmount(saved: vaca.total, goal: vaca.goal, money: money, size: 24, weight: FontWeight.w600),
            const SizedBox(height: RindeSpace.s2),
            VacaProgress(
              percentage: vaca.percentage,
              color: vacaStatusColor(p, vaca.status),
              label: t('Avance de {name}', {'name': vaca.name}),
              valueText: formatPercent(vaca.percentage, format),
            ),
            const SizedBox(height: RindeSpace.s3),
            Row(
              children: [
                Expanded(
                  child: MoneyText(
                    '${t('Tu parte:')} ${pesos(money, vaca.myContributed)} ${t('de')} ${pesos(money, vaca.myQuota)}',
                    money: money,
                    style: RindeType.small.tabular.copyWith(color: p.inkMuted),
                  ),
                ),
                VacaChip(memberStatusLabel(t, vaca.myStatus), color: memberStatusColor(p, vaca.myStatus)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// «Unirme a una vaca» (JoinByCode.jsx): devuelve el código limpio para abrir su invitación.
class _JoinByCode extends ConsumerStatefulWidget {
  const _JoinByCode();

  @override
  ConsumerState<_JoinByCode> createState() => _JoinByCodeState();
}

class _JoinByCodeState extends ConsumerState<_JoinByCode> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String get _clean => _code.text.trim().toUpperCase();
  bool get _valid => RegExp(r'^[A-Z0-9]{4,8}$').hasMatch(_clean);

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    void submit() {
      if (_valid) Navigator.of(context).pop(_clean);
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s6, RindeSpace.s4, RindeSpace.s6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(t('Unirme a una vaca'), style: RindeType.title.copyWith(color: p.ink)),
            ),
            const SizedBox(height: RindeSpace.s1),
            Text(
              t('Escribe el código que te compartieron.'),
              style: RindeType.small.copyWith(color: p.inkMuted),
            ),
            const SizedBox(height: RindeSpace.s4),
            RindeTextField(
              label: t('Código de invitación'),
              controller: _code,
              hint: t('Ej. K7M2QX'),
              maxLength: 8,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => submit(),
            ),
            const SizedBox(height: RindeSpace.s4),
            RindeButton(label: t('Ver la invitación'), onPressed: _valid ? submit : null),
          ],
        ),
      ),
    );
  }
}

/// A mitad de frase va en minúscula («Para el 12 dic · faltan 3 días», Metas.jsx).
String _lower(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);
