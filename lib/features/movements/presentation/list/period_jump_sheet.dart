import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../home/domain/home_dates.dart';
import 'movement_dates.dart';
import '../../../../design/widgets/rinde_sheet.dart';

/// «Ir a otro periodo» (PeriodJumpPicker.jsx): saltar directo a otro mes, año o semana sin pasar de
/// uno en uno. Nada después de hoy se puede elegir. Devuelve un día del periodo elegido.
Future<DateTime?> showPeriodJumpSheet(
  BuildContext context, {
  required MovementPeriod period,
  required DateTime date,
  required DateTime now,
  required Region region,
  required Tr t,
}) => showRindeSheet<DateTime>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _JumpSheet(period: period, date: date, now: now, region: region, t: t),
);

class _JumpSheet extends StatefulWidget {
  const _JumpSheet({
    required this.period,
    required this.date,
    required this.now,
    required this.region,
    required this.t,
  });

  final MovementPeriod period;
  final DateTime date;
  final DateTime now;
  final Region region;
  final Tr t;

  @override
  State<_JumpSheet> createState() => _JumpSheetState();
}

class _JumpSheetState extends State<_JumpSheet> {
  /// Años que se ven a la vez en «Año».
  static const _yearsPerPage = 12;

  /// Lo que se está mirando, sin elegir nada todavía: el año (Mes), el último año de la página (Año)
  /// o el primer día del mes (Semana).
  late int _year = widget.period == MovementPeriod.year
      ? widget.now.year - ((widget.now.year - widget.date.year) ~/ _yearsPerPage) * _yearsPerPage
      : widget.date.year;
  late DateTime _month = DateTime(widget.date.year, widget.date.month);

  void _pick(DateTime d) => Navigator.of(context).pop(d);

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final p = context.palette;
    final now = widget.now;

