import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/region/region_provider.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_segmented.dart';
import '../../../design/widgets/rinde_skeleton.dart';
import '../../auth/application/session_controller.dart';
import '../../home/application/home_providers.dart' show todayProvider;
import '../../home/domain/home_dates.dart';
import '../../home/presentation/widgets/home_money.dart';
import '../../home/presentation/widgets/home_tap.dart' show HomeSurface, HomeTap;
import '../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../shell/presentation/pushed_frame.dart';
import '../application/debts_providers.dart';
import '../data/debt_models.dart';
import '../domain/debt_rules.dart';
import 'widgets/debt_card.dart' show DebtAvatar;

/// Los abonos de todas las cuentas del lado [kind] (null: los dos), del más reciente al más viejo; con la
/// misma fecha queda el orden del servidor (`sort` no es estable: desempata el índice).
List<(Debt, DebtPayment)> debtPaymentsOf(DebtsList data, DebtKind? kind) {
  final all =
      [
        for (final debt in data.items)
          if (kind == null || debt.kind == kind)
            for (final payment in debt.payments) (debt, payment),
      ].indexed.toList()..sort((a, b) {
        final byDate = b.$2.$2.date.compareTo(a.$2.$2.date);
        return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
      });
  return [for (final (_, entry) in all) entry];
}

/// `/app/cuentas/abonos`: quién te abonó (o a quién le abonaste), cuándo y cuánto, de todas las cuentas,
/// también las saldadas. «Todos | Recibidos | Pagados» y arriba lo que suma el filtro. Tocar uno abre
/// su cuenta. Sale de la misma lista de Deudas (GET /debts ya trae todos los abonos).
class DebtPaymentsScreen extends ConsumerStatefulWidget {
  const DebtPaymentsScreen({super.key});

  @override
  ConsumerState<DebtPaymentsScreen> createState() => _DebtPaymentsScreenState();
}

class _DebtPaymentsScreenState extends ConsumerState<DebtPaymentsScreen> {
  /// null: todos; receivable: recibidos; payable: pagados.
  DebtKind? _kind;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final async = ref.watch(debtsProvider(account));
    final data = async.value;
    final money = moneyOf(ref);
    final today = isoDay(ref.watch(todayProvider));

    final children = <Widget>[
      RindeSegmented<String>(
        options: {'todos': t('Todos'), 'recibidos': t('Recibidos'), 'pagados': t('Pagados')},
        value: switch (_kind) {
          null => 'todos',
          DebtKind.receivable => 'recibidos',
          DebtKind.payable => 'pagados',
        },
        semanticLabel: t('Qué abonos ver'),
        onChanged: (value) => setState(
          () => _kind = switch (value) {
            'recibidos' => DebtKind.receivable,
            'pagados' => DebtKind.payable,
            _ => null,
          },
        ),
      ),
      const SizedBox(height: RindeSpace.s4),
    ];
    if (data == null && async.hasError) {
      children.add(
        RindeBanner(
          message: moneyErrorText(async.error!, t),
          action: RindeTextLink(
            label: t('Reintentar'),
            onPressed: () => ref.invalidate(debtsProvider(account)),
          ),
        ),
      );
    } else if (data == null) {
      children.add(
        Semantics(
          container: true,
          label: t('Cargando…'),
          child: const ExcludeSemantics(
            child: Column(
              children: [
                RindeSkeleton(width: double.infinity, height: 20),
                SizedBox(height: RindeSpace.s4),
                RindeSkeleton(width: double.infinity, height: 64),
                SizedBox(height: RindeSpace.s2),
                RindeSkeleton(width: double.infinity, height: 64),
              ],
            ),
          ),
        ),
      );
    } else {
      final entries = debtPaymentsOf(data, _kind);
      num sum(DebtKind kind) =>
          entries.where((e) => e.$1.kind == kind).fold<num>(0, (a, e) => a + e.$2.amount);
      final received = t('Recibiste {amount}', {'amount': money(sum(DebtKind.receivable))});
      final paid = t('Pagaste {amount}', {'amount': money(sum(DebtKind.payable))});
      final total = switch (_kind) {
        null => '$received · $paid',
        DebtKind.receivable => received,
        DebtKind.payable => paid,
      };
      children.addAll([
        MoneyText(
          total,
          money: money,
          style: RindeType.bodyMedium.w(FontWeight.w600).tabular.copyWith(color: p.ink),
        ),
        const SizedBox(height: RindeSpace.s3),
        if (entries.isEmpty)
          HomeSurface(
            padding: const EdgeInsets.all(RindeSpace.s5),
            child: Text(
              t('Aún no hay abonos. Cuando registres uno, lo verás aquí.'),
              textAlign: TextAlign.center,
              style: RindeType.body.copyWith(color: p.inkMuted),
            ),
          )
        else
          for (final (i, (debt, payment)) in entries.indexed) ...[
            if (i > 0) const SizedBox(height: RindeSpace.s2),
            _PaymentRow(
              key: ValueKey('abono-${debt.id}-${payment.id}'),
              debt: debt,
              payment: payment,
              money: money,
              today: today,
              onTap: () => context.push(Routes.debt(debt.id)),
            ),
          ],
      ]);
    }

    return PushedFrame(
      title: t('Historial de abonos'),
      fallback: Routes.debts,
      child: RefreshIndicator(
        color: p.brandSolid,
        backgroundColor: p.surface,
        onRefresh: () => ref.refresh(debtsProvider(account).future).then<void>((_) {}, onError: (_) {}),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s2, RindeSpace.s4, RindeSpace.s6),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 672),
                child: Semantics(
                  explicitChildNodes: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Un abono: la persona, «Recibido» o «Pagado» con la fecha, y el monto con su signo.
class _PaymentRow extends ConsumerWidget {
  const _PaymentRow({
    super.key,
    required this.debt,
    required this.payment,
    required this.money,
    required this.today,
    required this.onTap,
  });

  final Debt debt;
  final DebtPayment payment;
  final HomeMoney money;
  final String today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final received = debt.kind == DebtKind.receivable;
    final what = received ? t('Recibido') : t('Pagado');
    final date = debtShortDate(payment.date, today, region);
    // Signo y palabra, no solo color: + lo que entra, − lo que sale.
    final amount = '${received ? '+' : '−'}${money(payment.amount)}';
    return HomeTap(
      onTap: onTap,
      label: money.spoken('${debt.person}. $what ${money(payment.amount)}, $date'),
      child: HomeSurface(
        padding: const EdgeInsets.all(RindeSpace.s3),
        child: Row(
          children: [
            DebtAvatar(name: debt.person, kind: debt.kind),
            const SizedBox(width: RindeSpace.s3),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    debt.person,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RindeType.bodyMedium.copyWith(color: p.ink),
                  ),
                  Text('$what · $date', style: RindeType.small.copyWith(color: p.inkMuted)),
                ],
              ),
            ),
            const SizedBox(width: RindeSpace.s3),
            Flexible(
              flex: 2,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: MoneyText(
                  amount,
                  money: money,
                  fit: true,
                  style: RindeType.bodyMedium
                      .w(FontWeight.w600)
                      .tabular
                      .copyWith(color: received ? p.positive : p.ink),
                ),
              ),
            ),
            const SizedBox(width: RindeSpace.s2),
            RindeIcon(RindeIcons.chevronRight, size: 16, color: p.inkMuted),
          ],
        ),
      ),
    );
  }
}
