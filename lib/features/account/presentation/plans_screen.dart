import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/region/region_provider.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../shell/presentation/pushed_frame.dart';

/// Precios de ejemplo de la beta: nada de esta pantalla se cobra todavía (Plans.jsx).
const proMonthly = 9000;
const proYearly = 79000;

const _freeFeatures = [
  'Movimientos y presupuestos',
  'Consejos y salud financiera',
  'Vacas y negocios',
  'Registro por voz y sin conexión',
];
const _proIdeas = [
  'Todo lo del plan Gratis',
  'Registro por WhatsApp',
  'Metas de ahorro personales',
  'Alertas de gastos inusuales',
];

/// Precio en pesos colombianos, sin decimales, con el formato es-CO de la web en cualquier idioma:
/// «$ 79.000». A quien usa otra moneda se le dice cuál es («COP 79.000»): en dólares, «$ 9.000» se
/// leería como 9 dólares.
String formatPrice(int value, {String currency = 'COP'}) =>
    '${currency == 'COP' ? r'$' : 'COP'} ${value.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';

/// Cuánto se ahorra al pagar el año frente a doce meses, en porcentaje entero.
int yearlySavings(int monthly, int yearly) => ((1 - yearly / (monthly * 12)) * 100).round();

/// `/app/planes` (Plans.jsx): los planes como ejemplo, para que se vea hacia dónde va Rinde. No tiene
/// botón de pago: durante la beta no se cobra nada.
class PlansScreen extends ConsumerWidget {
  const PlansScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final currency = ref.watch(appRegionProvider).currency;
    return PushedFrame(
      title: t('Planes'),
      fallback: Routes.account,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s1, RindeSpace.s4, RindeSpace.s6),
        children: [
          Text(
            t('Así podrían verse cuando Rinde salga de la beta.'),
            style: RindeType.body.copyWith(color: p.inkMuted),
          ),
          const SizedBox(height: RindeSpace.s6),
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
                    t(
                      'Beta: aún no se cobra nada. Los precios y lo que incluye cada plan son ejemplos y pueden cambiar.',
                    ),
                    style: RindeType.small.copyWith(color: p.brand),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s5),
          _Plan(
            title: t('Gratis'),
            price: Text('\$ 0', style: _priceStyle(p)),
            note: t('Lo que ya usas hoy.'),
            features: [for (final f in _freeFeatures) t(f)],
          ),
          const SizedBox(height: RindeSpace.s5),
          _Plan(
            title: t('Pro'),
            pro: true,
            price: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '${formatPrice(proMonthly, currency: currency)} '),
                  TextSpan(
                    text: t('al mes'),
                    style: RindeType.small.copyWith(color: p.inkMuted),
                  ),
                ],
              ),
              style: _priceStyle(p).copyWith(fontFeatures: RindeType.tabular),
            ),
            note:
                '${t('O')} ${formatPrice(proYearly, currency: currency)} ${t('al año: ahorras')} ${yearlySavings(proMonthly, proYearly)} %.',
            features: [for (final f in _proIdeas) t(f)],
            footnote: t('Lo nuevo de este plan aún no existe: son ideas.'),
          ),
        ],
      ),
    );
  }

  static TextStyle _priceStyle(RindePalette p) => RindeType.headline.copyWith(color: p.ink);
}

class _Plan extends StatelessWidget {
  const _Plan({
    required this.title,
    required this.price,
    required this.note,
    required this.features,
    this.pro = false,
    this.footnote,
  });
  final String title;
  final Widget price;
  final String note;
  final List<String> features;
  final bool pro;
  final String? footnote;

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
                if (pro) ...[
                  RindeIcon(RindeIcons.sparkles, size: 16, color: p.brand),
                  const SizedBox(width: RindeSpace.s2),
                ],
                Flexible(
                  child: Text(title, style: RindeType.title.copyWith(color: p.ink)),
                ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s2),
          price,
          const SizedBox(height: RindeSpace.s1),
          Text(note, style: RindeType.small.copyWith(color: p.inkMuted)),
          const SizedBox(height: RindeSpace.s4),
          for (final (i, f) in features.indexed) ...[
            if (i > 0) const SizedBox(height: RindeSpace.s2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: RindeIcon(RindeIcons.check, size: 16, color: p.positive),
                ),
                const SizedBox(width: RindeSpace.s2),
                Expanded(
                  child: Text(f, style: RindeType.small.copyWith(color: p.ink)),
                ),
              ],
            ),
          ],
          if (footnote case final footnote?) ...[
            const SizedBox(height: RindeSpace.s3),
            Text(footnote, style: RindeType.caption.copyWith(color: p.inkMuted)),
          ],
        ],
      ),
    );
  }
}
