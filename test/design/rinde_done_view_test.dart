import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_done_view.dart';
import 'package:rinde_mobile/design/widgets/rinde_icon.dart';

/// Las vibraciones que pidió la pantalla (HapticFeedback va por el canal de la plataforma).
List<Object?> _haptics(WidgetTester tester) {
  final calls = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments);
    return null;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}

Future<void> _pump(WidgetTester tester, {bool? haptic, bool pending = false, List<Widget> rows = const []}) =>
    tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: RindeTheme.light,
          home: RindeDoneView(
            title: 'Gasto guardado',
            pending: pending,
            haptic: haptic,
            rows: rows,
            primary: (label: 'Volver al inicio', onPressed: () {}),
          ),
        ),
      ),
    );

void main() {
  testWidgets('confirmado: el chulo y una sola vibración corta', (tester) async {
    final haptics = _haptics(tester);
    await _pump(tester, haptic: true);
    await _pump(tester, haptic: true);
    await tester.pumpAndSettle();
    expect(haptics, ['HapticFeedbackType.lightImpact']);
    expect(find.byWidgetPredicate((w) => w is RindeIcon && w.icon == RindeIcons.checkBold), findsOneWidget);
  });

  testWidgets('sin saber aún si vibra, espera; decide una sola vez', (tester) async {
    final haptics = _haptics(tester);
    await _pump(tester);
    expect(haptics, isEmpty);
    await _pump(tester, haptic: true);
    expect(haptics, hasLength(1));
    await _pump(tester, haptic: false);
    await _pump(tester, haptic: true);
    expect(haptics, hasLength(1));
  });

  testWidgets('con alerta (haptic: false) no vibra, aunque después cambie', (tester) async {
    final haptics = _haptics(tester);
    await _pump(tester, haptic: false);
    await _pump(tester, haptic: true);
    expect(haptics, isEmpty);
  });

  testWidgets('guardado en el celular: reloj en vez del chulo y sin vibrar', (tester) async {
    final haptics = _haptics(tester);
    await _pump(tester, haptic: true, pending: true);
    expect(haptics, isEmpty);
    expect(find.byWidgetPredicate((w) => w is RindeIcon && w.icon == RindeIcons.clock), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is RindeIcon && w.icon == RindeIcons.checkBold), findsNothing);
  });

  testWidgets('una cifra que aún no llega se anuncia como «Cargando…», sin valor', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      haptic: true,
      rows: const [
        RindeDoneRow(label: 'Tu saldo ahora'),
        RindeDoneRow(label: 'Categoría', value: Text('Comida')),
      ],
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
    expect(find.text('Comida'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('con movimiento reducido aparece de una vez', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: RindeTheme.light,
            home: RindeDoneView(
              title: 'Gasto guardado',
              haptic: true,
              primary: (label: 'Volver al inicio', onPressed: () {}),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
  });
}
