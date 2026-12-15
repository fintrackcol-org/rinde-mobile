// La hoja de presupuestos mientras se elimina (no se cierra ni guarda) y «Presupuesto creado» cuando
// la relectura del mes falla (el presupuesto ya quedó: sin aviso y sin error suelto).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';
import 'package:rinde_mobile/design/widgets/rinde_skeleton.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/data/home_models.dart';
import 'package:rinde_mobile/features/movements/application/movements_controller.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/plan/application/budgets_writer.dart';
import 'package:rinde_mobile/features/plan/application/plan_providers.dart';
import 'package:rinde_mobile/features/plan/presentation/budget_detail_screen.dart';
import 'package:rinde_mobile/features/plan/presentation/budgets_screen.dart';
import 'package:rinde_mobile/features/movements/presentation/widgets/category_grid.dart';
import 'package:rinde_mobile/features/plan/presentation/widgets/budget_sheet.dart';

const _food = BudgetStatus(
  id: 'p1',
  category: 'alimentacion',
  amount: 200000,
  consumed: 0,
  percentage: 0,
  level: BudgetLevel.none,
);

const _ocio = BudgetStatus(
  id: 'p2',
  category: 'ocio',
  amount: 50000,
  consumed: 0,
  percentage: 0,
  level: BudgetLevel.none,
);

class _Writer extends BudgetsWriter {
  _Writer(this.ref) : super(ref);
  final Ref ref;
  final deleting = Completer<void>();
  final sent = <String>[];

  @override
  Future<void> delete(BudgetStatus budget, String month) {
    sent.add('DELETE ${budget.id}');
    return deleting.future;
  }

  @override
  Future<void> update(BudgetStatus budget, String month, num amount) async {
    sent.add('PUT ${budget.id}');
    // Como el de verdad: el mes vuelve al esqueleto mientras se relee.
    ref.container.invalidate(budgetsMonthProvider, asReload: true);
  }

