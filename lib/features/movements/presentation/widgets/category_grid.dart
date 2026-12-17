import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_art.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../account/presentation/widgets/categories_sheet.dart' show showNewCategorySheet;
import '../../domain/movement.dart';
import 'category_icon.dart';

/// Categorías en cuadros de a tres con su ícono (CategoryPicker.jsx sin `chips`): la hoja de
/// presupuesto y «Confirmar pago». [allowAuto]: primero «Sugerir con IA» (valor null).
/// [createType] (`gasto` o `ingreso`): al final «Nueva», que crea una propia y la deja elegida.
class CategoryGrid extends ConsumerWidget {
  const CategoryGrid({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.allowAuto = false,
    this.createType,
    this.enabled = true,
    this.hasError = false,
    this.autoLabel,
  });

  final List<CategoryOption> options;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowAuto;
  final String? createType;
  final bool enabled;
  final bool hasError;

  /// El nombre de la opción de la IA donde ya tiene otro (Anotar: «Que la elija la IA»).
  final String? autoLabel;

  static const _columns = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;

    Widget tile({
      required String label,
      required Widget icon,
      required bool selected,
      VoidCallback? onTap,
      bool dashed = false,
      Color? fill,
    }) => Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Material(
          color: fill ?? (selected ? p.brandSoft.withValues(alpha: 0.6) : p.surface),
          shape: RoundedRectangleBorder(
            borderRadius: RindeRadius.brXl,
            side: BorderSide(
              color: selected
                  ? p.brand
                  : hasError
                  ? p.negative.withValues(alpha: 0.5)
                  : fill != null
                  ? Colors.transparent
                  : p.ink.withValues(alpha: dashed ? 0.25 : 0.1),
              width: selected ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 84),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 6,
                  children: [
                    // El chulo además del borde: la elegida no depende solo del color.
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        icon,
                        if (selected)
                          PositionedDirectional(
                            top: -6,
                            end: -18,
                            child: Container(
                              width: 18,
                              height: 18,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: p.brand, shape: BoxShape.circle),
                              child: RindeIcon(RindeIcons.check, size: 12, color: p.surface),
                            ),
                          ),
                      ],
                    ),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: RindeType.caption
                          .w(FontWeight.w500)
                          .copyWith(color: selected ? p.ink : p.ink.withValues(alpha: 0.85), height: 1.25),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final tiles = <Widget>[
      if (allowAuto)
        tile(
          label: autoLabel ?? t('Sugerir con IA'),
          selected: value == null,
          onTap: () => onChanged(null),
          icon: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.brandSoft, borderRadius: BorderRadius.circular(8)),
            child: RindeIcon(RindeIcons.sparkles, size: 18, color: p.brand),
          ),
        ),
      for (final c in options)
        tile(
          label: c.custom ? c.name : t(c.name),
          selected: c.key == value,
          onTap: () => onChanged(c.key),
          // Con dibujo, el cuadro entero toma el fondo de la categoría; sin él, el cuadro pequeño.
          fill: switch (categoryLook(c)) {
            (art: _?, icon: _, colorKey: final color?) => categoryTileColor(context, color),
            _ => null,
          },
          icon: switch (categoryLook(c)) {
            (art: final art?, icon: _, colorKey: _?) => RindeArtImage(art, size: 40),
            final look => CategoryBadge(icon: look.icon, colorKey: look.colorKey, size: 36),
          },
        ),
      if (createType case final type? when options.isNotEmpty)
        tile(
          label: t('Nueva'),
          selected: false,
          dashed: true,
          onTap: () async {
            final key = await showNewCategorySheet(context, type: type);
            if (key != null) onChanged(key);
          },
          icon: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: p.wash, borderRadius: BorderRadius.circular(8)),
            child: RindeIcon(RindeIcons.plus, size: 18, color: p.ink.withValues(alpha: 0.7)),
          ),
        ),
    ];

    // De a tres, cada fila del alto del cuadro más alto (grid-cols-3 de la web).
    return Column(
      spacing: RindeSpace.s2,
      children: [
        for (var i = 0; i < tiles.length; i += _columns)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: RindeSpace.s2,
              children: [
                for (var j = i; j < i + _columns; j++)
                  Expanded(child: j < tiles.length ? tiles[j] : const SizedBox()),
              ],
            ),
          ),
      ],
    );
  }
}
