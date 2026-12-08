import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_colors.dart';
import 'package:rinde_mobile/design/widgets/rinde_segmented.dart';

void main() {
  // DS-01: la elegida no puede depender solo del tono (la pieza quedaba en 1,02:1 en oscuro).
  for (final (name, theme) in [('claro', RindeTheme.light), ('oscuro', RindeTheme.dark)]) {
    testWidgets('la opción elegida va en letra gruesa y con borde, tema $name', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: RindeSegmented<bool>(
              semanticLabel: 'Tipo',
              options: const {false: 'Gasto', true: 'Ingreso'},
              value: false,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      FontWeight? weight(String label) => tester.widget<Text>(find.text(label)).style?.fontWeight;
      expect(weight('Gasto'), FontWeight.w600);
      expect(weight('Ingreso'), isNot(FontWeight.w600));
      final bordered = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.border != null)
          .toList();
      expect(bordered, hasLength(1), reason: 'solo la pieza elegida lleva borde');
      final palette = tester.element(find.text('Gasto')).palette;
      expect((bordered.single.border! as Border).top.color, palette.brand);
    });
  }

  testWidgets('se mide con la letra de la elegida: no salta de fila a apilado al cambiar de opción', (
    tester,
  ) async {
    Future<bool> stacked(bool value) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: RindeTheme.light,
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 230,
                child: RindeSegmented<bool>(
                  semanticLabel: 'Tipo',
                  options: const {false: 'Personales (12)', true: 'Grupales (3)'},
                  value: value,
                  onChanged: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      return find.byType(Column).evaluate().isNotEmpty;
    }

    expect(await stacked(false), await stacked(true));
  });
}
