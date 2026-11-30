import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/features/movements/presentation/widgets/reflection_pickers.dart';

void main() {
  testWidgets('si la palabra más larga no cabe, la letra se achica para que entre entera', (tester) async {
    Future<double> sizeAt(double width) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: width,
              child: const WholeWordsText('No lo necesitaba', style: TextStyle(fontSize: 12)),
            ),
          ),
        ),
      );
      return tester.widget<Text>(find.text('No lo necesitaba')).style!.fontSize!;
    }

    expect(await sizeAt(200), 12, reason: 'con espacio, igual');
    final small = await sizeAt(50);
    expect(small, lessThan(12));
    // Con esa letra, «necesitaba» cabe en una línea.
    final painter = TextPainter(
      text: TextSpan(
        text: 'necesitaba',
        style: TextStyle(fontSize: small),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(painter.width, lessThanOrEqualTo(50));
    painter.dispose();
  });
}
