import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../auth/application/session_controller.dart';
import '../../../home/application/home_providers.dart';
import '../../../home/data/home_models.dart' show PendingPayment;
import '../../../home/domain/home_dates.dart';
import '../../../home/presentation/widgets/home_money.dart';
import '../../application/money_providers.dart';
import '../../domain/commitment_rules.dart';
import 'income_overview_card.dart' show moneyOf;
import 'paid_button.dart';

/// El aviso de pagos pendientes de Mi plata (PendingPayments.jsx en modo `notice`): el primero de
/// `plan.pending` y `plan.pendingDebts` (por fecha) que no se cerró, con «1 de {N}», «Ya lo pagué» y la
/// X. Una cuota de una cuenta no tiene «Ya lo pagué» (se abona en Cuentas): lleva a Cuentas. Solo con un plan listo y
/// vigente (sin conexión estaría viejo), como la web. Lo cerrado se guarda por cuenta y solo en este
/// teléfono; el mes siguiente vuelve a avisar (la clave lleva la fecha). Sin aviso no ocupa espacio:
/// el espacio de arriba va dentro. Con 2 o más, debajo asoman los siguientes como una pila; al
/// cerrarlo sale a la derecha, el siguiente sube y, al irse el último, el espacio se cierra.
class PendingPaymentNotice extends ConsumerStatefulWidget {
  const PendingPaymentNotice({super.key});

  @override
  ConsumerState<PendingPaymentNotice> createState() => _PendingPaymentNoticeState();
}

class _PendingPaymentNoticeState extends ConsumerState<PendingPaymentNotice> {
  /// El error de «Ya lo pagué» y de qué pago (`{id}-{date}`): no se queda pegado al siguiente.
  (String, String)? _error;

  /// «Pago de … registrado.» (nivel 2 del Punto 9): va debajo, porque la tarjeta pagada se va.
  String? _done;

