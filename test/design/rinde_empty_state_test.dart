import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';
import 'package:rinde_mobile/design/widgets/rinde_icon.dart';

void main() {
  testWidgets('vacío: título, texto y una acción que se puede tocar', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: RindeTheme.dark,
        home: Scaffold(
          body: RindeEmptyState(
            icon: RindeIcons.inbox,
            title: 'No hay movimientos en noviembre.',
            message: 'Aquí verás lo que anotes.',
            action: RindeButton(
              label: 'Anotar un movimiento',
              variant: RindeButtonVariant.soft,
              onPressed: () => taps++,
            ),
          ),
        ),
      ),
    );
    expect(find.text('No hay movimientos en noviembre.'), findsOneWidget);
    expect(find.text('Aquí verás lo que anotes.'), findsOneWidget);
    await tester.tap(find.text('Anotar un movimiento'));
    expect(taps, 1);
    expect(tester.getSize(find.byType(RindeButton)).height, greaterThanOrEqualTo(48));
  });

  testWidgets('en 320 de ancho con letra al doble no se desborda', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: RindeTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(size: Size(320, 800), textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: RindeEmptyState(
                icon: RindeIcons.bell,
                title: 'No tienes notificaciones',
                message: 'Aquí verás tus pagos, tarjetas y presupuestos.',
                action: RindeButton(
                  label: 'Anotar un movimiento',
                  variant: RindeButtonVariant.soft,
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