  @override
  Future<void> create({required String category, required String month, required num amount}) async {
    sent.add('POST $category');
    ref.invalidate(budgetsMonthProvider);
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget home,
  List<Override> overrides, {
  Future<CategoryLists>? categories,
}) async {
  tester.view.physicalSize = const Size(390, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // PushedFrame necesita el router.
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => home),
      GoRoute(
        path: '/app/presupuestos/:c',
        builder: (_, _) => const Scaffold(body: Text('DETALLE')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig(apiBaseUrl: '', environment: 'local')),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage()),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 22, 10)),
        movementCategoriesProvider.overrideWith(
          (ref, _) async =>
              await categories ??
              const CategoryLists(
                expense: [
                  CategoryOption(key: 'alimentacion', name: 'Alimentación'),
                  CategoryOption(key: 'ocio', name: 'Ocio'),
                ],
                income: [],
              ),
        ),
        homeCategoryNamesProvider.overrideWith((ref, _) async => const {'ocio': 'Ocio'}),
        ...overrides,
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: RindeTheme.light,
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mientras se elimina, atrás no cierra la hoja y «Guardar límite» no responde', (tester) async {
    late _Writer writer;
    BudgetSheetResult? result;
    var closed = false;
    await _pump(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await showBudgetSheet(context, month: '2026-11', initial: _food, canDelete: true);
              closed = true;
            },
            child: const Text('abrir'),
          ),
        ),
      ),
      [budgetsWriterProvider.overrideWith((ref) => writer = _Writer(ref))],
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar presupuesto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, eliminar'));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(closed, isFalse);
    expect(tester.widget<RindeButton>(find.widgetWithText(RindeButton, 'Guardar límite')).onPressed, isNull);

    writer.deleting.complete();
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, BudgetSheetResult.deleted);
    expect(writer.sent, ['DELETE p1']);
  });

  testWidgets('creado y la relectura del mes falla: sin aviso y sin error suelto', (tester) async {
    var reads = 0;
    await _pump(tester, const BudgetsScreen(), [
      budgetsWriterProvider.overrideWith(_Writer.new),
      budgetsMonthProvider.overrideWith((ref, _) async {
        if (reads++ > 0) throw StateError('sin red');
        return const [_food];
      }),
    ]);
    await tester.tap(find.text('Nuevo presupuesto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ocio'));
    await tester.enterText(find.byType(EditableText), '50000');
    await tester.tap(find.text('Crear presupuesto'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('creado'), findsNothing);
  });

  testWidgets('el aviso «Presupuesto … creado.» no sigue ahí al volver del detalle (se vio contra QA)', (
    tester,
  ) async {
    var reads = 0;
    await _pump(tester, const BudgetsScreen(), [
      budgetsWriterProvider.overrideWith(_Writer.new),
      budgetsMonthProvider.overrideWith(
        (ref, _) async => reads++ == 0 ? const [_food] : const [_food, _ocio],
      ),
    ]);
    await tester.tap(find.text('Nuevo presupuesto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ocio'));
    await tester.enterText(find.byType(EditableText), '50000');
    await tester.tap(find.text('Crear presupuesto'));
    await tester.pumpAndSettle();
    expect(find.text('Presupuesto de Ocio creado.'), findsOneWidget);
    expect(
      tester.widget<RindeBanner>(find.widgetWithText(RindeBanner, 'Presupuesto de Ocio creado.')).tone,
      RindeBannerTone.confirm,
    );

    await tester.tap(find.text('Ocio'));
    await tester.pumpAndSettle();
    expect(find.text('DETALLE'), findsOneWidget);
    GoRouter.of(tester.element(find.text('DETALLE'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Presupuesto de Ocio creado.'), findsNothing);
  });

  testWidgets(
    'detalle: «Presupuesto de … actualizado.» sigue tras la recarga del mes y se va al volver a la hoja',
    (tester) async {
      late _Writer writer;
      var reads = 0;
      await _pump(tester, const BudgetDetailScreen(category: 'ocio', month: '2026-11'), [
        budgetsWriterProvider.overrideWith((ref) => writer = _Writer(ref)),
        // La relectura tarda: el detalle pasa por el esqueleto y _Detail se desmonta.
        budgetsMonthProvider.overrideWith((ref, _) async {
          if (reads++ > 0) await Future<void>.delayed(const Duration(milliseconds: 50));
          return const [_ocio];
        }),
        budgetMovementsProvider.overrideWith(
          (ref, _) async => const MovementPage(items: [], page: 1, pageSize: 50, total: 0),
        ),
      ]);
      await tester.tap(find.text('Modificar presupuesto'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '80000');
      await tester.tap(find.text('Guardar límite'));
      await tester.pump();
      expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
      await tester.pumpAndSettle();

      expect(writer.sent, ['PUT p2']);
      expect(reads, 2);
      expect(
        tester.widget<RindeBanner>(find.widgetWithText(RindeBanner, 'Presupuesto de Ocio actualizado.')).tone,
        RindeBannerTone.confirm,
      );

      await tester.tap(find.text('Modificar presupuesto'));
      await tester.pumpAndSettle();
      expect(find.text('Presupuesto de Ocio actualizado.'), findsNothing);
    },
  );

  Widget opener({BudgetStatus? initial, void Function(BudgetSheetResult?)? onClosed}) => Builder(
    builder: (context) => Scaffold(
      body: TextButton(
        onPressed: () async {
          final result = await showBudgetSheet(context, month: '2026-11', initial: initial);
          onClosed?.call(result);
        },
        child: const Text('abrir'),
      ),
    ),
  );

  testWidgets('cerrar tocando el fondo: sin cambios cierra; con el límite cambiado pregunta antes', (
    tester,
  ) async {
    var closes = 0;
    await _pump(tester, opener(initial: _food, onClosed: (_) => closes++), const []);
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(closes, 1);

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).first, '250000');
    await tester.pump();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();
    expect(closes, 1);
    expect(find.text('Modificar presupuesto'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(closes, 2);
    expect(find.text('Modificar presupuesto'), findsNothing);
  });

  testWidgets('uno nuevo con la categoría elegida también pregunta', (tester) async {
    await _pump(tester, opener(), const []);
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ocio'));
    await tester.pump();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('¿Salir sin guardar?'), findsOneWidget);
  });

  testWidgets('mientras cargan las categorías: un bloque del alto de los cuadros, no el texto', (
    tester,
  ) async {
    final categories = Completer<CategoryLists>();
    await _pump(tester, opener(), const [], categories: categories.future);
    await tester.tap(find.text('abrir'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Cargando…'), findsNothing);
    expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
    expect(tester.getSize(find.byType(RindeSkeleton)).height, 84);
    categories.complete(
      const CategoryLists(
        expense: [CategoryOption(key: 'ocio', name: 'Ocio')],
        income: [],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(RindeSkeleton), findsNothing);
  });

  testWidgets('formulario vacío: un solo mensaje por grupo y el del monto, sin bordes rojos por ficha', (
    tester,
  ) async {
    await _pump(tester, opener(), const []);
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear presupuesto'));
    await tester.pumpAndSettle();
    expect(find.text('Elige una categoría'), findsOneWidget);
    expect(find.text(r'Escribe un límite mayor que $ 0'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CategoryGrid && w.hasError), findsNothing);
  });
}
