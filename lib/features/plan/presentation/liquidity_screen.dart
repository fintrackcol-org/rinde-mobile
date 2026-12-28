import 'dart:math' as math;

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
import '../../movements/presentation/widgets/category_icon.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_spinner.dart';
import '../../auth/application/session_controller.dart';
import '../../cards/domain/card_rules.dart' show shortCardDate;
import '../../home/application/home_providers.dart' show freeHeroProvider, homeFreeProvider;
import '../../home/data/home_models.dart' show FreeStatus;
import '../../home/domain/home_view.dart' show HeroFree;
import '../../home/presentation/widgets/home_money.dart';
import '../../home/presentation/widgets/home_tap.dart';
import '../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../shell/presentation/pushed_frame.dart';
import '../application/plan_providers.dart';
import '../data/plan_models.dart';
import '../domain/plan_rules.dart';
import 'widgets/plan_widgets.dart' show StaleNotice;

/// `/app/liquidez` (Liquidity.jsx): la plata día por día que proyecta el SERVIDOR (lo que debo baja
/// el saldo; lo que me deben no suma), por qué faltaría y cómo evitarlo. La app no recalcula nada:
/// pinta los días, el hueco, el tope diario y los supuestos tal como llegan. Sin pantalla anterior,
/// atrás va a Mi plata.
class LiquidityScreen extends ConsumerWidget {
  const LiquidityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final async = ref.watch(liquidityProvider(account));
    final data = async.value;

    final children = <Widget>[
      Text(
        t('Lo que tienes, lo que gastas y lo que debes pagar, día por día.'),
        style: RindeType.lead.copyWith(color: p.ink.withValues(alpha: 0.7)),
      ),
      const SizedBox(height: RindeSpace.s5),
    ];
    if (data == null && async.hasError && !async.isLoading) {
      children.add(
        RindeBanner(
          message: moneyErrorText(async.error!, t),
          action: RindeTextLink(
            label: t('Reintentar'),
            onPressed: () => ref.invalidate(liquidityProvider(account)),
          ),
        ),
      );
    } else if (data == null) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: RindeSpace.s6),
          child: Semantics(
            label: t('Calculando tu plata'),
            child: const Center(child: ExcludeSemantics(child: RindeSpinner())),
          ),
        ),
      );
    } else if (!data.ready || !data.hasData) {
      children.add(
        HomeSurface(
          padding: const EdgeInsets.all(RindeSpace.s5),
          child: Column(
            children: [
              Text(
                t('Agrega tus pagos del mes para ver si te alcanza.'),
                textAlign: TextAlign.center,
                style: RindeType.bodyMedium.copyWith(color: p.ink),
              ),
              const SizedBox(height: RindeSpace.s1),
              Text(
                t(
                  'Con lo que tienes y tus pagos (arriendo, servicios, tarjetas) te decimos si te va a faltar plata y cuándo.',
                ),
                textAlign: TextAlign.center,
                style: RindeType.small.copyWith(color: p.inkMuted),
              ),
              const SizedBox(height: RindeSpace.s3),
              // Sin Mi plata (saldo o ingreso) no hay proyección: eso se arregla en Mi plata. Con Mi plata lista
              // pero sin nada que proyectar, faltan los pagos fijos.
              data.ready
                  ? HomeLink(label: t('Ir a Pagos fijos'), onTap: () => context.push(Routes.payments))
                  : HomeLink(label: t('Ir a Mi plata'), onTap: () => context.push(Routes.myMoney)),
            ],
          ),
        ),
      );
    } else {
      if (async.hasError) children.add(const StaleNotice());
      children.add(_Detail(data: data));
    }

    return PushedFrame(
      title: t('Tu plata en los próximos días'),
      fallback: Routes.plan,
      child: RefreshIndicator(
        color: p.brandSolid,
        backgroundColor: p.surface,
        onRefresh: () {
          ref.invalidate(homeFreeProvider(account));
          return ref.refresh(liquidityProvider(account).future).then<void>((_) {}, onError: (_) {});
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s2, RindeSpace.s4, RindeSpace.s6),
          children: children,
        ),
      ),
    );
  }
}

class _Detail extends ConsumerWidget {
  const _Detail({required this.data});

