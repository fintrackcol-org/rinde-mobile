import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_art.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_row_group.dart';
import '../../money/presentation/widgets/money_shortcuts.dart' show ShortcutGrid;
import '../../shell/presentation/rinde_tab_scaffold.dart';

/// Pestaña Planear (Planear.jsx): «Inicio es hoy, Movimientos lo que ya pasó, Planear lo que viene».
class PlanScreen extends ConsumerWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return RindeTabScaffold(
      current: RindeTab.plan,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          RindeSpace.s4,
          RindeSpace.s6,
          RindeSpace.s4,
          RindeTabScaffold.bottomInset(context),
        ),
        children: [
          Semantics(
            header: true,
            child: Text(t('Planear'), style: RindeType.headline.copyWith(color: p.ink)),
          ),
          const SizedBox(height: RindeSpace.s1),
          Text(
            t('Lo que viene y lo que quieres lograr.'),
            style: RindeType.lead.copyWith(color: p.ink.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: RindeSpace.s5),
          // Por lo que la persona quiere hacer, deudas primero (decisión del 8-dic, cambia el Punto 4): 4
          // grupos de 2 tarjetas, sin filas a medias. Lo ocasional va en la lista de abajo.
          for (final (i, (title, items)) in [
            (
              t('Organizar mis deudas'),
              [
                (Routes.debts, t('Deudas'), t('Créditos, préstamos y lo que te deben'), RindeIcons.handCoins),
                (Routes.cards, t('Tarjetas'), t('Cupo y fechas de pago'), RindeIcons.creditCard),
              ],
            ),
            (
              t('Mis pagos del mes'),
              [
                (
                  Routes.payments,
                  t('Pagos fijos'),
                  t('Arriendo, servicios y suscripciones'),
                  RindeIcons.repeat,
                ),
                (Routes.calendar, t('Calendario'), t('Qué toca pagar y cuándo'), RindeIcons.calendarDays),
              ],
            ),
            (
              t('Ahorrar'),
              [
                (Routes.goals, t('Metas'), t('Lo que quieres lograr'), RindeIcons.flag),
                (Routes.vacas, t('Vacas'), t('Ahorrar con amigos'), RindeIcons.users),
              ],
            ),
            (
              t('Cuidar mis gastos'),
              [
                (Routes.budgets, t('Presupuestos'), t('Topes por categoría'), RindeIcons.target),
                (Routes.liquidity, t('Próximos días'), t('Lo que entra y sale'), RindeIcons.trendingUp),
              ],
            ),
          ].indexed) ...[
            if (i > 0) const SizedBox(height: RindeSpace.s6),
            ShortcutGrid(title: title, items: items, art: _art),
          ],
          const SizedBox(height: RindeSpace.s6),
          RindeRowGroup(
            label: t('Más herramientas'),
            children: [
              for (final (route, label, detail, icon) in [
                // Solo llega por el atajo de Apple Pay del iPhone; en Android, el Inicio la enlaza si hay
                // alguno pendiente (llegado desde otro teléfono).
                if (defaultTargetPlatform == TargetPlatform.iOS)
                  (Routes.toConfirm, t('Por confirmar'), t('Gastos que llegaron solos'), RindeIcons.inbox),
                (Routes.insights, t('Consejos'), t('Tu semana y la IA'), RindeIcons.sparkles),
                (Routes.renta, t('Renta y DIAN'), t('Si te toca declarar'), RindeIcons.landmark),
              ])
                RindeLinkRow(icon: icon, label: label, detail: detail, onTap: () => context.push(route)),
            ],
          ),
        ],
      ),
    );
  }
}

/// El dibujo de cada destino de Planear: el mismo objeto que lo identifica dentro de su pantalla.
const _art = {
  Routes.debts: RindeArt.debt,
  Routes.cards: RindeArt.card,
  Routes.payments: RindeArt.receipt,
  Routes.calendar: RindeArt.calendar,
  Routes.goals: RindeArt.save,
  Routes.vacas: RindeArt.group,
  Routes.budgets: RindeArt.chart,
  Routes.liquidity: RindeArt.forecast,
};
