import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/config/app_config.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_logo.dart';
import '../../../design/widgets/rinde_motion.dart';
import '../../auth/application/session_controller.dart';
import '../../onboarding/presentation/demo_panel.dart';
import '../../rin/rin.dart';

/// Primera pantalla sin sesión. Porte del cierre violeta de la landing
/// (`components/home/CallToAction.jsx`): Rin saluda, promete «Gratis para empezar» y «Sin conectar tu banco» y lleva a las preguntas sin pedir cuenta (B01-2).
class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final size = MediaQuery.sizeOf(context);
    // Rin: h-[clamp(9rem,26dvh,14rem)]; el disco guarda la proporción de la web (size-24 bajo h-28).
    final rinHeight = (size.height * 0.26).clamp(144.0, 224.0);
    final discSize = rinHeight * 96 / 112;
    // Título: text-[clamp(2.5rem,12vw,3rem)] con leading 0.98 y tracking -0.04em.
    final titleSize = (size.width * 0.09).clamp(
      30.0,
      38.0,
    ); // título largo (pregunta): más chico que el lema anterior

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: RindeBrand.violet,
      ),
      child: Scaffold(
        backgroundColor: RindeBrand.violet,
        body: SafeArea(
          child: CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: RindeSpace.readableColumn),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(RindeSpace.s4, 0, RindeSpace.s4, RindeSpace.s6),
                      child: Column(
                        children: [
                          const SizedBox(height: 64, child: Center(child: RindeLogo(onBrand: true))),
                          const Spacer(),
                          const SizedBox(height: RindeSpace.s4),
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: discSize,
                                height: discSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: RindeBrand.white.withValues(alpha: 0.15),
                                ),
                              ),
                              SizedBox(
                                height: rinHeight,
                                width: rinHeight * 200 / 290,
                                // Rin se queda quieto solo con movimiento reducido del sistema.
                                child: Rin(
                                  emotion: RinEmotion.feliz,
                                  gesture: RinGesture.saludar,
                                  level: 1,
                                  tidy: 1,
                                  semanticLabel: t('Rin, la mascota de Rinde, te saluda'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: RindeSpace.s6),
                          _Rise(
                            index: 0,
                            child: Semantics(
                              header: true,
                              child: Text(
                                t('¿Cuánto puedes gastar hasta que te vuelva a entrar plata?'),
                                textAlign: TextAlign.center,
                                // El título ya es enorme: con texto grande del sistema crece hasta 1,3x
                                // para que las palabras no se partan a 320 de ancho.
                                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                                style: RindeType.hero.copyWith(
                                  fontSize: titleSize,
                                  height: 0.98,
                                  letterSpacing: -0.04 * titleSize,
                                  color: RindeBrand.white,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: RindeSpace.s5),
                          _Rise(
                            index: 1,
                            child: Text(
                              t('Contamos también tus cuotas.'),
                              textAlign: TextAlign.center,
                              style: RindeType.body.copyWith(color: RindeBrand.onVioletMuted),
                            ),
                          ),
                          const SizedBox(height: RindeSpace.s3),
                          // Las dos promesas antes de preguntar (B01-2): quitan el miedo al precio y al banco.
                          _Rise(
                            index: 2,
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              spacing: RindeSpace.s4,
                              runSpacing: RindeSpace.s1,
                              children: [
                                _Promise(t('Gratis para empezar')),
                                _Promise(t('Sin conectar tu banco')),
                              ],
                            ),
                          ),
                          const SizedBox(height: RindeSpace.s8),
                          const Spacer(),
                          _Rise(
                            index: 3,
                            child: RindeButton(
                              label: t('Empezar'),
                              variant: RindeButtonVariant.onBrand,
                              pill: true,
                              trailing: const RindeIcon(RindeIcons.arrowRight, size: 16),
                              onPressed: () => context.push(Routes.welcomeQuestions),
                            ),
                          ),
                          const SizedBox(height: RindeSpace.s2),
                          // Enlace discreto: quien ya tiene cuenta lo encuentra sin competir con «Empezar».
                          _Rise(
                            index: 4,
                            child: Center(
                              child: RindeTextLink(
                                label: t('Ya tengo cuenta'),
                                color: RindeBrand.white,
                                style: RindeType.body.w(FontWeight.w500),
                                onPressed: () => context.push(Routes.login),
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
          color: RindeBrand.onVioletMuted,
          onPressed: () => _open(context, ref),
        ),
      ),
    );
  }
}

/// Una promesa corta con su check («Gratis para empezar»).
class _Promise extends StatelessWidget {
  const _Promise(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: RindeSpace.s1,
    children: [
      const ExcludeSemantics(child: RindeIcon(RindeIcons.check, size: 16, color: RindeBrand.onVioletMuted)),
      Flexible(
        child: Text(label, style: RindeType.body.copyWith(color: RindeBrand.onVioletMuted)),
      ),
    ],
  );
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