  final Liquidity data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final home = moneyOf(ref);
    // Como la web: los montos de la proyección se muestran redondeados.
    String money(num amount) => home(amount.round());
    final free = switch (ref.watch(freeHeroProvider)) {
      HeroFree(money: final free) => free,
      _ => null,
    };
    final (icon, color) = switch (free?.status == FreeStatus.negative ? 'falta' : data.risk) {
      'falta' => (RindeIcons.circleAlert, p.negative),
      'riesgo' => (RindeIcons.triangleAlert, p.caution),
      _ => (RindeIcons.circleCheck, p.positive),
    };
    final message = liquidityMessage(data, t, region, money, free: free);
    final shortfall = data.firstShortfall;
    final tips = avoidTips(data, t, money);
    final until = shortCardDate(data.until!, region);
    final today = data.today ?? data.days.first.date;
    // «Por qué pasa»: con la letra agrandada el monto baja debajo del nombre (al lado no cabía) y, si
    // aun así no cabe, se achica: un monto partido no sirve.
    final stacked = largeText(context);
    Widget causeAmount(num amount) => MoneyText(
      '-${money(amount)}',
      money: home,
      fit: true,
      style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink),
    );

    Widget panel(List<Widget> children) => HomeSurface(
      padding: const EdgeInsets.all(RindeSpace.s4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
    Widget heading(String text) => Semantics(
      header: true,
      child: Text(text, style: RindeType.small.w(FontWeight.w600).copyWith(color: p.ink)),
    );
    Widget figure(String label, Widget value) => Expanded(
      child: panel([
        Text(label, style: RindeType.caption.copyWith(color: p.inkMuted)),
        const SizedBox(height: RindeSpace.s1),
        value,
      ]),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: t('Resumen'),
          child: DecoratedBox(
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: RindeRadius.brX2),
            child: Padding(
              padding: const EdgeInsets.all(RindeSpace.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: RindeIcon(icon, color: color),
                      ),
                      const SizedBox(width: RindeSpace.s2),
                      Expanded(
                        child: MoneyText(
                          message.title,
                          money: home,
                          style: RindeType.title.copyWith(color: color),
                        ),
                      ),
                    ],
                  ),
                  if (message.detail case final detail?) ...[
                    const SizedBox(height: RindeSpace.s1),
                    MoneyText(
                      detail,
                      money: home,
                      style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.7)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: RindeSpace.s4),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              figure(
                t('Tienes hoy'),
                MoneyText(
                  money(data.money),
                  money: home,
                  fit: true,
                  style: RindeType.figure.copyWith(color: p.ink),
                ),
              ),
              const SizedBox(width: RindeSpace.s3),
              figure(
                t('Gastas al día'),
                MoneyText(
                  data.pace == null ? '—' : money(data.pace!),
                  money: home,
                  fit: true,
                  style: RindeType.figure.copyWith(color: p.ink),
                ),
              ),
            ],
          ),
        ),
        if (data.assumptions.isNotEmpty) ...[
          const SizedBox(height: RindeSpace.s3),
          for (final a in data.assumptions)
            Padding(
              padding: const EdgeInsets.only(bottom: RindeSpace.s1),
              child: Text(a, style: RindeType.small.copyWith(color: p.inkSoft)),
            ),
        ],
        const SizedBox(height: RindeSpace.s4),
        panel([
          heading('${t('Día por día, hasta el')} $until'),
          const SizedBox(height: RindeSpace.s3),
          Semantics(
            label: shortfall != null
                ? t('El {date} la plata queda en negativo.', {'date': shortCardDate(shortfall.date, region)})
                : t('La plata no baja de cero hasta el {until}.', {'until': until}),
            child: _DayByDay(days: data.days, shortfallDate: shortfall?.date, money: home),
          ),
        ]),
        if (shortfall != null) ...[
          const SizedBox(height: RindeSpace.s4),
          panel([
            heading(t('Por qué pasa')),
            const SizedBox(height: RindeSpace.s3),
            for (final c in shortfall.causes) ...[
              LayoutBuilder(
                builder: (context, box) => Row(
                  children: [
                    if (!stacked) ...[
                      CommitmentBadge(kind: c.kind, name: c.name, size: 36),
                      const SizedBox(width: RindeSpace.s3),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: RindeType.bodyMedium.copyWith(color: p.ink),
                          ),
                          Text(
                            '${_kindText(t, c.kind)} · '
                            '${shortCardDate(c.date == null || c.date!.compareTo(today) < 0 ? today : c.date!, region)}',
                            style: RindeType.caption.copyWith(color: p.inkMuted),
                          ),
                          if (stacked) causeAmount(c.amount),
                        ],
                      ),
                    ),
                    // El monto ocupa como mucho media fila y se achica si no cabe.
                    if (!stacked)
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                        child: causeAmount(c.amount),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: RindeSpace.s2),
            ],
            if (data.pace case final pace?)
              MoneyText(
                '${t('Y tu gasto normal de unos')} ${money(pace)} ${t('al día.')}',
                money: home,
                style: RindeType.caption.copyWith(color: p.inkMuted),
              ),
          ]),
        ],
        if (tips.isNotEmpty) ...[
          const SizedBox(height: RindeSpace.s4),
          panel([
            Row(
              children: [
                RindeIcon(RindeIcons.lightbulb, size: 16, color: p.caution),
                const SizedBox(width: RindeSpace.s2),
                Expanded(child: heading(t('Cómo evitarlo'))),
              ],
            ),
            const SizedBox(height: RindeSpace.s3),
            for (final tip in tips)
              Padding(
                padding: const EdgeInsets.only(bottom: RindeSpace.s2),
                child: MoneyText(
                  '•  $tip',
                  money: home,
                  style: RindeType.small.copyWith(color: p.ink),
                ),
              ),
            Text(
              t('Son sugerencias: Rinde no mueve ni cambia tus pagos.'),
              style: RindeType.caption.copyWith(color: p.inkMuted),
            ),
          ]),
        ],
        const SizedBox(height: RindeSpace.s4),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: RindeSpace.s2,
          runSpacing: RindeSpace.s2,
          children: [
            RindeTextLink(
              label: t('Ver el calendario de pagos'),
              onPressed: () => context.push(Routes.calendar),
            ),
            RindeTextLink(label: t('Editar mis pagos fijos'), onPressed: () => context.push(Routes.payments)),
          ],
        ),
      ],
    );
  }
}

