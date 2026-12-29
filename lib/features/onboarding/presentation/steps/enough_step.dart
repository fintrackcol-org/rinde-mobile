import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../rin/rin.dart';
import '../../application/onboarding_controller.dart';
import '../../domain/onboarding_flow.dart';
import '../widgets/onboarding_shell.dart';
import '../widgets/option_card.dart';

/// Si le suele alcanzar la plata (P01B). «Prefiero no responder» lo pone la pantalla. Los textos salen de
/// `ml/contenido/bienvenida_rin.md` §2.2 (fintrack).
class EnoughStep extends ConsumerWidget {
  const EnoughStep({super.key, required this.mode});
  final OnboardingMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = onboardingControllerProvider(mode);
    final draft = ref.watch(provider.select((s) => s.draft));
    final controller = ref.read(provider.notifier);
    final t = ref.watch(trProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepTitle(t('¿Te suele alcanzar la plata hasta tu próximo ingreso?')),
        const SizedBox(height: RindeSpace.s4),
        RinNote(
          rin: const Rin(compact: true, emotion: RinEmotion.curioso),
          text: switch (draft.improveFirst) {
            'deudas' => t('Con esto sabré cómo ayudarte a organizar tus cuotas.'),
            'llegar' => t('Con esto sabré cómo ayudarte a llegar a tu próximo pago.'),
            'ahorro' => t('Con esto sabré cómo ayudarte a empezar a ahorrar.'),
            'gastos' => t('Con esto sabré cómo ayudarte a entender tus gastos.'),
            _ => t('Con esto sabré cómo ayudarte mejor.'),
          },
        ),
        const SizedBox(height: RindeSpace.s2),
        for (final (choice, title) in [
          ('sobra', t('Me suele sobrar')),
          ('justo', t('Llego con lo justo')),
          ('falta', t('A veces me falta')),
          ('no_se', t('No estoy seguro')),
        ])
          Padding(
            padding: const EdgeInsets.only(top: RindeSpace.s3),
            child: OptionCard(
              title: title,
              selected: draft.usuallyEnoughChoice == choice,
              single: true,
              onTap: () => controller.setEnough(choice),
            ),
          ),
      ],
    );
  }
}
