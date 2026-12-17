import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../shell/presentation/pushed_frame.dart';

const _freeFeatures = [
  'Deudas, tarjetas y planes de deuda',
  'Presupuestos y metas',
  'Kakeibo y lecciones esenciales',
  '15 consultas al asistente al mes',
  'Los primeros 10 registros por WhatsApp',
];
const _premiumPromises = [
  'Anota sin abrir la app',
  'Que no se te pase un pago',
  'Pregúntale a Rin por tu plata',
];
const _premiumDetails = [
  'Registra escribiendo por WhatsApp.',
  'Avisos de cuotas y pagos por WhatsApp.',
  'Hasta 40 consultas al día.',
];

/// `/app/planes`: información de la beta, sin precio ni cobro. Lo básico de tu plata es gratis; Premium se presenta como tres promesas.
class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return PushedFrame(
      title: t('Planes'),
      fallback: Routes.account,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s1, RindeSpace.s4, RindeSpace.s6),
        children: [
          Container(
            padding: const EdgeInsets.all(RindeSpace.s3),
            decoration: BoxDecoration(color: p.brandSoft, borderRadius: RindeRadius.brXl),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: RindeIcon(RindeIcons.info, size: 16, color: p.brand),
                ),
                const SizedBox(width: RindeSpace.s2),
                Expanded(
                  child: Text(
                    t('Premium llega pronto. Hoy no se cobra nada.'),
                    style: RindeType.small.copyWith(color: p.brand),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s5),
          _Plan(title: t('Gratis'), features: [for (final f in _freeFeatures) t(f)]),
          const SizedBox(height: RindeSpace.s5),
          _Plan(
            title: t('Premium'),
            premium: true,
            features: [for (final f in _premiumPromises) t(f)],
            details: [for (final f in _premiumDetails) t(f)],
          ),
          const SizedBox(height: RindeSpace.s5),
          RindeButton(
            label: t('Volver a Yo'),
            variant: RindeButtonVariant.ghost,
            onPressed: () => context.canPop() ? context.pop() : context.go(Routes.account),
          ),
        ],
      ),
    );
  }
}

class _Plan extends StatelessWidget {
  const _Plan({required this.title, required this.features, this.details, this.premium = false});
  final String title;
  final List<String> features;
  final List<String>? details;
  final bool premium;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return RindeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Row(
              children: [
                if (premium) ...[
                  RindeIcon(RindeIcons.sparkles, size: 16, color: p.brand),
                  const SizedBox(width: RindeSpace.s2),
                ],
                Flexible(
                  child: Text(title, style: RindeType.title.copyWith(color: p.ink)),
                ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s4),
          for (final (i, f) in features.indexed) ...[
            if (i > 0) const SizedBox(height: RindeSpace.s3),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: RindeIcon(RindeIcons.check, size: 16, color: p.positive),
                ),
                const SizedBox(width: RindeSpace.s2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f, style: RindeType.small.copyWith(color: p.ink)),
                      if (details != null)
                        Text(details![i], style: RindeType.caption.copyWith(color: p.inkMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