  @override
  Widget build(BuildContext context) {
    final plan = blockOf(ref.watch(homePlanProvider(ref.watch(accountProvider))));
    // Mientras no se sepa qué se cerró no sale nada: no se ve un aviso que la persona ya quitó.
    final dismissed = ref.watch(dismissedPaymentsProvider).value;
    final value = plan.failed ? null : plan.value;
    final visible = value == null || !value.ready || dismissed == null
        ? const <PendingPayment>[]
        : [
            for (final payment in value.allPending)
              if (!dismissed.contains(dismissKey(payment.id, payment.date))) payment,
          ];
    final still = MediaQuery.disableAnimationsOf(context);
    final stack = visible.isEmpty
        ? const SizedBox(width: double.infinity)
        : _stack(context, visible, value!.pending, still);
    final child = _done == null
        ? stack
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              stack,
              Padding(
                padding: EdgeInsets.only(top: visible.isEmpty ? RindeSpace.s5 : RindeSpace.s1),
                child: RindeBanner(message: _done!, tone: RindeBannerTone.confirm),
              ),
            ],
          );
    // AnimatedSize con duración cero falla al dibujarse: sin animaciones va directo.
    if (still) return child;
    // Al irse el último, el espacio se cierra y lo de abajo sube (exit de la web: 260 ms).
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: _ease,
      alignment: Alignment.topCenter,
      child: child,
    );
  }

  Widget _stack(BuildContext context, List<PendingPayment> visible, List<PendingPayment> all, bool still) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final today = ref.watch(todayProvider);

    final payment = visible.first;
    final key = dismissKey(payment.id, payment.date);
    final money = moneyOf(ref);
    final name = payment.isDebt ? t('Cuota a {name}', {'name': payment.name}) : payment.name;
    // Las fechas AAAA-MM-DD se comparan como texto.
    final title =
        '$name ${payment.date.compareTo(isoDay(today)) < 0 ? t('venció el') : t('vence el')} '
        '${dayAndMonth(payment.date, region)}';
    // Los cobros sin pagar de este mismo pago que vienen antes: un gasto en la cola cubre el primero.
    final before = all.where((o) => o.id == payment.id && o.date.compareTo(payment.date) < 0).length;
    final card = DecoratedBox(
      key: ValueKey(key),
      decoration: BoxDecoration(color: p.brandSoft, borderRadius: RindeRadius.brX2),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, RindeSpace.s2, RindeSpace.s1, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Como la web: la X arriba a la derecha y «Ya lo pagué» al lado del texto, debajo de la X.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: RindeSpace.s2),
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (visible.length > 1)
                            Text(
                              '${t('1 de')} ${visible.length}',
                              style: RindeType.caption.w(FontWeight.w500).copyWith(color: p.inkMuted),
                            ),
                          Text(title, style: RindeType.lead.w(FontWeight.w600).copyWith(color: p.ink)),
                          MoneyText(
                            money(payment.amount),
                            money: money,
                            style: RindeType.lead.copyWith(color: p.ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton(
                      onPressed: () {
                        setState(() => _done = null);
                        ref.read(dismissedPaymentsProvider.notifier).dismiss(key);
                      },
                      tooltip: t('Cerrar el aviso de {name}', {'name': name}),
                      style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
                      icon: RindeIcon(RindeIcons.x, size: 16, color: p.ink.withValues(alpha: 0.7)),
                    ),
                    // Una cuota se abona desde Cuentas (con su abono, no con un gasto suelto).
                    if (payment.isDebt)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: RindeSpace.s2),
                        child: RindeButton(
                          label: t('Ver la deuda'),
                          variant: RindeButtonVariant.surface,
                          expand: false,
                          onPressed: () => context.push(Routes.debt(payment.debtId!)),
                        ),
                      )
                    // El del mes siguiente (fecha fija) no se marca: solo se avisa.
                    else if (payableNow(payment.date, today))
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: RindeSpace.s2),
                        child: PaidButton(
                          key: ValueKey(key),
                          id: payment.id,
                          name: payment.name,
                          amount: payment.amount,
                          date: payment.date,
                          before: before,
                          variant: RindeButtonVariant.surface,
                          onError: (error) {
                            if (!mounted) return;
                            setState(() {
                              _error = error == null ? null : (key, error);
                              if (error == null) _done = null;
                            });
                          },
                          onPaid: (done) {
                            if (mounted) setState(() => _done = done);
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (_error case (final of, final error) when of == key) ...[
              const SizedBox(height: RindeSpace.s2),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: RindeSpace.s3),
                child: Semantics(
                  liveRegion: true,
                  child: Text(error, style: RindeType.small.copyWith(color: p.negative)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    // Las dos tarjetas de atrás asoman 6 px cada una (93 % y 85 % del ancho), como en la web.
    Widget layer(double width, double bottom, {required bool shown, required bool border}) => Positioned(
      bottom: bottom,
      left: 0,
      right: 0,
      child: Center(
        child: FractionallySizedBox(
          widthFactor: width,
          child: AnimatedOpacity(
            key: ValueKey('pila-$width'),
            opacity: shown ? 1 : 0,
            duration: still ? Duration.zero : const Duration(milliseconds: 150),
            child: Container(
              height: 18,
              decoration: BoxDecoration(
                color: p.ink.withValues(alpha: border ? 0.05 : 0.1),
                border: border ? Border.all(color: p.line) : null,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(RindeRadius.xl)),
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s5),
      child: Stack(
        children: [
          layer(0.85, 0, shown: visible.length > 2, border: true),
          layer(0.93, 6, shown: visible.length > 1, border: false),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AnimatedSwitcher(
              // Entra subiendo 10 px y creciendo de 97 % (220 ms); sale 60 px a la derecha (140 ms).
              duration: still ? Duration.zero : const Duration(milliseconds: 220),
              reverseDuration: still ? Duration.zero : const Duration(milliseconds: 140),
              switchInCurve: _ease,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (current, previous) =>
                  Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
              transitionBuilder: (child, animation) => AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (context, child) {
                  final v = animation.value;
                  final entering = child?.key == ValueKey(key);
                  return Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: entering ? Offset(0, 10 * (1 - v)) : Offset(60 * (1 - v), 0),
                      child: entering ? Transform.scale(scale: 0.97 + 0.03 * v, child: child) : child,
                    ),
                  );
                },
              ),
              child: card,
            ),
          ),
        ],
      ),
    );
  }
}

/// EASE de la web: cubic-bezier(0.32, 0.72, 0, 1).
const _ease = Cubic(0.32, 0.72, 0, 1);