/// Qué es cada pago, en palabras (KIND_TEXT de Liquidity.jsx).
String _kindText(Tr t, String kind) => switch (kind) {
  'compromiso' => t('Pago del mes'),
  'card' => t('Tarjeta'),
  'vaca' => t('Tu aporte a la vaca'),
  'deuda' => t('Cuenta por pagar'),
  _ => t('Pago'),
};

/// La gráfica de LiquidityChart.jsx: fechas abajo, montos cortos a la izquierda (sin ellos si los
/// montos van ocultos) y, al tocar o arrastrar sobre un día, cuánto queda y qué entra y sale ese día.
class _DayByDay extends ConsumerStatefulWidget {
  const _DayByDay({required this.days, required this.shortfallDate, required this.money});

  final List<LiquidityDay> days;
  final String? shortfallDate;
  final HomeMoney money;

  @override
  ConsumerState<_DayByDay> createState() => _DayByDayState();
}

class _DayByDayState extends ConsumerState<_DayByDay> {
  int? _selected;

  void _pick(Offset at, double width) {
    final n = widget.days.length;
    if (n == 0) return;
    final geo = _ChartGeometry(width: width, height: 0, showY: !widget.money.hidden);
    final i = n == 1 ? 0 : ((at.dx - geo.left) / (geo.plotWidth / (n - 1))).round().clamp(0, n - 1);
    setState(() => _selected = i);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final format = formatFor(region);
    final money = widget.money;
    String amount(num v) => money(v.round());
    final selected = _selected == null || _selected! >= widget.days.length ? null : widget.days[_selected!];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 220,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _pick(d.localPosition, box.maxWidth),
              onHorizontalDragUpdate: (d) => _pick(d.localPosition, box.maxWidth),
              child: CustomPaint(
                size: Size(box.maxWidth, 220),
                painter: _LiquidityChart(
                  days: widget.days,
                  shortfallDate: widget.shortfallDate,
                  selected: _selected,
                  line: p.brand,
                  zero: p.negative,
                  surface: p.surface,
                  label: RindeType.caption.copyWith(color: p.inkMuted),
                  // Ocultos, el eje va sin cifras (como la web).
                  yLabel: money.hidden ? null : (v) => v == 0 ? '0' : format.compactMoney(v, region.language),
                  xLabel: (d) => shortCardDate(d.date, region),
                ),
              ),
            ),
          ),
        ),
        // El cuadro del día tocado (DayTooltip): cuánto queda y lo que entra y sale.
        if (selected != null)
          Semantics(
            container: true,
            liveRegion: true,
            child: Container(
              margin: const EdgeInsets.only(top: RindeSpace.s2),
              padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: RindeRadius.brXl,
                border: Border.all(color: p.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    shortCardDate(selected.date, region),
                    style: RindeType.small.w(FontWeight.w500).copyWith(color: p.ink),
                  ),
                  MoneyText(
                    '${selected.end < 0 ? t('Te faltan ') : t('Te quedan ')}${amount(selected.end.abs())}',
                    money: money,
                    style: RindeType.small.tabular.copyWith(
                      color: selected.end < 0 ? p.negative : p.ink.withValues(alpha: 0.7),
                    ),
                  ),
                  for (final e in selected.events)
                    MoneyText(
                      e.kind == 'esperado'
                          ? '${e.name} ${t('(esperado): +')}${amount(e.amount)}'
                          : '${e.name}: -${amount(e.amount)}',
                      money: money,
                      style: RindeType.caption.copyWith(
                        color: e.kind == 'esperado' ? p.positive : p.ink.withValues(alpha: 0.6),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Dónde va cada cosa en la gráfica: margen izquierdo para los montos, abajo para las fechas.
class _ChartGeometry {
  _ChartGeometry({required this.width, required this.height, required this.showY});

  final double width;
  final double height;
  final bool showY;

  double get left => showY ? 60 : 8;
  static const right = 8.0;
  static const top = 12.0;
  static const bottom = 24.0;
  double get plotWidth => width - left - right;
  double get plotHeight => height - top - bottom;
}

/// La línea de la plata al final de cada día con su área, la línea del 0 punteada en rojo, un punto en
/// cada día con pagos y el del hueco en rojo y más grande; el día elegido con una raya vertical.
class _LiquidityChart extends CustomPainter {
  _LiquidityChart({
    required this.days,
    required this.shortfallDate,
    required this.selected,
    required this.line,
    required this.zero,
    required this.surface,
    required this.label,
    required this.yLabel,
    required this.xLabel,
  });

  final List<LiquidityDay> days;
  final String? shortfallDate;
  final int? selected;
  final Color line;
  final Color zero;
  final Color surface;
  final TextStyle label;
  final String Function(double value)? yLabel;
  final String Function(LiquidityDay day) xLabel;

  void _text(Canvas canvas, String text, Offset at, {TextAlign align = TextAlign.left, double? maxWidth}) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: label),
      textDirection: TextDirection.ltr,
      textAlign: align,
      maxLines: 1,
    )..layout(maxWidth: maxWidth ?? double.infinity);
    final dx = switch (align) {
      TextAlign.right => at.dx - tp.width,
      TextAlign.center => at.dx - tp.width / 2,
      _ => at.dx,
    };
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    final geo = _ChartGeometry(width: size.width, height: size.height, showY: yLabel != null);
    final values = [for (final d in days) d.end.toDouble()];
    final top = math.max(0.0, values.reduce(math.max));
    final bottom = math.min(0.0, values.reduce(math.min));
    final range = top - bottom == 0 ? 1.0 : top - bottom;
    final pad = geo.left;
    double x(int i) =>
        days.length == 1 ? pad + geo.plotWidth / 2 : pad + i * geo.plotWidth / (days.length - 1);
    double y(double v) => _ChartGeometry.top + (top - v) / range * geo.plotHeight;

    // Líneas guía y montos del eje (arriba, el 0 y abajo), como el CartesianGrid de la web.
    final grid = Paint()
      ..color = label.color!.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (final v in {top, 0.0, bottom}) {
      canvas.drawLine(Offset(pad, y(v)), Offset(size.width - _ChartGeometry.right, y(v)), grid);
      if (yLabel case final format?) _text(canvas, format(v), Offset(pad - 6, y(v)), align: TextAlign.right);
    }
    // Fechas: la primera, la del medio y la última.
    for (final i in {0, days.length ~/ 2, days.length - 1}) {
      final align = i == 0
          ? TextAlign.left
          : i == days.length - 1
          ? TextAlign.right
          : TextAlign.center;
      _text(canvas, xLabel(days[i]), Offset(x(i), size.height - _ChartGeometry.bottom / 2), align: align);
    }
    if (selected case final s? when s < days.length) {
      canvas.drawLine(
        Offset(x(s), _ChartGeometry.top),
        Offset(x(s), _ChartGeometry.top + geo.plotHeight),
        Paint()
          ..color = label.color!.withValues(alpha: 0.25)
          ..strokeWidth = 1,
      );
    }

    final path = Path()..moveTo(x(0), y(values[0]));
    for (var i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    final area = Path.from(path)
      ..lineTo(x(values.length - 1), y(bottom))
      ..lineTo(x(0), y(bottom))
      ..close();
    canvas.drawPath(area, Paint()..color = line.withValues(alpha: 0.1));

    // El 0, punteado.
    final zeroY = y(0);
    final dash = Paint()
      ..color = zero
      ..strokeWidth = 1;
    for (var dx = pad; dx < size.width - _ChartGeometry.right; dx += 8) {
      canvas.drawLine(
        Offset(dx, zeroY),
        Offset(math.min(dx + 4, size.width - _ChartGeometry.right), zeroY),
        dash,
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );

    for (var i = 0; i < days.length; i++) {
      final d = days[i];
      final hole = d.date == shortfallDate;
      final picked = i == selected;
      if (!hole && !picked && !d.events.any((e) => e.kind != 'esperado')) continue;
      final center = Offset(x(i), y(values[i]));
      canvas.drawCircle(center, hole ? 8 : 6, Paint()..color = surface);
      canvas.drawCircle(center, hole ? 6 : (picked ? 5 : 4), Paint()..color = hole ? zero : line);
    }
  }

  @override
  bool shouldRepaint(_LiquidityChart old) =>
      old.days != days ||
      old.shortfallDate != shortfallDate ||
      old.selected != selected ||
      old.line != line ||
      old.surface != surface ||
      old.label != label ||
      (old.yLabel == null) != (yLabel == null);
}
