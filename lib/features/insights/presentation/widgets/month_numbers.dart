import 'dart:math' as math;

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
import '../../../../design/widgets/rinde_art.dart';
import '../../../movements/presentation/widgets/category_icon.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_line.dart';
import '../../../../design/widgets/rinde_spinner.dart';
import '../../../account/presentation/widgets/account_sheet.dart' show showAccountSheet;
import '../../../auth/application/session_controller.dart';
import '../../../home/application/home_providers.dart'
    show homeBudgetsProvider, homeCategoryNamesProvider, todayProvider;
import '../../../home/domain/home_dates.dart' show isoDay;
import '../../../home/presentation/widgets/home_tap.dart' show HomeSurface, HomeTap;
import '../../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../../movements/presentation/list/movement_dates.dart' show MovementPeriod;
import '../../../period/application/period_providers.dart' show periodSummaryProvider;
import '../../application/insights_providers.dart';
import '../../data/month_analytics.dart';
import '../../domain/analytics_rules.dart';

Color _tone(RindePalette p, Tone tone) => switch (tone) {
  Tone.positive => p.positive,
  Tone.caution => p.caution,
  Tone.negative => p.negative,
  Tone.neutral => p.brand,
};

/// La tarjeta de Consejos (Insights.jsx en celular): el puntaje y su nivel; abre «Tu mes en números».
/// Sin datos (o mientras carga) dice «Tu mes en números» con un guion.
class HealthCard extends ConsumerWidget {
  const HealthCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final data = ref.watch(analyticsProvider(ref.watch(accountProvider))).value;
    final health = data != null && !data.empty ? data : null;
    final level = health == null ? null : levelOf(health.level, t);
    return HomeTap(
      // En orden, aunque en pantalla el número va primero.
      label: level == null
          ? '${t('Salud financiera')}. ${t('Tu mes en números')}'
          : '${t('Salud financiera')}: ${health!.score} ${t('de 100')}, ${level.label}',
      onTap: () =>
          showAccountSheet<void>(context, title: t('Tu mes en números'), child: const MonthNumbers()),
      child: HomeSurface(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(color: p.wash, borderRadius: RindeRadius.brX2),
              alignment: Alignment.center,
              child: Text(
                health == null ? '–' : '${health.score}',
                semanticsLabel: health == null ? null : '${health.score} ${t('de 100')}',
                style: RindeType.headline.tabular.copyWith(color: p.ink),
              ),
            ),
            const SizedBox(width: RindeSpace.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('Salud financiera'),
                    style: RindeType.control.copyWith(color: p.ink.withValues(alpha: 0.7)),
                  ),
                  Text(
                    level?.label ?? t('Tu mes en números'),
                    style: RindeType.title.copyWith(color: level == null ? p.ink : _tone(p, level.tone)),
                  ),
                ],
              ),
            ),
            RindeIcon(RindeIcons.chevronRight, color: p.ink.withValues(alpha: 0.4)),
          ],
        ),
      ),
    );
  }
}

/// «Tu mes en números» (MonthAnalytics.jsx): puntaje con la acción que más lo sube, proyección de
/// fin de mes, gastos hormiga y cómo se arma el puntaje. Lo calcula el servidor, sin IA.
class MonthNumbers extends ConsumerWidget {
  const MonthNumbers({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final async = ref.watch(analyticsProvider(account));
    final data = async.value;
    if (data == null && async.isLoading) {
      return _Loading(t('Calculando…'));
    }
    if (data == null) {
      return Semantics(
        liveRegion: true,
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(moneyErrorText(async.error!, t), style: RindeType.small.copyWith(color: p.negative)),
            RindeTextLink(
              label: t('Reintentar'),
              onPressed: () => ref.invalidate(analyticsProvider(account)),
            ),
          ],
        ),
      );
    }
    if (data.empty) {
      return Text(
        t('Registra movimientos este mes para ver tu puntaje y tu proyección.'),
        style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.7)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Score(data: data),
        const SizedBox(height: RindeSpace.s4),
        _Action(data: data),
        const SizedBox(height: RindeSpace.s8),
        _Pace(data: data),
        const SizedBox(height: RindeSpace.s8),
        _SmallExpenses(data: data),
        const SizedBox(height: RindeSpace.s8),
        _Parts(parts: data.parts),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: RindeSpace.s6),
      child: Row(
        children: [
          RindeSpinner(size: 16, color: p.inkMuted),
          const SizedBox(width: RindeSpace.s2),
          Flexible(
            child: Text(text, style: RindeType.body.copyWith(color: p.inkMuted)),
          ),
        ],
      ),
    );
  }
}

