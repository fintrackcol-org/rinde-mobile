// El formulario de un movimiento: al editar, «algo sin guardar» es lo que difiere de lo guardado; mientras
// cargan las categorías, un bloque de su alto en vez del texto «Cargando…».
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_skeleton.dart';
import 'package:rinde_mobile/features/cards/application/cards_providers.dart';
import 'package:rinde_mobile/features/cards/data/card_models.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/movements/application/movements_controller.dart';
import 'package:rinde_mobile/features/movements/application/recent_categories.dart';
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/movements/presentation/record/movement_form.dart';

const _saved = Movement(
  id: 'id-1',
  type: MovementType.expense,
  amount: 50000,
  description: 'Mercado',
  source: 'manual',
  date: '2026-11-20',
  category: 'alimentacion',
);

const _lists = CategoryLists(
  expense: [CategoryOption(key: 'alimentacion', name: 'Alimentación')],
  income: [],
);

Future<void> _pump(
  WidgetTester tester, {
  Movement? initial,
  ValueChanged<bool>? onDirty,
  Future<CategoryLists>? categories,
}) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        cardsProvider.overrideWith((ref, _) async => const <CreditCard>[]),
        movementCategoriesProvider.overrideWith((ref, _) => categories ?? Future.value(_lists)),
        recentCategoriesStoreProvider.overrideWithValue(MemoryJsonListStore()),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 22, 10)),
      ],
      child: MaterialApp(
        theme: RindeTheme.light,
        home: Scaffold(
          body: MovementForm(initial: initial, onSave: (_, _) async => null, onDirty: onDirty),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('al editar, algo sin guardar es lo que difiere de lo guardado', (tester) async {
    final dirty = <bool>[];
    await _pump(tester, initial: _saved, onDirty: dirty.add);
    await tester.pumpAndSettle();
    // La casilla de la descripción, la que tiene ese texto.
    Finder field(String text) =>
        find.byWidgetPredicate((w) => w is EditableText && w.controller.text == text);
    await tester.enterText(field('Mercado'), 'Mercado grande');
    await tester.pump();
    expect(dirty.last, isTrue);
    // Volver a escribir lo mismo que estaba ya no es un cambio.
    await tester.enterText(field('Mercado grande'), 'Mercado');
    await tester.pump();
    expect(dirty.last, isFalse);
  });

  testWidgets('mientras cargan las categorías: un bloque con «Cargando…» para el lector', (tester) async {
    final categories = Completer<CategoryLists>();
    await _pump(tester, categories: categories.future);
    expect(find.text('Cargando…'), findsNothing);
    expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
    expect(tester.getSize(find.byType(RindeSkeleton)).height, 36);
    categories.complete(_lists);
    await tester.pumpAndSettle();
    expect(find.byType(RindeSkeleton), findsNothing);
    expect(find.text('Alimentación'), findsOneWidget);
  });
}
