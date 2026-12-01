import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_sheet.dart';

/// Abre una hoja con [busy] (PopScope que no deja cerrar, como una hoja guardando).
Future<void> _open(WidgetTester tester, {bool busy = false}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: RindeTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showRindeSheet<void>(
                context: context,
                builder: (_) => PopScope(
                  canPop: !busy,
                  child: const SizedBox(
                    key: Key('contenido'),
                    height: 300,
                    child: Center(child: Text('CONTENIDO')),
                  ),
                ),
              ),
              child: const Text('ABRIR'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('ABRIR'));
  await tester.pumpAndSettle();
  expect(find.text('CONTENIDO'), findsOneWidget);
}

Finder get _handle =>
    find.descendant(of: find.byType(RindeSheetFrame), matching: find.byType(GestureDetector)).first;

void main() {
  testWidgets('la X «Cerrar» cierra la hoja', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('CONTENIDO'), findsNothing);
  });

  testWidgets('arrastrar la rayita hacia abajo la cierra; un tirón corto la deja en su lugar', (
    tester,
  ) async {
    await _open(tester);
    await tester.timedDrag(_handle, const Offset(0, 40), const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('CONTENIDO'), findsOneWidget);
    await tester.drag(_handle, const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(find.text('CONTENIDO'), findsNothing);
  });

  testWidgets('con la barra del sistema abajo (48), el fondo llega al borde y el contenido queda encima', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    await _open(tester);
    expect(tester.getRect(find.byType(RindeSheetFrame)).bottom, 568);
    expect(tester.getRect(find.byKey(const Key('contenido'))).bottom, 568 - 48);
  });

  testWidgets('mientras guarda (PopScope) ni la X ni el arrastre la cierran', (tester) async {
    await _open(tester, busy: true);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('CONTENIDO'), findsOneWidget);
    await tester.drag(_handle, const Offset(0, 200));
    await tester.pumpAndSettle();
    expect(find.text('CONTENIDO'), findsOneWidget);
  });
}