/// Ícono y título de cada bloque (text-sm, ink/70).
class _BlockTitle extends StatelessWidget {
  const _BlockTitle(this.icon, this.text);
  final RindeIcons icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = context.palette.ink.withValues(alpha: 0.7);
    return Semantics(
      header: true,
      child: Row(
        children: [
          RindeIcon(icon, size: 16, color: color),
          const SizedBox(width: RindeSpace.s2),
          Flexible(
            child: Text(text, style: RindeType.label.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}

/// Puntaje de 0 a 100 en un anillo, con su nivel y el cambio frente al mes pasado.
class _Score extends ConsumerWidget {
  const _Score({required this.data});
  final MonthAnalytics data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final level = levelOf(data.level, t);
    final change = scoreChange(data.score, data.previousScore, data.month, t, ref.watch(appRegionProvider));
    final changeColor = switch (change?.direction) {
      1 => p.positive,
      -1 => p.negative,
      _ => p.inkMuted,
    };
    // En orden, aunque en pantalla el anillo va primero.
    return Semantics(
      container: true,
      label:
          '${t('Salud financiera')}: ${data.score} ${t('de 100')}, ${level.label}'
          '${change == null ? '' : '. ${change.text}'}',
      excludeSemantics: true,
      child: HomeSurface(
        padding: const EdgeInsets.all(RindeSpace.s4),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 96,
              child: CustomPaint(
                painter: _Ring(score: data.score, track: p.line, color: _tone(p, level.tone)),
                child: Center(
                  child: Text(
                    '${data.score}',
                    semanticsLabel: '${data.score} ${t('de 100')}',
                    style: RindeType.headline.tabular.copyWith(color: p.ink),
                  ),
                ),
              ),
            ),
            const SizedBox(width: RindeSpace.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _BlockTitle(RindeIcons.heartPulse, t('Salud financiera')),
                  const SizedBox(height: RindeSpace.s1),
                  Text(
                    level.label,
                    style: RindeType.headline.copyWith(fontSize: 20, color: _tone(p, level.tone)),
                  ),
                  if (change != null) ...[
                    const SizedBox(height: RindeSpace.s1),
                    Row(
                      children: [
                        RindeIcon(
                          switch (change.direction) {
                            1 => RindeIcons.arrowUpRight,
                            -1 => RindeIcons.arrowDownRight,
                            _ => RindeIcons.minus,
                          },
                          size: 14,
                          color: changeColor,
                        ),
                        const SizedBox(width: RindeSpace.s1),
                        Flexible(
                          child: Text(
                            change.text,
                            style: RindeType.caption.w(FontWeight.w500).copyWith(color: changeColor),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring({required this.score, required this.track, required this.color});
  final int score;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // viewBox 100, r 42, trazo 10, como el SVG de la web.
    final scale = size.width / 100;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: 42 * scale);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10 * scale
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, stroke..color = track);
    if (score > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * score.clamp(0, 100) / 100,
        false,
        stroke..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_Ring old) => old.score != score || old.color != color || old.track != track;
}

/// La acción que más sube el puntaje, con a dónde ir para hacerla; o «Vas muy bien».
class _Action extends ConsumerWidget {
  const _Action({required this.data});
  final MonthAnalytics data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final action = nextAction(data, t, moneyOf(ref).shown);
    if (action == null) {
      return Container(
        padding: const EdgeInsets.all(RindeSpace.s4),
        decoration: BoxDecoration(color: p.positive.withValues(alpha: 0.1), borderRadius: RindeRadius.brX2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RindeIcon(RindeIcons.circleCheck, color: p.positive),
            const SizedBox(width: RindeSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('Vas muy bien'),
                    style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink),
                  ),
                  const SizedBox(height: RindeSpace.s1),
                  Text(
                    t('Todas las partes de tu puntaje están en buen nivel. Sigue así.'),
                    style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.75)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(RindeSpace.s4),
      decoration: BoxDecoration(color: p.brandSoft.withValues(alpha: 0.6), borderRadius: RindeRadius.brX2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RindeIcon(RindeIcons.lightbulb, color: p.brand),
          const SizedBox(width: RindeSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('Lo que más te sube el puntaje').toUpperCase(),
                  style: RindeType.eyebrow.copyWith(color: p.brand),
                ),
                const SizedBox(height: RindeSpace.s1),
                Text(action.title, style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink)),
                const SizedBox(height: RindeSpace.s1),
                Text(action.detail, style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.75))),
                const SizedBox(height: RindeSpace.s3),
                Wrap(
                  spacing: RindeSpace.s3,
                  runSpacing: RindeSpace.s2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: RindeSpace.s1),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(RindeRadius.pill),
                      ),
                      child: Text(
                        '${t('Hasta +')}${action.gain} ${t('puntos')}',
                        style: RindeType.caption.w(FontWeight.w500).copyWith(color: p.brand),
                      ),
                    ),
                    if (action.to case final to?)
                      RindeTextLink(
                        label: '${action.cta} →',
                        semanticsLabel: action.cta,
                        color: p.brand,
                        onPressed: () {
                          Navigator.of(context).pop();
                          context.push(to);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ritmo de gasto: la proyección en texto y la gráfica de lo gastado, la proyección y los ingresos.
class _Pace extends ConsumerWidget {
  const _Pace({required this.data});
  final MonthAnalytics data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    // Con «ocultar montos», la máscara en cada cifra (también en el eje).
    final f = moneyOf(ref).shown;
    final pr = data.projection;
    // En rojo solo si ni con lo que aún podría entrar alcanza: un ingreso pendiente no es una alarma.
    final over = pr.income > 0 && pr.balance + pr.possibleIncome < 0;
    final note = StringBuffer(
      '${t('Llevas')} ${f.money(pr.spent)} ${t('en el día')} ${data.day} ${t('de')} ${data.daysInMonth}.',
    );
    if (pr.pendingFixed > 0) {
      note.write(
        t(' Incluye {pendingFixed} de arriendo o servicios que aún no registras.', {
          'pendingFixed': f.money(pr.pendingFixed),
        }),
      );
    }
    if (pr.oneOff > 0) {
      note.write(
        t(' Las compras grandes ({oneOff}) se cuentan una sola vez.', {'oneOff': f.money(pr.oneOff)}),
      );
    }
    final muted = p.ink.withValues(alpha: 0.6);
    Widget legend(String text, Widget mark) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 6),
        Text(text, style: RindeType.caption.copyWith(color: p.ink.withValues(alpha: 0.7))),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BlockTitle(RindeIcons.calendarClock, t('Proyección a fin de mes')),
        const SizedBox(height: RindeSpace.s2),
        Text(
          pr.available ? f.money(pr.projected) : '—',
          style: RindeType.headline.tabular.copyWith(color: over ? p.negative : p.ink),
        ),
        const SizedBox(height: RindeSpace.s1),
        Text(
          projectionMessage(pr, t, f),
          style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.75)),
        ),
        const SizedBox(height: RindeSpace.s1),
        Text(note.toString(), style: RindeType.caption.copyWith(color: muted)),
        if (pr.possibleIncome > 0) ...[
          const SizedBox(height: RindeSpace.s1),
          Text(
            '${t('Posible:')} ${f.money(pr.possibleIncome)} '
            '${t('más, según lo que entró el mes pasado. No lo contamos hasta que lo registres.')}',
            style: RindeType.caption.copyWith(color: muted),
          ),
        ],
        const SizedBox(height: RindeSpace.s3),
        ExcludeSemantics(
          child: Wrap(
            spacing: RindeSpace.s4,
            runSpacing: RindeSpace.s1,
            children: [
              legend(t('Gastado'), Container(width: 16, height: 2, color: p.brand)),
              if (pr.available) legend(t('Proyección'), _DashMark(color: p.brand)),
              if (pr.income > 0) legend(t('Ingresos'), Container(width: 16, height: 2, color: p.positive)),
            ],
          ),
        ),
        const SizedBox(height: RindeSpace.s3),
        Semantics(
          image: true,
          label: t('Gráfico del gasto acumulado del mes y su proyección'),
          child: SizedBox(
            height: 200,
            width: double.infinity,
            child: CustomPaint(
              painter: _PaceChart(
                series: paceSeries(data),
                income: pr.income,
                line: p.brand,
                incomeColor: p.positive,
                grid: p.line,
                label: TextStyle(fontSize: 11, color: p.inkMuted, fontFamily: RindeType.family),
                axis: (v) => f.compactMoney(v, region.language),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DashMark extends StatelessWidget {
  const _DashMark({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 16,
    height: 2,
    child: Row(
      spacing: 2,
      children: [for (var i = 0; i < 4; i++) Expanded(child: Container(color: color))],
    ),
  );
}

/// SpendingPaceLines.jsx: gasto acumulado (línea), proyección (punteada) e ingresos (horizontal),
/// con el eje del dinero a la izquierda y los días 1, hoy y el último abajo.
class _PaceChart extends CustomPainter {
  const _PaceChart({
    required this.series,
    required this.income,
    required this.line,
    required this.incomeColor,
    required this.grid,
    required this.label,
    required this.axis,
  });
  final List<({int day, num? real, num? projection})> series;
  final num income;
  final Color line;
  final Color incomeColor;
  final Color grid;
  final TextStyle label;
  final String Function(num) axis;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 52.0, right = 8.0, top = 8.0, bottom = 20.0;
    final values = [
      for (final s in series) ...[?s.real, ?s.projection],
      income,
    ];
    final top0 = values.fold<num>(0, math.max);
    final maxY = top0 <= 0 ? 1 : top0 * 1.08;
    final w = size.width - left - right, h = size.height - top - bottom;
    final days = series.length;
    double x(int day) => left + (days <= 1 ? 0 : (day - 1) / (days - 1) * w);
    double y(num v) => top + h - v / maxY * h;

    void text(String s, Offset at, {bool alignRight = false, bool center = false}) {
      final tp = TextPainter(
        text: TextSpan(text: s, style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = alignRight ? at.dx - tp.width : (center ? at.dx - tp.width / 2 : at.dx);
      tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
    }

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final v in [0, maxY / 2, maxY]) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width - right, y(v)), gridPaint);
      text(axis(v), Offset(left - 6, y(v)), alignRight: true);
    }
    final today = series.lastWhere((s) => s.real != null, orElse: () => series.first).day;
    for (final d in {1, today, days}) {
      text('$d', Offset(x(d), size.height - bottom / 2 + 2), center: true);
    }

    if (income > 0) {
      canvas.drawLine(
        Offset(left, y(income)),
        Offset(size.width - right, y(income)),
        Paint()
          ..color = incomeColor
          ..strokeWidth = 2,
      );
    }
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final real = Path();
    for (final s in series.where((s) => s.real != null)) {
      final o = Offset(x(s.day), y(s.real!));
      s.day == 1 ? real.moveTo(o.dx, o.dy) : real.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(real, stroke);
    final projected = [
      for (final s in series.where((s) => s.projection != null)) Offset(x(s.day), y(s.projection!)),
    ];
    if (projected.length > 1) {
      // Punteada: tramos de 5 px con 4 de espacio.
      final from = projected.first, to = projected.last;
      final length = (to - from).distance;
      final dir = (to - from) / length;
      for (var d = 0.0; d < length; d += 9) {
        canvas.drawLine(from + dir * d, from + dir * math.min(d + 5, length), stroke);
      }
    }
  }

  @override
  bool shouldRepaint(_PaceChart old) =>
      old.series != series || old.income != income || old.line != line || old.grid != grid;
}

/// Gastos hormiga: la frase y las descripciones que más se repiten.
class _SmallExpenses extends ConsumerWidget {
  const _SmallExpenses({required this.data});
  final MonthAnalytics data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final f = moneyOf(ref).shown;
    final s = data.smallExpenses;
    final bars = smallExpenseBars(s.top);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BlockTitle(RindeIcons.bug, t('Gastos hormiga')),
        const SizedBox(height: RindeSpace.s3),
        Text(
          f.money(s.total),
          style: RindeType.headline.tabular.copyWith(color: s.flagged ? p.caution : p.ink),
        ),
        const SizedBox(height: RindeSpace.s1),
        Text(
          smallExpensesMessage(s, t, f),
          style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.75)),
        ),
        for (final (i, item) in s.top.indexed) ...[
          const SizedBox(height: RindeSpace.s3),
          Row(
            children: [
              if (!largeText(context)) ...[
                CategoryBadge(
                  art: suggestCategoryArt(item.description) ?? RindeArt.receipt,
                  colorKey: 'amber',
                  size: 28,
                ),
                const SizedBox(width: RindeSpace.s2),
              ],
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: item.description),
                      TextSpan(
                        text: ' ×${item.count}',
                        style: TextStyle(color: p.inkMuted),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: RindeType.small.copyWith(color: p.ink),
                ),
              ),
              const SizedBox(width: RindeSpace.s3),
              Text(
                f.money(item.total),
                style: RindeType.small.tabular.copyWith(color: p.ink.withValues(alpha: 0.75)),
              ),
            ],
          ),
          const SizedBox(height: RindeSpace.s1),
          _Bar(value: bars[i], color: p.caution),
        ],
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.color});
  final num value;
  final Color color;

  @override
  Widget build(BuildContext context) => RindeLine(value: value.toDouble(), color: color, showCoin: false);
}

/// Las cuatro partes del puntaje; cada una se abre para mostrar su fórmula.
class _Parts extends ConsumerStatefulWidget {
  const _Parts({required this.parts});
  final List<HealthPart> parts;

  @override
  ConsumerState<_Parts> createState() => _PartsState();
}

class _PartsState extends ConsumerState<_Parts> {
  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final f = moneyOf(ref).shown;
    final formulas = partFormulas(t);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BlockTitle(RindeIcons.heartPulse, t('Cómo se arma tu puntaje')),
        const SizedBox(height: RindeSpace.s3),
        for (final part in widget.parts) _part(part, t, p, f, formulas[part.key]),
        const SizedBox(height: RindeSpace.s2),
        Text(
          t('Cada parte vale 25 puntos. Toca una para ver la fórmula.'),
          style: RindeType.caption.copyWith(color: p.inkMuted),
        ),
      ],
    );
  }

  Widget _part(HealthPart part, Tr t, RindePalette p, MoneyFormat f, String? formula) {
    final (:label, :detail) = describePart(part, t, f);
    final open = _open.contains(part.key);
    return Padding(
      padding: const EdgeInsets.only(bottom: RindeSpace.s2),
      child: Semantics(
        button: true,
        expanded: open,
        child: InkWell(
          borderRadius: BorderRadius.circular(RindeRadius.sm),
          onTap: () => setState(() => open ? _open.remove(part.key) : _open.add(part.key)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: RindeSpace.s1),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(label, style: RindeType.label.copyWith(color: p.ink)),
                    const SizedBox(width: RindeSpace.s1),
                    AnimatedRotation(
                      turns: open ? 0.5 : 0,
                      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : RindeMotion.fast,
                      child: RindeIcon(RindeIcons.chevronDown, size: 14, color: p.inkSubtle),
                    ),
                    const Spacer(),
                    Text(
                      '${formatNumber(part.points, f)} / 25',
                      semanticsLabel: '${formatNumber(part.points, f)} ${t('de')} 25',
                      style: RindeType.small.tabular.copyWith(color: p.inkMuted),
                    ),
                  ],
                ),
                const SizedBox(height: RindeSpace.s1),
                _Bar(value: part.points / 25, color: _tone(p, partTone(part.points))),
                const SizedBox(height: RindeSpace.s1),
                Text(detail, style: RindeType.caption.copyWith(color: p.inkMuted)),
                if (open && formula != null) ...[
                  const SizedBox(height: RindeSpace.s2),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
                    decoration: BoxDecoration(
                      color: p.wash,
                      borderRadius: BorderRadius.circular(RindeRadius.sm),
                    ),
                    child: Text(
                      formula,
                      style: RindeType.caption.copyWith(color: p.ink.withValues(alpha: 0.75)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// «Tu mes hasta hoy» (MonthHighlights.jsx) mientras no hay una semana de historial: el presupuesto
/// más cerca del límite, el mayor gasto y el balance, sin IA. Sin movimientos, invita a anotar.
class MonthHighlights extends ConsumerWidget {
  const MonthHighlights({super.key, required this.message});

  /// Aviso del servidor sobre el historial que falta.
  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final today = isoDay(ref.watch(todayProvider));
    final summary = ref.watch(periodSummaryProvider((account, MovementPeriod.month, today)));
    // Sin presupuestos o sin nombres se muestran igual el mayor gasto y el balance.
    final budgets = ref.watch(homeBudgetsProvider(account));
    final names = ref.watch(homeCategoryNamesProvider(account));
    if (summary.isLoading || budgets.isLoading || names.isLoading) return _Loading(t('Revisando tu mes…'));
    final highlights = summary.value == null
        ? const <MonthHighlight>[]
        : buildMonthHighlights(
            summary.value!,
            budgets.value ?? const [],
            names.value ?? const {},
            t,
            moneyOf(ref).shown,
          );
    if (highlights.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: RindeSpace.s6),
        child: Column(
          children: [
            Text(
              t('Todavía no hay suficiente historial'),
              textAlign: TextAlign.center,
              style: RindeType.bodyMedium.copyWith(color: p.ink),
            ),
            const SizedBox(height: RindeSpace.s1),
            Text(
              message,
              textAlign: TextAlign.center,
              style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: RindeSpace.s4),
            RindeButton(
              label: t('Registrar un movimiento'),
              expand: false,
              size: RindeButtonSize.md,
              onPressed: () => context.push(Routes.record),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final h in highlights) ...[
          HomeSurface(
            padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s3),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: h.tone == Tone.neutral ? p.brandSoft : _tone(p, h.tone).withValues(alpha: 0.15),
                    borderRadius: RindeRadius.brXl,
                  ),
                  alignment: Alignment.center,
                  child: switch (h.kind) {
                    'top' => const RindeArtImage(RindeArt.chart, size: 28),
                    'balance' => const RindeArtImage(RindeArt.wallet, size: 28),
                    // Una alerta se lee por su símbolo: sigue con el ícono de su tono.
                    _ => RindeIcon(
                      switch (h.tone) {
                        Tone.positive => RindeIcons.circleCheck,
                        Tone.caution => RindeIcons.triangleAlert,
                        _ => RindeIcons.circleAlert,
                      },
                      size: 18,
                      color: _tone(p, h.tone),
                    ),
                  },
                ),
                const SizedBox(width: RindeSpace.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(h.title, style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink)),
                      Text(h.detail, style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.7))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s3),
        ],
        const SizedBox(height: RindeSpace.s1),
        Text(
          t(
            'Los consejos con IA llegan cuando tengas una semana de movimientos. Mientras tanto, pregúntale al asistente.',
          ),
          style: RindeType.small.copyWith(color: p.inkMuted),
        ),
      ],
    );
  }
}
