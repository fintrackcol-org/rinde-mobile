import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_line.dart';
import '../../../home/data/home_models.dart' show BudgetLevel;

/// Color de un presupuesto según su alerta (LEVEL_STYLES de BudgetList.jsx).
Color budgetColor(BuildContext context, BudgetLevel level) {
  final p = context.palette;
  return switch (level) {
    BudgetLevel.none => p.positive,
    BudgetLevel.warning => p.caution,
    BudgetLevel.exceeded => p.negative,
  };
}

/// Barra de avance redonda sobre ink/10. [share] de 0 a 1: pasado el 100 % queda llena (el número
/// dice cuánto).
class PlanBar extends StatelessWidget {
  const PlanBar({super.key, required this.share, required this.color, this.height = 8});

  final double share;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) =>
      RindeLine(value: share, color: color, height: height, showCoin: false);
}

/// Aviso en una caja del color de su tono, con ícono: rojo si [negative], amarillo si no (BudgetAlert
/// y el hueco del Calendario). Con [onTap] es un enlace con flecha.
class PlanAlert extends StatelessWidget {
  const PlanAlert({super.key, required this.message, required this.negative, required this.icon, this.onTap});

  final String message;
  final bool negative;
  final RindeIcons icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = negative ? p.negative : p.caution;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: 14),
      child: Row(
        children: [
          RindeIcon(icon, size: 20, color: color),
          const SizedBox(width: RindeSpace.s3),
          Expanded(
            child: Text(message, style: RindeType.small.w(FontWeight.w500).copyWith(color: color)),
          ),
          if (onTap != null) RindeIcon(RindeIcons.chevronRight, size: 16, color: color),
        ],
      ),
    );
    return Semantics(
      container: true,
      link: onTap != null,
      child: Material(
        color: color.withValues(alpha: 0.1),
        borderRadius: RindeRadius.brX2,
        child: onTap == null
            ? content
            : InkWell(onTap: onTap, borderRadius: RindeRadius.brX2, child: content),
      ),
    );
  }
}

/// La recarga falló y se ve lo último que llegó. Va arriba, antes de las cifras: así nadie decide con una
/// plata vieja creyendo que es la de hoy.
class StaleNotice extends ConsumerWidget {
  const StaleNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(bottom: RindeSpace.s3),
    child: RindeBanner(
      message: ref.watch(trProvider)('Lo que ves puede estar desactualizado: es lo último que llegó.'),
      tone: RindeBannerTone.info,
    ),
  );
}
