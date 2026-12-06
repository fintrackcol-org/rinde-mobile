import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_colors.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';

void main() {
  for (final (name, theme, palette) in [
    ('claro', RindeTheme.light, RindePalette.light),
    ('oscuro', RindeTheme.dark, RindePalette.dark),
  ]) {
    testWidgets('tema $name: el aviso breve sale abajo con los colores del tema, vibra suave y se va solo', (
      tester,
    ) async {
      final haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    onPressed: () => showRindeNotice(context, 'Pago fijo borrado.'),
                    child: const Text('uno'),
                  ),
                  TextButton(
                    onPressed: () => showRindeNotice(context, 'Tarjeta eliminada.'),
                    child: const Text('dos'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('uno'));
      await tester.pumpAndSettle();
      expect(find.text('Pago fijo borrado.'), findsOneWidget);
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.behavior, SnackBarBehavior.floating);
      expect(bar.backgroundColor, palette.ink);
      expect(tester.widget<Text>(find.text('Pago fijo borrado.')).style?.color, palette.canvas);
      // Encima de la barra de pestañas: la tarjeta visible deja libres los 96 px de abajo.
      final card = tester.getRect(
        find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first,
      );
      expect(
        tester.view.physicalSize.height / tester.view.devicePixelRatio - card.bottom,
        greaterThanOrEqualTo(noticeBottom),
      );
      expect(haptics, ['HapticFeedbackType.selectionClick']);

      // Uno nuevo reemplaza al que estaba: no se apilan.
      await tester.tap(find.text('dos'));
      await tester.pumpAndSettle();
      expect(find.text('Pago fijo borrado.'), findsNothing);
      expect(find.text('Tarjeta eliminada.'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  testWidgets('sin ScaffoldMessenger no falla ni vibra', (tester) async {
    final haptics = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    late BuildContext ctx;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox();
          },
        ),
      ),
    );
    showRindeNotice(ctx, 'Nada');
    expect(tester.takeException(), isNull);
    expect(haptics, isEmpty);
  });
}
