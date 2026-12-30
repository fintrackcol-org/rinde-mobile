import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/network/api_exception.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_spinner.dart';
import '../application/guest_plan_provider.dart';
import '../application/onboarding_controller.dart';
import '../data/demo_onboarding_repository.dart';
import '../data/onboarding_repository.dart';
import '../domain/commitments.dart' show bogotaDay;
import '../domain/guest_plan.dart';
import '../domain/onboarding_flow.dart';
import 'demo_panel.dart';
import 'finish_views.dart';
import 'steps/balance_step.dart';
import 'steps/country_step.dart';
import 'steps/enough_step.dart';
import 'steps/hello_step.dart';
import 'steps/income_step.dart';
import 'steps/payments_step.dart';
import 'steps/tour_step.dart';
import 'summary_view.dart';
import 'widgets/onboarding_shell.dart';
import '../../home/application/home_providers.dart' show clockProvider, invalidateHome;

/// Bienvenida (pages/app/Welcome.jsx). Tres modos de entrada explícitos (rutas propias): completa, sin
/// cuenta y solo las tres preguntas de plata.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, required this.mode, this.improveFirst});
  final OnboardingMode mode;

  /// El objetivo que se eligió en la pantalla de entrada, tal como llegó en la ruta.
  final String? improveFirst;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final AppLifecycleListener _lifecycle;

  OnboardingProvider get _provider => onboardingControllerProvider(widget.mode);
  OnboardingController get _controller => ref.read(_provider.notifier);

  @override
  void initState() {
    super.initState();
    // Llamada, otra app, cierre: el borrador se escribe en el acto (no solo al terminar la espera).
    _lifecycle = AppLifecycleListener(onHide: () => _controller.flush(), onPause: () => _controller.flush());
    // Después de dibujar: aquí todavía no se puede cambiar un proveedor.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.setImproveFirst(widget.improveFirst);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _leave() {
    // El idioma de la vista previa no sale de la bienvenida: vuelve el de la región guardada.
    ref.invalidate(displayLanguageProvider);
    context.go(Routes.app);
  }

  void _onBack() {
    if (_controller.back()) return;
    if (widget.mode == OnboardingMode.guest) {
      return context.canPop() ? context.pop() : context.go(Routes.welcome);
    }
    if (widget.mode != OnboardingMode.questions) return;
    // Salió sin terminar: en esta sesión la entrada ya no la devuelve aquí (si no, con las fuentes
    // pendientes no podría llegar al Inicio).
    ref.read(resumeDeferredProvider.notifier).defer();
    _leave();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(_provider);
    final t = ref.watch(trProvider);

    // Ya la hizo: no se vuelve a mostrar (la web sí la repite).
    ref.listen(_provider.select((s) => s.alreadyDone), (_, done) {
      if (done) _leave();
    });
    // «Ahora no»: directo al Inicio, como la web; celebrar solo cuando se terminó de verdad.
    ref.listen(_provider.select((s) => s.outcome), (_, outcome) {
      if (outcome == OnboardingOutcome.skipped) _leave();
      // Sin cuenta: las respuestas quedaron en el dispositivo; la cuenta se pide al final.
      if (outcome == OnboardingOutcome.savedLocally) context.go(Routes.register);
    });

    if (!state.ready) {
      return const Scaffold(body: Center(child: RindeSpinner(size: 28)));
    }

    if (state.damaged) {
      return Scaffold(
        body: SafeArea(
          child: RindeStateView(
            icon: RindeIcons.circleAlert,
            title: t('No pudimos abrir lo que tenías guardado'),
            message: t('Tus respuestas no se pueden leer en este celular. Tendrás que responder otra vez.'),
            actions: [RindeButton(label: t('Empezar de nuevo'), onPressed: _controller.startOver)],
          ),
        ),
      );
    }

    final outcome = state.outcome;
    if (outcome == OnboardingOutcome.saved) return CelebrationView(onDone: _leave);
    if (outcome == OnboardingOutcome.skipped || outcome == OnboardingOutcome.savedLocally) {
      return const Scaffold(body: Center(child: RindeSpinner(size: 28)));
    }
    if (outcome == OnboardingOutcome.demoSaved || outcome == OnboardingOutcome.demoSkipped) {
      final repo = ref.read(onboardingRepositoryProvider);
      return DemoFinishedView(
        outcome: outcome!,
        calls: repo is DemoOnboardingRepository ? repo.calls : const [],
        onRestart: () async {
          if (repo is DemoOnboardingRepository) await repo.reset();
          if (!mounted) return;
          invalidateHome(ref.invalidate);
          await _controller.restartDemo();
          if (!mounted) return;
          ref.invalidate(pendingSourcesProvider);
          if (widget.mode == OnboardingMode.questions) _leave();
        },
        onExit: _leave,
      );
    }

    final screen = _screen(state, t);
    if (!state.isDemo) return screen;
    // MODO DEMOSTRACIÓN: franja propia arriba (no tapa nada); la pantalla pierde el margen superior
    // porque la franja ya ocupa la barra de estado.
    return Column(
      children: [
        DemoStrip(onTap: () => showDemoPanel(context, mode: widget.mode)),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: true, child: screen),
        ),
      ],
    );
  }

  Widget _screen(OnboardingState state, Tr t) {
    final position = state.position;
    // Sin cuenta todas las preguntas son la sección 2 de 3: la 1 es la entrada (P01A) y la 3, el resumen.
    final guest = widget.mode == OnboardingMode.guest;
    final plan = OnboardingSteps.isPlan(position);

    // Saludo: pantalla propia, sin marco. Atrás del sistema sale de la app (como la web, no hay Atrás).
    if (position == OnboardingSteps.hello) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            (context.palette.brightness == Brightness.dark
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .copyWith(statusBarColor: Colors.transparent),
        child: HelloStep(mode: widget.mode),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: OnboardingShell(
        position: position,
        step: plan
            ? 3
            : guest
            ? 2
            : state.step,
        total: guest ? 3 : state.total,
        section: plan
            ? t('Tu plan')
            : guest
            ? t('Tu situación')
            : null,
        direction: state.direction,
        busy: state.busy != null,
        error: state.error?.resolve(t),
        onBack: _onBack,
        // Las preguntas traen su propia salida abajo.
        onSkip: position == OnboardingSteps.country || OnboardingSteps.isTour(position)
            ? _controller.skip
            : null,
        labels: OnboardingShellLabels(
          back: t('Atrás'),
          skip: t('Omitir'),
          progress: t('Avance de la bienvenida'),
          stepOf: (step, total) =>
              t(guest ? '{step} de {total}' : 'Paso {step} de {total}', {'step': step, 'total': total}),
        ),
        action: _action(state, t),
        child: _content(position),
      ),
    );
  }

  Widget _content(int position) {
    if (position == OnboardingSteps.country) return CountryStep(mode: widget.mode);
    if (OnboardingSteps.isTour(position)) {
      return TourStep(index: position - OnboardingSteps.tour, onNext: _controller.next, onBack: _onBack);
    }
    if (position == OnboardingSteps.enough) return EnoughStep(mode: widget.mode);
    if (position == OnboardingSteps.income) return IncomeStep(mode: widget.mode);
    if (position == OnboardingSteps.balance) return BalanceStep(mode: widget.mode);
    if (position == OnboardingSteps.summary) return SummaryView(mode: widget.mode);
    if (position == OnboardingSteps.result) return _result();
    return PaymentsStep(mode: widget.mode);
  }

  /// El resultado con lo que respondió el servidor. «Ir a Inicio», «Revisar mi cuota», «Ver próximo pago» y
  /// «Crear mi primera meta» no se muestran hasta que exista su pantalla (B04-11, B04-13 y B04-14). Mientras
  /// no esté «Ir a Inicio», la salida es «Guardar en mi cuenta», que lleva al registro.
  Widget _result() => Consumer(
    builder: (context, ref, _) {
      final plan = ref.watch(guestPlanProvider);
      // El servidor no aceptó una respuesta: se abre su paso en vez de repetir lo mismo.
      ref.listen(guestPlanProvider, (_, next) {
        if (next.isLoading) return;
        if (next.error case final ApiException e when e.status == 422) _controller.planRejected(e);
      });
      void retry() => ref.invalidate(guestPlanProvider);
      if (plan.isLoading) return const Center(child: RindeSpinner(size: 28));
      final draft = ref.watch(_provider.select((s) => s.draft));
      // Sin red, la última cifra si sigue siendo de estas respuestas.
      final value = plan.value ?? savedPlan(draft, bogotaDay(ref.watch(clockProvider)()));
      if (value != null) {
        return PlanResultView(
          plan: value,
          draft: draft,
          onRetry: plan.hasError ? retry : null,
          onSave: _controller.later,
          onExpenses: () => _controller.edit(OnboardingSteps.payments),
          onBalance: () => _controller.edit(OnboardingSteps.balance),
        );
      }
      return PlanErrorView(onRetry: retry, onSave: _controller.later);
    },
  );

  /// El botón principal y, debajo, la salida que deja la respuesta pendiente.
  Widget _twoExits(Widget primary, {required String other, required bool busy}) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      primary,
      Center(
        child: RindeTextLink(
          button: true,
          label: other,
          color: context.palette.inkMuted,
          onPressed: busy ? null : _controller.skip,
        ),
      ),
    ],
  );

  Widget _action(OnboardingState state, Tr t) {
    final position = state.position;
    if (position == OnboardingSteps.country) {
      return RindeButton(
        label: t('Seguir'),
        loading: state.busy == OnboardingBusy.region,
        onPressed: state.busy != null ? null : _controller.saveRegion,
      );
    }
    // El resultado trae sus botones.
    if (position == OnboardingSteps.result) return const SizedBox.shrink();
    if (position == OnboardingSteps.summary) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RindeButton(label: t('Ver mi plan'), onPressed: _controller.seePlan),
          Center(
            child: RindeTextLink(
              button: true,
              label: t('Volver a editar'),
              color: context.palette.inkMuted,
              onPressed: _onBack,
            ),
          ),
        ],
      );
    }
    final busy = state.busy != null;
    final saving = state.busy == OnboardingBusy.finishing;
    if (position == OnboardingSteps.enough) {
      final choice = state.draft.usuallyEnoughChoice;
      return _twoExits(
        RindeButton(
          label: t('Continuar'),
          onPressed: busy || choice == null || choice == 'prefiero_no' ? null : _controller.next,
        ),
        other: t('Prefiero no responder'),
        busy: busy,
      );
    }
    if (position == OnboardingSteps.income) {
      return RindeButton(
        label: t('Continuar'),
        // Sin ninguna fuente el servidor no puede armar el plan.
        onPressed: busy || !state.draft.hasSources ? null : _controller.next,
      );
    }
    if (position == OnboardingSteps.balance) {
      return _twoExits(
        RindeButton(
          label: t('Continuar'),
          loadingLabel: t('Guardando…'),
          loading: saving,
          onPressed: busy || state.draft.balance.isEmpty ? null : _controller.confirmBalance,
        ),
        other: t('Completar después'),
        busy: busy,
      );
    }
    if (position == OnboardingSteps.payments) {
      final empty = state.draft.items.isEmpty;
      return _twoExits(
        RindeButton(
          label: empty ? t('No tengo pagos pendientes') : t('Confirmar mis pagos'),
          variant: empty ? RindeButtonVariant.outline : RindeButtonVariant.primary,
          loadingLabel: t('Guardando…'),
          loading: saving,
          onPressed: busy ? null : _controller.finish,
        ),
        other: t('Lo reviso después'),
        busy: busy,
      );
    }
    return RindeButton(label: t('Siguiente'), onPressed: busy ? null : _controller.next);
  }
}

// Alias corto del tipo del proveedor con argumento.
typedef OnboardingProvider = NotifierProvider<OnboardingController, OnboardingState>;

/// Mientras carga el estado de la bienvenida, el fondo del tema (sin destellos).
class OnboardingLoading extends StatelessWidget {
  const OnboardingLoading({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.palette.canvas,
    child: const Center(child: RindeSpinner(size: 28)),
  );
}
