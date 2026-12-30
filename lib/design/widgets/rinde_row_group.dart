import 'package:material_ui/material_ui.dart';

import '../tokens/rinde_colors.dart';
import '../tokens/rinde_layout.dart';
import '../tokens/rinde_typography.dart';
import 'rinde_icon.dart';

/// Grupo de filas en una tarjeta, con su nombre arriba (RowGroup de la web): Yo y Planear.
class RindeRowGroup extends StatelessWidget {
  const RindeRowGroup({super.key, required this.label, required this.children});
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(RindeSpace.s1, 0, RindeSpace.s1, RindeSpace.s2),
          child: Semantics(
            header: true,
            child: Text(label, style: RindeType.label.copyWith(color: p.inkMuted)),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: RindeRadius.brX2,
            border: Border.all(color: p.line),
          ),
          // Material propio y transparente: el tono al tocar se pinta encima de la tarjeta, no debajo.
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
                  children[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Fila: ícono, texto (y, si hay, para qué sirve debajo), algo a la derecha (estado o valor) y la flecha.
class RindeLinkRow extends StatelessWidget {
  const RindeLinkRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.detail,
    this.end,
  });
  final RindeIcons icon;
  final String label;
  final String? detail;
  final VoidCallback onTap;
  final Widget? end;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final name = Text(label, style: RindeType.control.copyWith(color: p.ink));
    // Un solo nodo «botón» con la etiqueta y el detalle, como las tarjetas de ShortcutGrid (HomeTap).
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: detail == null ? 0 : RindeSpace.s2),
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    RindeIcon(icon, color: p.ink.withValues(alpha: 0.7)),
                    const SizedBox(width: RindeSpace.s3),
                    Expanded(
                      child: detail == null
                          ? name
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                name,
                                Text(detail!, style: RindeType.meta.copyWith(color: p.inkMuted)),
                              ],
                            ),
                    ),
                    if (end case final end?) ...[
                      const SizedBox(width: RindeSpace.s2),
                      // Ocupa lo suyo, máximo la mitad de lo que dejan los íconos: la flecha queda al borde.
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: (constraints.maxWidth - 72) / 2),
                        child: end,
                      ),
                    ],
                    const SizedBox(width: RindeSpace.s2),
                    RindeIcon(RindeIcons.chevronRight, size: 18, color: p.ink.withValues(alpha: 0.4)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
