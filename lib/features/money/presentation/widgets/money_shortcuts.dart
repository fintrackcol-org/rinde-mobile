import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_art.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../home/presentation/widgets/home_tap.dart';

/// Una cuadrícula de accesos (common/ShortcutGrid.jsx): los grupos de Planear y «En grupo» de Metas.
class ShortcutGrid extends StatelessWidget {
  const ShortcutGrid({
    super.key,
    required this.title,
    required this.items,
    this.art = const {},
    this.stretchLone = false,
  });

  final String title;

  /// (ruta, nombre, para qué sirve, ícono), en el orden de la web.
  final List<(String, String, String, RindeIcons)> items;

  /// El dibujo de cada destino, por su ruta; el que no tenga sigue con su ícono de trazo.
  final Map<String, RindeArt> art;

  /// true: si hay uno solo, ocupa todo el ancho (en Metas, «En grupo» sin Negocios no queda a medias).
  final bool stretchLone;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Siempre dos columnas, como la web (lo pidió David al verla en su teléfono con la letra grande).
        // Para que ninguna palabra se parta («Presupuesto/s»), el nombre y la descripción se achican lo
        // justo cuando la palabra más larga no cabe en media fila. La celda pierde 10 y su relleno.
        final columns = stretchLone && items.length == 1 ? 1 : 2;
        final cell = (constraints.maxWidth - 10) / 2 - (RindeSpace.s4 + 28);
        // La escala final de cada texto, LINEAL: Android 14+ agranda la letra sin proporción (lo pequeño
        // crece más), así que se mide y se dibuja con el mismo factor que tendría ese tamaño.
        double fit(TextStyle style, Iterable<String> texts) {
          final size = DefaultTextStyle.of(context).style.merge(style).fontSize ?? 14;
          final factor = MediaQuery.textScalerOf(context).scale(size) / size;
          final widest = _widestWord(context, style, texts, factor);
          return widest > cell ? factor * cell / widest : factor;
        }

        final labelFit = fit(_labelStyle, [for (final i in items) i.$2]);
        final hintFit = fit(RindeType.meta, [for (final i in items) i.$3]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeSectionTitle(title),
            const SizedBox(height: RindeSpace.s3),
            for (var i = 0; i < items.length; i += columns) ...[
              if (i > 0) const SizedBox(height: 10),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + columns; j++) ...[
                      if (j > i) const SizedBox(width: 10),
                      Expanded(
                        child: j < items.length
                            ? _Shortcut(
                                item: items[j],
                                art: art[items[j].$1],
                                labelFit: labelFit,
                                hintFit: hintFit,
                              )
                            : const SizedBox(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

final _labelStyle = RindeType.control.w(FontWeight.w600);

/// Ancho de la palabra más larga de [labels], con la letra y el tamaño que eligió la persona.
double _widestWord(BuildContext context, TextStyle base, Iterable<String> labels, double factor) {
  final style = DefaultTextStyle.of(context).style.merge(base);
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: TextScaler.linear(factor),
  );
  var widest = 0.0;
  for (final word in labels.expand((label) => label.split(' '))) {
    painter
      ..text = TextSpan(text: word, style: style)
      ..layout();
    widest = math.max(widest, painter.width);
  }
  painter.dispose();
  return widest;
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.item, required this.art, required this.labelFit, required this.hintFit});

  final RindeArt? art;

  final (String route, String label, String hint, RindeIcons icon) item;

  /// La escala lineal de cada texto: la de la persona, achicada lo justo para que la palabra más larga
  /// quepa entera.
  final double labelFit;
  final double hintFit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (route, label, hint, icon) = item;
    return HomeTap(
      onTap: () => context.push(route),
      child: HomeSurface(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 104),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  RindeSpace.s4,
                  RindeSpace.s4,
                  28,
                  RindeSpace.s4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (art case final art?)
                      RindeArtImage(art, size: 44)
                    else
                      RindeIcon(icon, color: p.brand),
                    const SizedBox(height: RindeSpace.s2),
                    Text(
                      label,
                      style: _labelStyle.copyWith(color: p.ink),
                      textScaler: TextScaler.linear(labelFit),
                    ),
                    const SizedBox(height: RindeSpace.s1),
                    Text(
                      hint,
                      style: RindeType.meta.copyWith(color: p.inkMuted),
                      textScaler: TextScaler.linear(hintFit),
                    ),
                  ],
                ),
              ),
              PositionedDirectional(
                top: RindeSpace.s4,
                end: RindeSpace.s3,
                child: RindeIcon(RindeIcons.chevronRight, size: 16, color: p.ink.withValues(alpha: 0.3)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
