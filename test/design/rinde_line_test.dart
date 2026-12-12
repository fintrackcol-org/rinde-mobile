import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_colors.dart';
import 'package:rinde_mobile/design/tokens/rinde_layout.dart';
import 'package:rinde_mobile/design/widgets/rinde_line.dart';

/// Contraste WCAG de un color (quizá translúcido) sobre un fondo opaco.
double _contrast(Color fg, Color bg) {
  final a = Color.alphaBlend(fg, bg).computeLuminance();
  final b = bg.computeLuminance();
  return (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
}

Future<void> _pump(WidgetTester tester, Widget line, {bool reduce = false}) => tester.pumpWidget(
  MaterialApp(
    theme: RindeTheme.light,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduce),
      child: Center(child: SizedBox(width: 200, child: line)),
    ),
  ),
);

/// Los Container de la línea: riel, relleno y, si la hay, la moneda.
List<Size> _parts(WidgetTester tester) => tester
    .widgetList(find.descendant(of: find.byType(RindeLine), matching: find.byType(Container)))
    .map((w) => tester.getSize(find.byWidget(w)))
    .toList();

void main() {
  testWidgets('por defecto: riel, relleno y la moneda verde de la punta', (tester) async {
    await _pump(tester, const RindeLine(value: 0.5), reduce: true);
    expect(tester.getSize(find.byType(RindeLine)).height, 10);
    expect(_parts(tester), [const Size(200, 6), const Size(100, 6), const Size(10, 10)]);
  });

  testWidgets('como barra de avance: sin moneda, del alto pedido y con su color', (tester) async {
    await _pump(tester, const RindeLine(value: 0.25, height: 4, color: Color(0xFF00FF00), showCoin: false));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(RindeLine)).height, 4);
    expect(_parts(tester), [const Size(200, 4), const Size(50, 4)]);
    final fill = tester.widgetList<Container>(
      find.descendant(of: find.byType(RindeLine), matching: find.byType(Container)),
    );
    expect((fill.last.decoration! as BoxDecoration).color, const Color(0xFF00FF00));
  });

  testWidgets('pasado el 100 % queda llena', (tester) async {
    await _pump(tester, const RindeLine(value: 1.4, showCoin: false), reduce: true);
    expect(_parts(tester).last.width, 200);
  });

  testWidgets('anima el cambio en RindeMotion.state; con movimiento reducido salta directo', (tester) async {
    await _pump(tester, const RindeLine(value: 0, showCoin: false));
    await _pump(tester, const RindeLine(value: 1, showCoin: false));
    await tester.pump(RindeMotion.state ~/ 4);
    expect(_parts(tester).last.width, inExclusiveRange(0, 200));
    await tester.pump(RindeMotion.state);
    expect(_parts(tester).last.width, 200);

    await _pump(tester, const RindeLine(value: 0, showCoin: false), reduce: true);
    await tester.pump();
    expect(_parts(tester).last.width, 0);
  });

  test('duraciones: entradas de 320 ms y cambios de estado de 200 ms', () {
    expect(RindeMotion.rise, const Duration(milliseconds: 320));
    expect(RindeMotion.fadeUp, const Duration(milliseconds: 320));
    expect(RindeMotion.state, const Duration(milliseconds: 200));
  });

  for (final (name, p) in [('claro', RindePalette.light), ('oscuro', RindePalette.dark)]) {
    test('tema $name: inkMuted e inkSoft se leen (4,5:1) sobre fondo, tarjeta y caja gris', () {
      for (final bg in [
        p.canvas,
        Color.alphaBlend(p.surface, p.canvas),
        Color.alphaBlend(p.surfaceMuted, p.canvas),
      ]) {
        expect(_contrast(p.inkMuted, bg), greaterThanOrEqualTo(4.5));
        expect(_contrast(p.inkSoft, bg), greaterThan(_contrast(p.inkMuted, bg)));
      }
      expect(p.inkSoft, p.ink.withValues(alpha: 0.7));
    });
  }

  test('en claro inkSubtle no llega a 4,5:1: por eso no va en textos', () {
    expect(_contrast(RindePalette.light.inkSubtle, RindePalette.light.surface), lessThan(4.5));
  });
}
