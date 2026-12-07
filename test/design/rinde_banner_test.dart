import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_colors.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';
import 'package:rinde_mobile/design/widgets/rinde_icon.dart';

/// Contraste WCAG entre dos colores opacos.
double _contrast(Color a, Color b) {
  final (hi, lo) = a.computeLuminance() > b.computeLuminance() ? (a, b) : (b, a);
  return (hi.computeLuminance() + 0.05) / (lo.computeLuminance() + 0.05);
}

void main() {
  for (final (name, theme, palette) in [
    ('claro', RindeTheme.light, RindePalette.light),
    ('oscuro', RindeTheme.dark, RindePalette.dark),
  ]) {
    testWidgets('tema $name: el tono de confirmación lleva chulo violeta y texto que se lee', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            backgroundColor: palette.canvas,
            body: const Column(
              children: [
                RindeBanner(message: 'Cambios guardados.', tone: RindeBannerTone.confirm),
                RindeBanner(message: 'Una pista.', tone: RindeBannerTone.info),
              ],
            ),
          ),
        ),
      );
      final confirm = find.widgetWithText(RindeBanner, 'Cambios guardados.');
      final icon = tester.widget<RindeIcon>(find.descendant(of: confirm, matching: find.byType(RindeIcon)));
      expect(icon.icon, RindeIcons.circleCheck);
      expect(icon.color, palette.brand);
      // La pista violeta no lleva chulo: así no se confunde con algo guardado.
      expect(
        find.descendant(of: find.widgetWithText(RindeBanner, 'Una pista.'), matching: find.byType(RindeIcon)),
        findsNothing,
      );

      final text = tester.widget<Text>(find.text('Cambios guardados.'));
      expect(text.style?.color, palette.ink);
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: confirm, matching: find.byType(DecoratedBox)).first,
      );
      final background = Color.alphaBlend((box.decoration as BoxDecoration).color!, palette.canvas);
      expect(background, isNot(palette.canvas));
      expect(_contrast(palette.ink, background), greaterThanOrEqualTo(4.5));
      expect(_contrast(palette.brand, background), greaterThanOrEqualTo(3), reason: 'el chulo es un ícono');

      // El lector oye el texto, no el ícono, y lo anuncia al aparecer.
      final semantics = tester.getSemantics(
        find.descendant(of: confirm, matching: find.byType(Semantics)).first,
      );
      expect(semantics.label, contains('Cambios guardados.'));
      expect(semantics.flagsCollection.isLiveRegion, isTrue);
    });
  }
}
