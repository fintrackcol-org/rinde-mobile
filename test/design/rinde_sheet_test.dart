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
                // Se corre sobre el teclado como las hojas con campos (AccountSheet, CardSheet).
                builder: (context) => Padding(
                  padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
                  child: PopScope(
                    canPop: !busy,
                    child: const SizedBox(
                      key: Key('contenido'),
                      height: 300,
                      child: Center(child: Text('CONTENIDO')),
                    ),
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

/// Una hoja con formulario: [RindeSheetGuard] con lo escrito en [dirty] y [busy] mientras guarda.
Future<void> _openGuarded(WidgetTester tester, {required ValueGetter<bool> dirty, bool busy = false}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: RindeTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showRindeSheet<void>(
                context: context,
                builder: (context) => RindeSheetGuard(
                  busy: busy,
                  dirty: dirty,
                  child: const SizedBox(height: 300, child: Center(child: Text('CONTENIDO'))),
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
}

/// Toca el fondo oscuro, arriba de la hoja.
Future<void> _tapBarrier(WidgetTester tester) async {
  await tester.tapAt(const Offset(20, 20));
  await tester.pumpAndSettle();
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

  testWidgets('con el teclado abierto no queda el hueco de la barra del sistema encima del teclado', (
    tester,
  ) async {
    // Android con el teclado: padding 0, viewPadding sigue en 48. Con viewPadding quedarían 48 de hueco.
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding.zero;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.reset);
    await _open(tester);
    expect(tester.getRect(find.byKey(const Key('contenido'))).bottom, 568 - 300);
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

  group('con algo escrito (RindeSheetGuard)', () {
    testWidgets('sin nada escrito, tocar el fondo cierra sin preguntar', (tester) async {
      await _openGuarded(tester, dirty: () => false);
      await _tapBarrier(tester);
      expect(find.text('CONTENIDO'), findsNothing);
      expect(find.text('¿Salir sin guardar?'), findsNothing);
    });

    testWidgets('el fondo, la X, la rayita y atrás preguntan «¿Salir sin guardar?»', (tester) async {
      await _openGuarded(tester, dirty: () => true);
      final top = tester.getTopLeft(find.text('CONTENIDO')).dy;
      Future<void> asks(Future<void> Function() close) async {
        await close();
        await tester.pumpAndSettle();
        expect(find.text('¿Salir sin guardar?'), findsOneWidget);
        await tester.tap(find.text('Seguir editando'));
        await tester.pumpAndSettle();
        expect(find.text('¿Salir sin guardar?'), findsNothing);
        expect(find.text('CONTENIDO'), findsOneWidget);
      }

      await asks(() => _tapBarrier(tester));
      await asks(() => tester.tap(find.byTooltip('Cerrar')));
      await asks(() => tester.drag(_handle, const Offset(0, 200)));
      // Al seguir editando, la hoja arrastrada vuelve a su lugar.
      expect(tester.getTopLeft(find.text('CONTENIDO')).dy, top);
      await asks(() => tester.binding.handlePopRoute());
    });

    testWidgets('«Salir» cierra la hoja y pierde lo escrito', (tester) async {
      await _openGuarded(tester, dirty: () => true);
      await _tapBarrier(tester);
      await tester.tap(find.text('Salir'));
      await tester.pumpAndSettle();
      expect(find.text('CONTENIDO'), findsNothing);
      expect(find.text('ABRIR'), findsOneWidget);
    });

    testWidgets('lo escrito se mira al cerrar, no al dibujar', (tester) async {
      var typed = false;
      await _openGuarded(tester, dirty: () => typed);
      typed = true;
      await _tapBarrier(tester);
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    });

    testWidgets('mientras guarda no pregunta ni se cierra', (tester) async {
      await _openGuarded(tester, dirty: () => true, busy: true);
      await _tapBarrier(tester);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsNothing);
      expect(find.text('CONTENIDO'), findsOneWidget);
    });
  });
}
