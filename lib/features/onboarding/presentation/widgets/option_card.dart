import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_icon.dart';

/// Una opción grande de la bienvenida (P02A, P02B, P06A, P06B): ícono, título y una línea de ayuda.
class OptionCard extends StatelessWidget {
  const OptionCard({
    super.key,
    this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.selected,
    this.single = false,
  });

  final RindeIcons? icon;
  final String title;
  final String? subtitle;

  /// null = es un botón; si no, una casilla marcada o sin marcar.
  final bool? selected;

  /// Solo se puede marcar una del grupo (se lee como botón de opción).
  final bool single;

  /// null = apagada.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final on = selected ?? false;
    return Semantics(
      button: selected == null,
      checked: selected,
      inMutuallyExclusiveGroup: single ? true : null,
      enabled: onTap != null,
      label: [title, ?subtitle].join('. '),
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Material(
          color: on ? p.brandSoft : p.surface,
          shape: RoundedRectangleBorder(
            borderRadius: RindeRadius.brX2,
            side: BorderSide(color: on ? p.brand : p.line, width: on ? 2 : 1),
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
                    if (icon case final icon?) ...[
                      RindeIcon(icon, size: 22, color: p.brand),
                      const SizedBox(width: RindeSpace.s3),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: RindeType.bodyMedium.copyWith(color: p.ink)),
                          if (subtitle case final subtitle?)
                            Text(subtitle, style: RindeType.small.copyWith(color: p.inkMuted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: RindeSpace.s2),
                    if (selected == null)
                      RindeIcon(RindeIcons.plus, size: 20, color: p.inkMuted)
                    else if (on)
                      RindeIcon(RindeIcons.circleCheck, size: 20, color: p.brand),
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
