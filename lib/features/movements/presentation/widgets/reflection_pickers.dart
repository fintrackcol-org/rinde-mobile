import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_icon.dart';

/// Las 4 caras de «¿Cómo te sentiste?» (reflection.js de la web), de la mejor a la peor. Las claves
/// son las de la API (`emotion`). Los textos hablan del gasto, no juzgan a la persona: las claves
/// viejas se conservan (CHECK de la base), solo cambia lo que se lee.
const kEmotions = [
  ('valio_la_pena', 'Valió la pena', RindeIcons.laugh),
  ('normal', 'Normal', RindeIcons.meh),
  ('no_lo_necesitaba', 'Pudo esperar', RindeIcons.annoyed),
  ('me_arrepiento', 'No me convenció', RindeIcons.frown),
];

/// Los 4 grupos Kakeibo con su pista (claves de la API: `kakeibo`).
const kKakeibo = [
  ('necesidad', 'Necesidad', 'Lo que no puedes dejar: comida, arriendo, transporte.'),
  ('deseo', 'Deseo', 'Gustos y antojos: domicilios, ropa, salidas.'),
  ('cultura', 'Cultura', 'Lo que te hace crecer: libros, cursos, museos.'),
  ('imprevisto', 'Imprevisto', 'Lo que no estaba en los planes: un arreglo, una multa.'),
];

/// Tocar la opción elegida la quita (toggle de reflection.js).
String? toggleChoice(String? value, String key) => value == key ? null : key;

/// «¿Cómo te sentiste?»: 4 botones con cara (EmotionPicker de la web). [light]: sobre fondo violeta
/// (la pantalla de «Gasto guardado»).
class EmotionPicker extends ConsumerWidget {
  const EmotionPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.light = false,
  });

  final String? value;
  final ValueChanged<String?> onChanged;
  final bool enabled;
  final bool light;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return Row(
      spacing: RindeSpace.s2,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (key, label, icon) in kEmotions)
          Expanded(
            child: Builder(
              builder: (context) {
                final on = value == key;
                final (bg, fg) = light
                    ? (on
                          ? (RindeBrand.white, RindeBrand.violet)
                          : (RindeBrand.white.withValues(alpha: 0.15), RindeBrand.white))
                    : (on ? (p.brandSolid, RindeBrand.white) : (p.wash, p.ink.withValues(alpha: 0.8)));
                return Semantics(
                  button: true,
                  selected: on,
                  enabled: enabled,
                  child: Opacity(
                    opacity: enabled ? 1 : 0.6,
                    child: Material(
                      color: bg,
                      borderRadius: RindeRadius.brX2,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: enabled ? () => onChanged(toggleChoice(value, key)) : null,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 76),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: RindeSpace.s1,
                              vertical: RindeSpace.s2,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              spacing: 6,
                              children: [
                                RindeIcon(icon, size: 24, color: fg),
                                WholeWordsText(
                                  t(label),
                                  style: RindeType.caption
                                      .w(FontWeight.w500)
                                      .copyWith(color: fg, height: 1.2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// «¿Qué tipo de gasto fue?» en tarjetas de a dos, cada una con su pista (KakeiboPicker variant="cards").
class KakeiboCards extends ConsumerWidget {
  const KakeiboCards({super.key, required this.value, required this.onChanged, this.enabled = true});

  final String? value;
  final ValueChanged<String?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    Widget card(String key, String label, String hint) {
      final on = value == key;
      return Semantics(
        button: true,
        selected: on,
        enabled: enabled,
        child: Opacity(
          opacity: enabled ? 1 : 0.6,
          child: Material(
            color: on ? p.brandSoft : p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: RindeRadius.brX2,
              side: BorderSide(color: on ? p.brand : p.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? () => onChanged(toggleChoice(value, key)) : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 76),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        t(label),
                        style: RindeType.small.w(FontWeight.w600).copyWith(color: on ? p.brand : p.ink),
                      ),
                      Text(t(hint), style: RindeType.caption.copyWith(color: p.inkMuted, height: 1.33)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Dos por fila, cada fila del alto de la tarjeta más alta (grid-cols-2 de la web).
    return Column(
      spacing: RindeSpace.s2,
      children: [
        for (var i = 0; i < kKakeibo.length; i += 2)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: RindeSpace.s2,
              children: [
                for (final (key, label, hint) in kKakeibo.sublist(i, i + 2))
                  Expanded(child: card(key, label, hint)),
              ],
            ),
          ),
      ],
    );
  }
}

/// «¿Qué tipo de gasto fue?» en una fila de 4 (la que tenía el formulario de Anotar). [light]: sobre el
/// violeta de «Gasto guardado». Tocar el elegido lo quita.
class KakeiboChips extends ConsumerWidget {
  const KakeiboChips({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.light = false,
  });

  final String? value;
  final ValueChanged<String?> onChanged;
  final bool enabled;
  final bool light;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return Row(
      spacing: 6,
      children: [
        for (final (key, label, _) in kKakeibo)
          Expanded(
            child: Builder(
              builder: (context) {
                final on = value == key;
                final (bg, fg, side) = light
                    ? (on
                          ? (RindeBrand.white, RindeBrand.violet, BorderSide.none)
                          : (RindeBrand.white.withValues(alpha: 0.15), RindeBrand.white, BorderSide.none))
                    : (on
                          ? (p.brandSolid, RindeBrand.white, BorderSide.none)
                          : (p.surface, p.ink, BorderSide(color: p.line)));
                return Semantics(
                  button: true,
                  selected: on,
                  enabled: enabled,
                  child: Opacity(
                    opacity: enabled ? 1 : 0.6,
                    child: Material(
                      color: bg,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(RindeRadius.sm),
                        side: side,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: enabled ? () => onChanged(toggleChoice(value, key)) : null,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: RindeSize.tapTarget),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s1),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  t(label),
                                  style: RindeType.caption.w(FontWeight.w600).copyWith(color: fg),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Texto centrado que nunca parte una palabra: si la más larga no cabe en el ancho (los 4 botones de
/// «¿Cómo te sentiste?» en un teléfono de 360 dp), la letra se achica lo justo para que quepa entera.
class WholeWordsText extends StatelessWidget {
  const WholeWordsText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      var widest = 0.0;
      for (final word in text.split(' ')) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: style),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        if (painter.width > widest) widest = painter.width;
        painter.dispose();
      }
      final fits = !constraints.hasBoundedWidth || widest <= constraints.maxWidth;
      return Text(
        text,
        textAlign: TextAlign.center,
        style: fits
            ? style
            : style.copyWith(fontSize: (style.fontSize ?? 12) * constraints.maxWidth / widest),
      );
    },
  );
}
