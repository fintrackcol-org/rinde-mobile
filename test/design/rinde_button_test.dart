import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';

Future<void> _pump(WidgetTester tester, RindeButton button) => tester.pumpWidget(
  MaterialApp(
    theme: RindeTheme.light,
    home: Scaffold(
      body: Column(mainAxisAlignment: MainAxisAlignment.center, children: [button]),
    ),
  ),
);

void main() {
  for (final size in [RindeButtonSize.sm, RindeButtonSize.md]) {
    testWidgets('${size.name}: se ve de ${size.height.toInt()}, pero el toque responde en 48 dp', (
      tester,
    ) async {
      var taps = 0;
      await _pump(tester, RindeButton(label: 'Agregar', size: size, expand: false, onPressed: () => taps++));
      final visual = tester.getRect(
        find.descendant(of: find.byType(RindeButton), matching: find.byType(Material)),
      );
      // El dibujo no crece (con la letra de pruebas el texto lo empuja un punto); el área de toque, sí.
      expect(visual.height, lessThan(size.height + 2));
      expect(tester.getSize(find.byType(RindeButton)).height, greaterThanOrEqualTo(48));

      // Arriba y abajo del dibujo, dentro de los 48: también lo activa.
      await tester.tapAt(Offset(visual.center.dx, visual.top - 1));
      await tester.tapAt(Offset(visual.center.dx, visual.bottom + 1));
      expect(taps, 2);
      // Fuera de los 48: no.
      await tester.tapAt(Offset(visual.center.dx, visual.center.dy - 25));
      expect(taps, 2);
    });
  }

  testWidgets('cargando: ni el botón ni su margen responden', (tester) async {
    var taps = 0;
    await _pump(
      tester,
      RindeButton(label: 'Agregar', size: RindeButtonSize.md, loading: true, onPressed: () => taps++),
    );
    final visual = tester.getRect(
      find.descendant(of: find.byType(RindeButton), matching: find.byType(Material)),
    );
    await tester.tapAt(visual.center);
    await tester.tapAt(Offset(visual.center.dx, visual.top - 1));
    await tester.pump();
    expect(taps, 0);
  });
}
