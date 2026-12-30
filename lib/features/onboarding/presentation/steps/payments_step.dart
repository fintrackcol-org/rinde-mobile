import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../rin/rin.dart';
import '../../application/onboarding_controller.dart';
import '../../domain/commitments.dart';
import '../../domain/onboarding_flow.dart';
import '../payments/payment_widgets.dart';
import '../widgets/onboarding_shell.dart';
import '../widgets/option_card.dart';

/// Los pagos por delante. Sin pagos (P06A) se elige qué agregar; con pagos (P02A), la lista
/// para revisarla. Las salidas («Confirmar mis pagos», «Lo reviso después») las pone la pantalla.
class PaymentsStep extends ConsumerWidget {
  const PaymentsStep({super.key, required this.mode});
  final OnboardingMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingControllerProvider(mode));
    final t = ref.watch(trProvider);
    final p = context.palette;
    final items = state.draft.items;
    final empty = items.isEmpty;
    final locked = state.paymentsLocked;
    final atLimit = items.length >= maxCommitments;
    final choice = state.draft.usuallyEnoughChoice;

    Widget option(PaymentType type, String title, [String? subtitle]) => Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s3),
      child: OptionCard(
        icon: paymentIcon(type),
        title: title,
        subtitle: subtitle,
        onTap: atLimit ? null : () => showPaymentSheet(context, mode: mode, type: type),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        empty
            ? StepTitle(t('¿Qué pagos tienes por delante?'), subtitle: t('¿Tienes algún pago pendiente?'))
            : StepTitle(t('Tus próximos pagos')),
        if (locked) ...[
          const SizedBox(height: RindeSpace.s3),
          // La etapa 1 ya salió; el servidor no pisa ni borra pagos con el mismo nombre.
          Semantics(
            liveRegion: true,
            child: Text(
              state.paymentsSaved
                  ? t('Tus pagos ya quedaron guardados. Si quieres cambiarlos, hazlo luego en Mi plata.')
                  : t(
                      'No sabemos si tus pagos alcanzaron a guardarse. «Confirmar mis pagos» los envía otra vez. Si ya los cambiaste en la web, toca «Lo reviso después» para no repetirlos.',
                    ),
              style: RindeType.small.copyWith(color: p.inkMuted),
            ),
          ),
        ],
        // Rin repite solo lo que la persona eligió (`ml/contenido/bienvenida_rin.md` §3.1, fintrack).
        if (!empty && !locked) ...[
          const SizedBox(height: RindeSpace.s4),
          RinNote(
            rin: Rin(compact: true, emotion: choice == 'falta' ? RinEmotion.empatico : RinEmotion.tranquilo),
            text: switch (choice) {
              'justo' => t('Dijiste que llegas con lo justo. Veamos qué pagos vienen primero.'),
              'sobra' => t('Dijiste que te suele sobrar. Veamos qué pagos vienen primero.'),
              'falta' => t('Dijiste que a veces te falta. Veamos qué pagos vienen primero.'),
              _ => t('Veamos qué pagos vienen primero.'),
            },
          ),
        ],
        const SizedBox(height: RindeSpace.s2),
        if (empty) ...[
          option(PaymentType.cuota, t('Cuotas'), t('Moto, celular o préstamo')),
          option(PaymentType.tarjeta, t('Tarjeta de crédito'), t('El pago que viene')),
          option(PaymentType.fijo, t('Pagos fijos'), t('Arriendo, servicios o internet')),
        ],
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(top: RindeSpace.s3),
            child: PaymentRow(
              key: ValueKey(item.key),
              item: item,
              highlighted: state.errorItemKey == item.key,
              onEdit: locked
                  ? null
                  : () => showPaymentSheet(context, mode: mode, type: item.type, item: item),
            ),
          ),
        if (!empty && !locked) ...[
          const SizedBox(height: RindeSpace.s6),
          Semantics(
            header: true,
            child: Text(t('Agregar otro pago'), style: RindeType.bodyMedium.copyWith(color: p.ink)),
          ),
          if (atLimit)
            // El servidor recibe hasta 30 por bienvenida.
            Text(
              t('Para agregar otro pago, primero quita uno.'),
              style: RindeType.small.copyWith(color: p.inkMuted),
            ),
          option(PaymentType.cuota, t('Cuota')),
          option(PaymentType.tarjeta, t('Tarjeta')),
          option(PaymentType.fijo, t('Pago fijo')),
        ],
      ],
    );
  }
}
