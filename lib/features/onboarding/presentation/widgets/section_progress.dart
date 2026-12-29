import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';

/// Encabezado de la bienvenida sin cuenta: la sección («Tu objetivo», «Tu situación» o «Tu plan»), «n de 3»
/// y una barra de 3 tramos con los primeros [done] llenos.
class SectionProgress extends StatelessWidget {
  const SectionProgress({super.key, required this.title, required this.count, required this.done});

  final String title;
  final String count;
  final int done;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: '$title. $count',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: RindeType.small.copyWith(color: p.ink)),
              ),
              const SizedBox(width: RindeSpace.s2),
              Text(count, style: RindeType.small.copyWith(color: p.inkMuted)),
            ],
          ),
          const SizedBox(height: RindeSpace.s1),
          Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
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
        ],
      ),
    );
  }
}
