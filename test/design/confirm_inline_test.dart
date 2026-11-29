import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/confirm_inline.dart';

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: RindeTheme.light,
    home: Scaffold(body: child),
  ),
);

ConfirmInline _confirm({
  bool startConfirming = false,
  VoidCallback? onCancel,
  Future<void> Function()? onConfirm,
}) => ConfirmInline(
  label: 'Eliminar Mascotas',
  question: '¿Eliminar «Mascotas»?',
  confirmLabel: 'Sí, eliminar',
  cancelLabel: 'No',
  startConfirming: startConfirming,
  onCancel: onCancel,
  onConfirm: onConfirm ?? () async {},
  errorText: (_) => 'falló',
);

void main() {
  testWidgets('abierta desde afuera: arranca preguntando y «No» avisa a quien la abrió', (tester) async {
    var cancelled = false;
    await _pump(tester, _confirm(startConfirming: true, onCancel: () => cancelled = true));
    expect(find.text('¿Eliminar «Mascotas»?'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(cancelled, isTrue);
  });

  testWidgets('sin onCancel, «No» vuelve al botón inicial', (tester) async {
    await _pump(tester, _confirm(startConfirming: true));
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(find.text('Eliminar Mascotas'), findsOneWidget);
  });
}
