import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/notifications/presentation/push_offer_sheet.dart';

void main() {
  /// Un Inicio mínimo con un botón que abre [open]; Anotar es otra pantalla.
  Future<void> pump(
    WidgetTester tester,
    Future<void> Function(BuildContext) open, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: Routes.app,
      routes: [
        GoRoute(
          path: Routes.app,
          builder: (context, _) => Scaffold(
            body: Builder(
              builder: (context) => TextButton(onPressed: () => open(context), child: const Text('ABRIR')),
            ),
          ),
        ),
        GoRoute(
          path: Routes.record,
          builder: (_, state) => Scaffold(body: Text('ANOTAR ${state.uri}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: router,
          theme: RindeTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.tap(find.text('ABRIR'));
    await tester.pumpAndSettle();
  }

  testWidgets('la invitación dice las dos horas; «Sí, avísame» da true y «Ahora no» false', (tester) async {
    final answers = <bool?>[];
    await pump(tester, (context) async => answers.add(await showPushOffer(context)));
    expect(find.text('¿Te aviso para que no se te olvide anotar?'), findsOneWidget);
    expect(find.textContaining('a las 2:45 PM y a las 8:45 PM'), findsOneWidget);

    await tester.ensureVisible(find.text('Sí, avísame'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, avísame'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ABRIR'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ahora no'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(answers, [true, false]);
  });

  testWidgets('la confirmación lleva a Anotar gasto', (tester) async {
    await pump(tester, (context) => showPushConfirmed(context, ['14:45', '20:45']));
    expect(find.text('¡Trato hecho! 🤝'), findsOneWidget);
    expect(
      find.text('Te escribo todos los días a las 2:45 PM y 8:45 PM. ¿Anotamos lo de hoy?'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Anotar ahora'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anotar ahora'));
    await tester.pumpAndSettle();
    expect(find.text('ANOTAR ${Routes.recordExpense}'), findsOneWidget);
  });

  testWidgets('a 320 de ancho y letra al doble nada se desborda', (tester) async {
    await pump(tester, (context) => showPushOffer(context), textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a 320 de ancho y letra al 130 % la invitación y la confirmación no se desbordan', (
    tester,
  ) async {
    await pump(tester, (context) => showPushOffer(context), textScale: 1.3);
    expect(tester.takeException(), isNull);
    await pump(tester, (context) => showPushConfirmed(context, ['14:45', '20:45']), textScale: 1.3);
    expect(find.text('¡Trato hecho! 🤝'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