    Widget nav(String tooltip, RindeIcons icon, VoidCallback? onTap) => IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
      icon: RindeIcon(
        icon,
        size: 18,
        color: onTap == null ? p.ink.withValues(alpha: 0.3) : p.ink.withValues(alpha: 0.7),
      ),
    );
    Widget header(String title, (String, VoidCallback) back, (String, VoidCallback?) next) => Row(
      children: [
        nav(back.$1, RindeIcons.chevronLeft, back.$2),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: RindeType.small.w(FontWeight.w600).copyWith(color: p.ink),
          ),
        ),
        nav(next.$1, RindeIcons.chevronRight, next.$2),
      ],
    );
    Widget option(
      String label, {
      required bool selected,
      required bool enabled,
      required VoidCallback onTap,
    }) => Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Material(
        color: selected ? p.brandSolid : Colors.transparent,
        borderRadius: RindeRadius.brXl,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            height: 44,
            child: Center(
              child: Text(
                label,
                style: RindeType.small
                    .w(FontWeight.w500)
                    .copyWith(
                      color: selected ? RindeBrand.white : p.ink.withValues(alpha: enabled ? 0.8 : 0.3),
                    ),
              ),
            ),
          ),
        ),
      ),
    );
    Widget grid(List<Widget> cells) => Column(
      spacing: RindeSpace.s1,
      children: [
        for (var i = 0; i < cells.length; i += 3)
          Row(
            spacing: RindeSpace.s1,
            children: [for (final c in cells.sublist(i, i + 3)) Expanded(child: c)],
          ),
      ],
    );
    String capital(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

    final List<Widget> body;
    switch (widget.period) {
      case MovementPeriod.month:
        body = [
          header(
            '$_year',
            (t('Año anterior'), () => setState(() => _year--)),
            (t('Año siguiente'), _year >= now.year ? null : () => setState(() => _year++)),
          ),
          grid([
            for (var m = 1; m <= 12; m++)
              option(
                capital(shortMonthName(m, widget.region)),
                selected: _year == widget.date.year && m == widget.date.month,
                enabled: _year < now.year || (_year == now.year && m <= now.month),
                onTap: () => _pick(DateTime(_year, m)),
              ),
          ]),
        ];
      case MovementPeriod.year:
        final first = _year - _yearsPerPage + 1;
        body = [
          header(
            '$first – $_year',
            (t('Años anteriores'), () => setState(() => _year -= _yearsPerPage)),
            (t('Años siguientes'), _year >= now.year ? null : () => setState(() => _year += _yearsPerPage)),
          ),
          grid([
            for (var y = first; y <= _year; y++)
              option(
                '$y',
                selected: y == widget.date.year,
                enabled: y <= now.year,
                onTap: () => _pick(DateTime(y)),
              ),
          ]),
        ];
      case MovementPeriod.week:
        final selected = periodRange(MovementPeriod.week, widget.date).from;
        final lastDay = DateTime(_month.year, _month.month + 1, 0);
        final today = DateTime(now.year, now.month, now.day);
        final weeks = <DateTime>[
          for (
            var monday = periodRange(MovementPeriod.week, _month).from;
            !monday.isAfter(lastDay);
            monday = DateTime(monday.year, monday.month, monday.day + 7)
          )
            monday,
        ];
        final atLast = _month.year > now.year || (_month.year == now.year && _month.month >= now.month);
        final title = widget.region.language == 'en'
            ? '${capital(monthName(_month.month, widget.region))} ${_month.year}'
            : '${capital(monthName(_month.month, widget.region))} de ${_month.year}';
        body = [
          header(
            title,
            (t('Mes anterior'), () => setState(() => _month = DateTime(_month.year, _month.month - 1))),
            (
              t('Mes siguiente'),
              atLast ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
            ),
          ),
          ExcludeSemantics(
            child: Row(
              children: [
                for (final d in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
                  Expanded(
                    child: Text(
                      d,
                      textAlign: TextAlign.center,
                      style: RindeType.caption.copyWith(color: p.inkMuted),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s1),
          for (final monday in weeks)
            Padding(
              padding: const EdgeInsets.only(bottom: RindeSpace.s1),
              child: Builder(
                builder: (context) {
                  final on = monday == selected;
                  final enabled = !monday.isAfter(today);
                  final days = [
                    for (var i = 0; i < 7; i++) DateTime(monday.year, monday.month, monday.day + i),
                  ];
                  return Semantics(
                    button: true,
                    selected: on,
                    enabled: enabled,
                    label: t('Semana del {toLocaleDateString} al {toLocaleDateString2}', {
                      'toLocaleDateString': shortDate(days.first, widget.region, withYear: false),
                      'toLocaleDateString2': shortDate(days.last, widget.region, withYear: false),
                    }),
                    // excludeSemantics quita también el toque del InkWell: va aquí para TalkBack.
                    onTap: enabled ? () => _pick(monday) : null,
                    excludeSemantics: true,
                    child: Material(
                      color: on ? p.brandSolid : Colors.transparent,
                      borderRadius: RindeRadius.brXl,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: enabled ? () => _pick(monday) : null,
                        child: SizedBox(
                          // 48, el mínimo de Android para tocar (la web: h-10).
                          height: RindeSize.tapTarget,
                          child: Row(
                            children: [
                              for (final d in days)
                                Expanded(
                                  child: Text(
                                    d.day.toString(),
                                    textAlign: TextAlign.center,
                                    style: RindeType.small.tabular.copyWith(
                                      fontWeight: d == today ? FontWeight.w700 : null,
                                      color: on
                                          ? RindeBrand.white
                                          : p.ink.withValues(
                                              alpha: !enabled
                                                  ? 0.3
                                                  : d.month != _month.month
                                                  ? 0.4
                                                  : 0.8,
                                            ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ];
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s4, RindeSpace.s4, RindeSpace.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(t('Ir a otro periodo'), style: RindeType.title.copyWith(color: p.ink)),
          ),
          const SizedBox(height: RindeSpace.s3),
          ...body,
        ],
      ),
    );
  }
}
