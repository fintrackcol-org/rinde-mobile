import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/features/rin_home/application/rin_home_providers.dart';
import 'package:rinde_mobile/features/rin_home/presentation/rin_card.dart';
import 'package:rinde_mobile/features/rin_home/presentation/rin_mute_tile.dart';

void main() {
  test('por defecto no hay nada que mostrar', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(rinHomeOfferProvider), isNull);
  });

  // Center deja que cada pieza tome su propio tamaño; en la raíz se estiraría a toda la pantalla.
  testWidgets('RinCard mide 0 × 0', (tester) async {
    await tester.pumpWidget(const Center(child: RinCard()));
    expect(tester.getSize(find.byType(RinCard)), Size.zero);
  });

  testWidgets('RinMuteTile mide 0 × 0', (tester) async {
    await tester.pumpWidget(const Center(child: RinMuteTile()));
    expect(tester.getSize(find.byType(RinMuteTile)), Size.zero);
  });
}
