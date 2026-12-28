import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/config/app_config.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/theme/rinde_theme.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_logo.dart';
import '../../../design/widgets/rinde_motion.dart';
import '../../auth/application/session_controller.dart';
import '../../onboarding/data/draft_store.dart';
import '../../onboarding/presentation/demo_panel.dart';
import '../../rin/rin.dart';

/// Lo enciende B04-11 cuando el Inicio del invitado esté fusionado. Hoy, sin sesión, todo /app manda al login.
const _guestHomeReady = false;

/// Primera pantalla sin sesión (P01A del diseño de la bienvenida como invitado): Rin saluda y pregunta qué
/// quiere resolver la persona. Elige un objetivo y sigue a las preguntas sin crear cuenta ni decir su país.
/// No guarda nada ni llama al servidor: el objetivo viaja en la ruta (`?objetivo=`) y lo guarda B02-1.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  /// Valor del contrato B04-1 V1.2 (llegar, deudas, ahorro o gastos); null = sin elegir.
  String? _goal;

  /// Un doble toque rápido no abre las preguntas dos veces (dos controladores sobre el mismo borrador).
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_markSaved());
  }

  /// Marca el objetivo que ya había elegido. Si alcanzó a tocar otro, manda ese.
  Future<void> _markSaved() async {
    final goal = await savedGuestGoal(ref.read(draftStoreProvider));
    if (mounted && goal != null && _goal == null) setState(() => _goal = goal);
  }

  Future<void> _continue() async {
    if (_leaving) return;
    _leaving = true;
    try {
      await context.push(Uri(path: Routes.welcomeQuestions, queryParameters: {'objetivo': _goal}).toString());
    } finally {
      _leaving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final size = MediaQuery.sizeOf(context);
    final rinHeight = (size.height * 0.16).clamp(96.0, 150.0);
    final goals = [
      ('llegar', RindeIcons.calendarDays, t('Llegar al próximo pago')),
      ('deudas', RindeIcons.creditCard, t('Organizar mis cuotas')),
      ('ahorro', RindeIcons.piggyBank, t('Empezar a ahorrar')),
      ('gastos', RindeIcons.chartPie, t('Entender mis gastos')),
    ];

    return Theme(
      data: RindeTheme.light,
      child: Builder(
        builder: (context) {
          final p = context.palette;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: p.canvas,
            ),
            child: Scaffold(
              backgroundColor: p.canvas,
              body: SafeArea(
                child: CustomScrollView(
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: RindeSpace.readableColumn),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              RindeSpace.s4,
                              0,
                              RindeSpace.s4,
                              RindeSpace.s6,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ConstrainedBox(
                                  constraints: const BoxConstraints(minHeight: 64),
                                  child: Row(
                                    children: [
                                      RindeLogo(color: p.ink),
                                      const SizedBox(width: RindeSpace.s3),
                                      // Con letra grande o en otro idioma el enlace baja de línea en vez de salirse.
                                      Expanded(
                                        child: Align(
                                          alignment: AlignmentDirectional.centerEnd,
                                          child: RindeTextLink(
                                            label: t('Ya tengo cuenta'),
                                            color: p.brand,
                                            onPressed: () => context.push(Routes.login),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                _Steps(
                                  done: 1,
                                  of: 3,
                                  label: t('Paso {step} de {total}', {'step': '1', 'total': '3'}),
                                ),
                                const SizedBox(height: RindeSpace.s5),
                                Center(
                                  child: SizedBox(
                                    height: rinHeight,
                                    width: rinHeight * 200 / 290,
                                    // Rin se queda quieto solo con movimiento reducido del sistema.
                                    child: Rin(
                                      emotion: RinEmotion.feliz,
                                      gesture: RinGesture.guinar,
                                      level: 1,
                                      tidy: 1,
                                      semanticLabel: t('Rin, la mascota de Rinde, te saluda'),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: RindeSpace.s4),
                                _Rise(
                                  index: 0,
                                  child: Text(
                                    t('¡Hola! Soy Rin.'),
                                    textAlign: TextAlign.center,
                                    style: RindeType.bodyMedium.copyWith(color: p.brand),
                                  ),
                                ),
                                const SizedBox(height: RindeSpace.s2),
                                _Rise(
                                  index: 1,
                                  child: Semantics(
                                    header: true,
                                    child: Text(
                                      t('¿Qué quieres resolver con tu plata hoy?'),
                                      textAlign: TextAlign.center,
                                      style: RindeType.headline.copyWith(color: p.ink),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: RindeSpace.s2),
                                _Rise(
                                  index: 2,
                                  child: Text(
                                    t('Elige por dónde quieres empezar.'),
                                    textAlign: TextAlign.center,
                                    style: RindeType.body.copyWith(color: p.inkMuted),
                                  ),
                                ),
                                const SizedBox(height: RindeSpace.s5),
                                for (final (i, (value, icon, label)) in goals.indexed) ...[
                                  if (i > 0) const SizedBox(height: RindeSpace.s3),
                                  _Rise(
                                    index: 3 + i,
                                    child: _GoalCard(
                                      icon: icon,
                                      label: label,
                                      selected: _goal == value,
                                      onTap: () => setState(() => _goal = value),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: RindeSpace.s6),
                                const Spacer(),
                                RindeButton(
                                  label: t('Continuar'),
                                  pill: true,
                                  onPressed: _goal == null ? null : _continue,
                                ),
                                if (_guestHomeReady)
                                  Padding(
                                    padding: const EdgeInsets.only(top: RindeSpace.s2),
                                    child: Center(
                                      child: RindeTextLink(
                                        label: t('Ir a Inicio como invitado'),
                                        color: p.inkMuted,
                                        onPressed: () => unawaited(
                                          ref.read(sessionControllerProvider.notifier).enterAsGuest(),
                                        ),
                                      ),
                                    ),
                                  ),
                                const _DemoEntry(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Barra de avance de la bienvenida: [of] tramos, los primeros [done] llenos.
class _Steps extends StatelessWidget {
  const _Steps({required this.done, required this.of, required this.label});

  final int done;
  final int of;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < of; i++) ...[
              if (i > 0) const SizedBox(width: RindeSpace.s2),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i < done ? p.brand : p.line,
                    borderRadius: BorderRadius.circular(RindeRadius.pill),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Una tarjeta de objetivo. Se eligen de a una, como botones de opción.
class _GoalCard extends StatelessWidget {
  const _GoalCard({required this.icon, required this.label, required this.selected, required this.onTap});

  final RindeIcons icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? p.brandSoft : p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: RindeRadius.brX2,
          side: BorderSide(color: selected ? p.brand : p.line, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: RindeRadius.brX2,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s3),
              child: Row(
                children: [
                  RindeIcon(icon, size: 22, color: p.brand),
                  const SizedBox(width: RindeSpace.s3),
                  Expanded(
                    child: Text(label, style: RindeType.bodyMedium.copyWith(color: p.ink)),
                  ),
                  if (selected) RindeIcon(RindeIcons.circleCheck, size: 20, color: p.brand),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// MODO DEMOSTRACIÓN (solo desarrollo, DEMO_MODE=true): entra con una cuenta sintética sin servidor.
/// En cualquier otra compilación no ocupa espacio.
class _DemoEntry extends ConsumerWidget {
  const _DemoEntry();

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final scenario = await showDemoScenarioSheet(context);
    if (scenario == null || !context.mounted) return;
    await ref.read(sessionControllerProvider.notifier).signInDemo(scenario.name);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(appConfigProvider).demoMode) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s2),
      child: Center(
        child: RindeTextLink(
          button: true,
          // TEXTO NUEVO (solo desarrollo)
          label: 'Probar sin servidor (demo)',
          color: context.palette.inkMuted,
          onPressed: () => _open(context, ref),
        ),
      ),
    );
  }
}

/// Entrada escalonada `animate-rise` de la web: `animationDelay n*50ms`.
class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => RindeFadeUp(
    offset: 10,
    duration: RindeMotion.rise,
    delay: Duration(milliseconds: index * 50),
    child: SizedBox(width: double.infinity, child: child),
  );
}
