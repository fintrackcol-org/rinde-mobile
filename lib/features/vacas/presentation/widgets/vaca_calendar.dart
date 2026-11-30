import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../cards/domain/card_rules.dart' show shortCardDate;
import '../../../home/application/home_providers.dart' show todayProvider;
import '../../../home/domain/home_dates.dart' show isoDay;
import '../../../home/presentation/widgets/home_money.dart';
import '../../../plan/domain/plan_rules.dart' show CalendarCell, calendarMonthLabel, shiftMonth, shortMoney;
import '../../data/vaca_models.dart';
import '../../domain/vaca_rules.dart';
import 'vaca_widgets.dart' show VacaChip, memberStatusColor;

/// Pestaña Calendario de una vaca o meta (VacaCalendar.jsx, FT-0043): en qué días aportó el grupo, la
/// fecha límite y cuánto le falta a cada miembro. Sale de lo que ya trae el detalle (los últimos 50
/// aportes y la fecha límite): no pide nada al servidor.
class VacaCalendar extends ConsumerStatefulWidget {
  const VacaCalendar({super.key, required this.vaca, required this.money});

  final Vaca vaca;
  final HomeMoney money;

  /// Lo que el servidor devuelve como máximo en `contributions` (CONTRIBUTIONS_LIMIT).
  static const contributionsShown = 50;

  @override
  ConsumerState<VacaCalendar> createState() => _VacaCalendarState();
}

class _VacaCalendarState extends ConsumerState<VacaCalendar> {
  late String _month = vacaInitialMonth(isoDay(ref.read(todayProvider)), widget.vaca.deadline);

  /// Iniciales de los días en español aunque la app esté en otro idioma, como el Calendario.
  static const _weekdays = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final today = isoDay(ref.watch(todayProvider));
    final vaca = widget.vaca;
    final money = widget.money;
    final monthText = calendarMonthLabel(_month, region);
    final cells = vacaCells(_month, today, vaca.contributions, vaca.deadline);
    final groups = contributionsOfMonth(vaca.contributions, _month);
    final subtitle = RindeType.small.w(FontWeight.w600).copyWith(color: p.ink);

