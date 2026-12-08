import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_skeleton.dart';

Future<void> _pump(WidgetTester tester, {bool reduceMotion = false}) => tester.pumpWidget(
  ProviderScope(
    child: MaterialApp(
      theme: RindeTheme.light,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: const Scaffold(body: Column(children: [RindeSkeletonList(rows: 4)])),
      ),
    ),
  ),
);

void main() {
  testWidgets('la lista que carga mide como la real y se anuncia una sola vez «Cargando…»', (tester) async {
    await _pump(tester);
    expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
    expect(find.byType(RindeSkeleton), findsNWidgets(8));
    expect(tester.getSize(find.byType(RindeSkeletonList)).height, 4 * 56);
  });

  testWidgets('con movimiento reducido el esqueleto queda quieto', (tester) async {
    await _pump(tester, reduceMotion: true);
    // Si siguiera latiendo, pumpAndSettle no terminaría nunca.
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
