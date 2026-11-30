import 'package:material_ui/material_ui.dart';

import '../tokens/rinde_colors.dart';
import '../tokens/rinde_layout.dart';
import '../tokens/rinde_typography.dart';
import 'rinde_icon.dart';

/// Una fecha en una caja de campo, como los demás campos del formulario (el `<input type="date">`
/// de la web): la fecha escrita y el calendario a la derecha. Tocarla abre el calendario del teléfono.
class RindeDateBox extends StatelessWidget {
  const RindeDateBox({
    super.key,
    required this.text,
    required this.semanticLabel,
    required this.onTap,
    this.icon = RindeIcons.calendarRange,
  });

  /// La fecha que se ve («23 nov»); «—» si no hay.
  final String text;

  /// El reloj para una hora (`<input type="time">`).
  final RindeIcons icon;

  /// Lo que oye el lector antes de la fecha (el nombre del campo).
  final String semanticLabel;

  /// null: apagada (mientras se guarda).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticLabel,
      value: text,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: RindeRadius.brXl,
        child: InputDecorator(
          decoration: InputDecoration(
            enabled: onTap != null,
            constraints: const BoxConstraints(minHeight: RindeSize.field),
            contentPadding: const EdgeInsetsDirectional.fromSTEB(RindeSpace.s4, 14, RindeSpace.s2, 14),
            // Center con factor 1: el ícono queda de 18 y no lo estira la caja del sufijo.
            suffixIcon: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: RindeIcon(icon, size: 18, color: p.inkMuted),
            ),
            suffixIconConstraints: const BoxConstraints(minWidth: RindeSize.tapTarget),
          ),
          child: Text(text, style: RindeType.body.tabular.copyWith(color: p.ink)),
        ),
      ),
    );
  }
}
