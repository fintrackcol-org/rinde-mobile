import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../core/region/money_text.dart';
import '../../../core/region/region.dart';
import '../../../core/region/region_provider.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../debts/domain/debt_rules.dart' show debtShortDate;
import '../../home/application/home_providers.dart' show clockProvider;
import '../../home/domain/home_dates.dart' show dayAndMonth, isoDay;
import '../../rin/rin.dart';
import '../application/onboarding_controller.dart';
import '../data/demo_onboarding_repository.dart';
import '../domain/commitments.dart';
import '../domain/guest_plan.dart';
import '../domain/onboarding_draft.dart';
import 'payments/payment_widgets.dart' show nextPaymentDate;
import 'widgets/onboarding_shell.dart' show RinNote, StepTitle;

/// Cierre real (el servidor confirmó): Rin celebra un momento y se entra a la app. La web va directo
/// a /app sin mensaje; aquí hay una pausa corta para que la confirmación se vea.
class CelebrationView extends ConsumerStatefulWidget {
  const CelebrationView({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  ConsumerState<CelebrationView> createState() => _CelebrationViewState();
}

class _CelebrationViewState extends ConsumerState<CelebrationView> {
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Una sola vez. Con movimiento reducido Rin queda quieto y se sigue antes.
    _timer ??= Timer(
      Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 700 : 1600),
      widget.onDone,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Íconos de la barra de estado según el fondo (claros sobre oscuro y al revés).
      value: (p.brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: p.canvas,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(RindeSpace.s6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 220,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          width: 200,
                          height: 200,
                          decoration: BoxDecoration(color: p.brandSoft, shape: BoxShape.circle),
                        ),
                        const SizedBox(
                          height: 190,
                          child: Rin(
                            emotion: RinEmotion.emocionado,
                            gesture: RinGesture.celebrar,
                            level: 3,
                            tidy: 3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: RindeSpace.s6),
                  Semantics(
                    liveRegion: true,
                    header: true,
                    // TEXTO NUEVO: la web no confirma al terminar.
                    child: Text(
                      t('¡Listo!'),
                      textAlign: TextAlign.center,
                      style: RindeType.headline.copyWith(fontSize: 28, height: 1.25, color: p.ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// MODO DEMOSTRACIÓN: fin del recorrido sin servidor. Muestra tal cual lo que la demo "recibió".
/// Los textos son de desarrollo (como la etiqueta DEMO): en español y sin traducir.
class DemoFinishedView extends StatelessWidget {
  const DemoFinishedView({
    super.key,
    required this.outcome,
    required this.calls,
    required this.onRestart,
    required this.onExit,
  });
  final OnboardingOutcome outcome;
  final List<DemoCall> calls;
  final VoidCallback onRestart;
  final VoidCallback onExit;

  static String _endpoint(DemoOperation op) => switch (op) {
    DemoOperation.status => 'GET /money-profile · GET /transactions',
    DemoOperation.region => 'PATCH /users/me',
    DemoOperation.welcome => 'POST /money-profile/welcome',
    DemoOperation.sources => 'PUT /money-profile/sources',
  };

  static String _body(DemoCall call) {
    // TEXTO NUEVO (desarrollo).
    if (call.body == null) return '(sin cuerpo)';
    // La API real manda las fuentes dentro de {sources} (ApiOnboardingRepository.saveSources).
    final body = call.operation == DemoOperation.sources ? {'sources': call.body} : call.body;
    return const JsonEncoder.withIndent('  ').convert(body);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final mono = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Menlo', 'Courier'],
      fontSize: 13,
      height: 1.45,
      color: p.ink.withValues(alpha: 0.85),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Íconos de la barra de estado según el fondo (claros sobre oscuro y al revés).
      value: (p.brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: p.canvas,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: RindeSpace.readableColumn),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        RindeSpace.s4,
                        RindeSpace.s6,
                        RindeSpace.s4,
                        RindeSpace.s4,
                      ),
                      children: [
                        // TEXTO NUEVO (desarrollo).
                        Text(
                          'MODO DEMOSTRACIÓN · SIN BACKEND',
                          style: RindeType.caption
                              .w(FontWeight.w700)
                              .copyWith(color: RindeBrand.destructive, letterSpacing: 0.6),
                        ),
                        const SizedBox(height: RindeSpace.s2),
                        Semantics(
                          header: true,
                          // TEXTO NUEVO (desarrollo).
                          child: Text(
                            outcome == OnboardingOutcome.demoSkipped
                                ? 'Bienvenida omitida (demostración)'
                                : 'Demostración terminada',
                            style: RindeType.headline.copyWith(fontSize: 28, height: 1.25, color: p.ink),
                          ),
                        ),
                        const SizedBox(height: RindeSpace.s2),
                        // TEXTO NUEVO (desarrollo).
                        Text(
                          'No se envió nada a ningún servidor. Esto es lo que se habría enviado:',
                          style: RindeType.body.copyWith(color: p.inkMuted),
                        ),
                        const SizedBox(height: RindeSpace.s5),
                        // TEXTO NUEVO (desarrollo).
                        if (calls.isEmpty)
                          Text('Ninguna llamada.', style: RindeType.small.copyWith(color: p.inkMuted)),
                        for (final (i, call) in calls.indexed) ...[
                          if (i > 0) const SizedBox(height: RindeSpace.s3),
                          RindeCard(
                            padding: const EdgeInsets.all(RindeSpace.s4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  _endpoint(call.operation),
                                  style: RindeType.label.w(FontWeight.w600).copyWith(color: p.ink),
                                ),
                                const SizedBox(height: RindeSpace.s2),
                                SelectableText(_body(call), style: mono),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      RindeSpace.s4,
                      RindeSpace.s3,
                      RindeSpace.s4,
                      RindeSpace.s3,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // TEXTO NUEVO (desarrollo).
                        RindeButton(label: 'Reiniciar demostración', onPressed: onRestart),
                        const SizedBox(height: RindeSpace.s2),
                        // TEXTO NUEVO (desarrollo).
                        RindeButton(
                          label: 'Ir al inicio',
                          variant: RindeButtonVariant.outline,
                          onPressed: onExit,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// El resultado de la bienvenida sin cuenta: una sola vista para los cinco casos (ver [planViewOf]). Las
/// cifras son las del servidor: aquí no se suma ni se resta. Un botón sin destino (null) no se muestra.
class PlanResultView extends ConsumerWidget {
  const PlanResultView({
    super.key,
    required this.plan,
    required this.draft,
    this.onRetry,
    this.onSave,
    this.onHome,
    this.onInstallment,
    this.onGoal,
    this.onNextPayment,
    this.onExpenses,
    this.onBalance,
  });

  final GuestPlan plan;
  final OnboardingDraft draft;

  /// No null: no se pudo actualizar y [plan] es el de antes.
  final VoidCallback? onRetry;
  final VoidCallback? onSave;
  final VoidCallback? onHome;
  final VoidCallback? onInstallment;
  final VoidCallback? onGoal;
  final VoidCallback? onNextPayment;
  final VoidCallback? onExpenses;
  final VoidCallback? onBalance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final money = formatFor(region).money;
    final today = isoDay(ref.watch(clockProvider)());
    final view = planViewOf(plan, draft);

    // Los pagos con su próxima fecha, del más cercano al más lejano.
    final dated = [
      for (final item in draft.items)
        if (nextPaymentDate(item, today) case final date?) (item: item, date: date),
    ]..sort((a, b) => a.date.compareTo(b.date));
    // El único pago, si cae dentro de la cuenta: solo entonces se le pone nombre a lo descontado.
    final single = draft.items.length == 1 && dated.isNotEmpty && dated.first.date.compareTo(plan.until) <= 0
        ? dated.first
        : null;

    Widget heading(String text) => Semantics(
      header: true,
      child: Text(text, style: RindeType.bodyMedium.copyWith(color: p.ink)),
    );
    Widget figure(String label, num amount, {String? detail}) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: RindeType.small.copyWith(color: p.inkMuted)),
          Text(
            money(amount),
            style: RindeType.headline.tabular.copyWith(fontSize: 34, height: 1.25, color: p.ink),
          ),
          if (detail != null) Text(detail, style: RindeType.small.copyWith(color: p.inkMuted)),
        ],
      ),
    );
    Widget row(String label, num amount) => Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s3),
      child: MergeSemantics(
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: RindeType.body.copyWith(color: p.ink)),
            ),
            const SizedBox(width: RindeSpace.s3),
            Text(money(amount), style: RindeType.bodyMedium.tabular.copyWith(color: p.ink)),
          ],
        ),
      ),
    );
    final paymentsRow = plan.deducted > 0
        ? row(single?.item.name.trim() ?? t('Pagos por cubrir'), plan.deducted)
        : null;

    final (title, String? subheading, label, VoidCallback? onTap) = switch (view) {
      PlanView.installment => (t('Tu plan está listo'), null, t('Revisar mi cuota'), onInstallment),
      PlanView.free => (
        t('Dale nombre a tu meta'),
        t('Una meta a tu ritmo'),
        t('Crear mi primera meta'),
        onGoal,
      ),
      PlanView.organize => (
        t('Miremos tus gastos'),
        t('Revisa antes de apartar'),
        t('Revisar mis gastos'),
        onExpenses,
      ),
      PlanView.short => (t('Primero, lo que vence'), null, t('Ver próximo pago'), onNextPayment),
      PlanView.noBalance => (
        t('Sigamos cuando quieras'),
        // Con un saldo escrito, lo que falta es el de hoy (contrato B04-1, DB23).
        draft.balance.isEmpty
            ? t('Falta tu saldo de hoy')
            : t('Tu saldo es de hace más de 5 meses. ¿Cuánto tienes hoy?'),
        t('Completar mi saldo'),
        onBalance,
      ),
    };
    final nearest = dated.firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepTitle(title),
        if (onRetry != null) ...[
          const SizedBox(height: RindeSpace.s4),
          RindeBanner(
            tone: RindeBannerTone.neutral,
            message: t('Pendiente de actualizar'),
            action: RindeTextLink(button: true, label: t('Intentar de nuevo'), onPressed: onRetry),
          ),
        ],
        const SizedBox(height: RindeSpace.s5),
        if (view != PlanView.noBalance) ...[
          RindeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (view == PlanView.short) ...[
                  figure(t('Te falta para cubrir tus pagos'), plan.shortfall),
                  row(t('Tienes hoy'), plan.money),
                  ?paymentsRow,
                ] else ...[
                  figure(
                    t('Libre para gastar'),
                    plan.free,
                    detail: t('Hasta el {date}', {'date': dayAndMonth(plan.until, region)}),
                  ),
                  row(t('Tienes hoy'), plan.money),
                  ?paymentsRow,
                  row(t('Te queda'), plan.free),
                ],
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s5),
        ],
        if (view == PlanView.installment && single?.item.type == PaymentType.cuota)
          Text(
            t('Tu cuota del {day} ya está incluida.', {'day': int.parse(single!.date.substring(8))}),
            style: RindeType.body.copyWith(color: p.ink),
          ),
        if (view == PlanView.short && nearest != null) ...[
          heading(t('Tu pago más cercano')),
          const SizedBox(height: RindeSpace.s2),
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nearest.item.name.trim(), style: RindeType.body.copyWith(color: p.ink)),
                Text(
                  [
                    if ((moneyValue(nearest.item.amount) ?? 0) > 0) money(moneyValue(nearest.item.amount)!),
                    debtShortDate(nearest.date, today, region),
                  ].join(' · '),
                  style: RindeType.small.tabular.copyWith(color: p.inkMuted),
                ),
              ],
            ),
          ),
        ],
        if (subheading != null) heading(subheading),
        // `ml/contenido/bienvenida_rin.md` §3.5 (fintrack): repite solo lo que la persona eligió.
        if (view == PlanView.organize) ...[
          const SizedBox(height: RindeSpace.s3),
          draft.usuallyEnoughChoice == 'falta'
              ? RinNote(
                  rin: const Rin(compact: true, emotion: RinEmotion.empatico),
                  text: t('Me dijiste que a veces te falta plata. ¿Quedó algún gasto por fuera?'),
                )
              : RinNote(
                  rin: const Rin(compact: true, emotion: RinEmotion.tranquilo),
                  text: t('¿Quedó algún gasto por fuera?'),
                ),
        ],
        const SizedBox(height: RindeSpace.s6),
        if (onTap != null) RindeButton(label: label, onPressed: onTap),
        for (final (exit, go) in [(t('Ir a Inicio'), onHome), (t('Guardar en mi cuenta'), onSave)])
          if (go != null) ...[
            const SizedBox(height: RindeSpace.s2),
            RindeButton(
              label: exit,
              variant: onTap == null ? RindeButtonVariant.primary : RindeButtonVariant.outline,
              onPressed: go,
            ),
          ],
      ],
    );
  }
}

/// No hubo respuesta del cálculo y no hay una cifra de antes.
class PlanErrorView extends ConsumerWidget {
  const PlanErrorView({super.key, required this.onRetry, this.onSave, this.onHome});
  final VoidCallback onRetry;
  final VoidCallback? onSave;
  final VoidCallback? onHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepTitle(
          t('No pudimos calcular tu plan'),
          subtitle: t('Tus respuestas siguen guardadas en este celular.'),
        ),
        const SizedBox(height: RindeSpace.s6),
        RindeButton(label: t('Intentar de nuevo'), onPressed: onRetry),
        for (final (exit, go) in [(t('Ir a Inicio'), onHome), (t('Guardar en mi cuenta'), onSave)])
          if (go != null) ...[
            const SizedBox(height: RindeSpace.s2),
            RindeButton(label: exit, variant: RindeButtonVariant.outline, onPressed: go),
          ],
      ],
    );
  }
}