    Widget cell(({CalendarCell cell, num contributed, bool isDeadline})? c) {
      if (c == null) return const SizedBox(height: 48);
      final day = c.cell;
      final (mark, color) = c.isDeadline
          ? (t('Meta'), p.caution)
          : c.contributed > 0
          ? (money.hidden ? '•' : shortMoney(c.contributed, t), p.positive)
          : (null, null);
      return Semantics(
        label: money.spoken(
          [
            shortCardDate(day.date, region),
            if (c.isDeadline) t('Fecha límite'),
            if (c.contributed > 0) '+${pesos(money, c.contributed)}',
          ].join(', '),
        ),
        excludeSemantics: true,
        child: SizedBox(
          height: 48,
          // Con la letra agrandada el día y su marca se achican para caber en la celda.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: day.isToday ? BoxDecoration(color: p.brandSolid, shape: BoxShape.circle) : null,
                  child: Text(
                    '${day.day}',
                    style: RindeType.small.tabular.copyWith(
                      fontWeight: day.isToday ? FontWeight.w700 : null,
                      color: day.isToday
                          ? RindeBrand.white
                          : (day.isPast ? p.ink.withValues(alpha: 0.6) : p.ink),
                    ),
                  ),
                ),
                if (mark != null)
                  Text(
                    mark,
                    maxLines: 1,
                    style: RindeType.caption.copyWith(
                      fontSize: 10,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RindeSpace.s4,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: () => setState(() => _month = shiftMonth(_month, -1)),
              tooltip: t('Mes anterior'),
              icon: RindeIcon(RindeIcons.chevronLeft, color: p.ink),
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  monthText,
                  textAlign: TextAlign.center,
                  style: RindeType.bodyMedium.copyWith(color: p.ink),
                ),
              ),
            ),
            IconButton(
              onPressed: () => setState(() => _month = shiftMonth(_month, 1)),
              tooltip: t('Mes siguiente'),
              icon: RindeIcon(RindeIcons.chevronRight, color: p.ink),
            ),
          ],
        ),
        Semantics(
          container: true,
          explicitChildNodes: true,
          label: t('Aportes de {month}', {'month': monthText}),
          child: Column(
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    for (final d in _weekdays)
                      Expanded(
                        child: Text(
                          d,
                          textAlign: TextAlign.center,
                          style: RindeType.caption
                              .w(FontWeight.w600)
                              .copyWith(color: p.ink.withValues(alpha: 0.5)),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: RindeSpace.s1),
              for (var i = 0; i < cells.length; i += 7)
                Row(
                  children: [
                    for (var j = i; j < i + 7; j++) Expanded(child: cell(j < cells.length ? cells[j] : null)),
                  ],
                ),
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(color: p.caution.withValues(alpha: 0.1), borderRadius: RindeRadius.brXl),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
            child: Row(
              spacing: RindeSpace.s2,
              children: [
                RindeIcon(RindeIcons.flag, size: 16, color: p.caution),
                Expanded(
                  child: Text(
                    deadlineText(t, vaca, today, region),
                    style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.8)),
                  ),
                ),
              ],
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(t('Cuánto le falta a cada uno'), style: subtitle)),
            const SizedBox(height: RindeSpace.s2),
            for (final m in vaca.members)
              MergeSemantics(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 40),
                  child: Row(
                    spacing: RindeSpace.s3,
                    children: [
                      ExcludeSemantics(
                        child: Container(
                          width: 32,
                          height: 32,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: p.ink.withValues(alpha: 0.05),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            m.name.isEmpty ? '?' : m.name.characters.first.toUpperCase(),
                            style: RindeType.small.w(FontWeight.w600).copyWith(color: RindeBrand.violetLight),
                          ),
                        ),
                      ),
                      // Nombre, lo que falta y el estado: si no caben en un renglón (letra grande, 320 de
                      // ancho), lo que falta y el estado bajan al siguiente.
                      Expanded(
                        child: Wrap(
                          spacing: RindeSpace.s3,
                          runSpacing: RindeSpace.s1,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              m.isMe ? t('Tú') : m.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: RindeType.small.copyWith(color: p.ink),
                            ),
                            MoneyText(
                              m.remaining > 0 ? pesos(money, m.remaining) : t('Nada'),
                              money: money,
                              style: RindeType.small.tabular.copyWith(color: p.ink),
                            ),
                            VacaChip(memberStatusLabel(t, m.status), color: memberStatusColor(p, m.status)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('${t('Aportes de')} ${monthText.toLowerCase()}', style: subtitle),
            ),
            const SizedBox(height: RindeSpace.s2),
            if (groups.isEmpty)
              Text(t('Nadie aportó este mes.'), style: RindeType.small.copyWith(color: p.inkMuted))
            else
              for (final (date, items) in groups) ...[
                Text(
                  shortCardDate(date, region),
                  style: RindeType.caption.w(FontWeight.w600).copyWith(color: p.inkMuted),
                ),
                for (final c in items)
                  MergeSemantics(
                    // Si el nombre y el monto no caben juntos, el monto baja al siguiente renglón.
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: RindeSpace.s3,
                      children: [
                        Text(
                          c.isMe ? t('Tú') : c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RindeType.small.copyWith(color: p.ink),
                        ),
                        MoneyText(
                          '+${pesos(money, c.amount)}',
                          money: money,
                          style: RindeType.small.w(FontWeight.w500).tabular.copyWith(color: p.positive),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: RindeSpace.s2),
              ],
            if (vaca.contributions.length >= VacaCalendar.contributionsShown)
              Text(
                '${t('Se ven los últimos')} ${VacaCalendar.contributionsShown} ${t('aportes.')}',
                style: RindeType.caption.copyWith(color: p.inkMuted),
              ),
          ],
        ),
      ],
    );
  }
}
