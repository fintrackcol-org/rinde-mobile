import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/features/movements/application/movements_controller.dart'
    show movementDetailProvider;
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/region/region_provider.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/cards/data/cards_repository.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/data/home_models.dart';
import 'package:rinde_mobile/features/home/data/home_repository.dart';
import 'package:rinde_mobile/features/movements/application/movement_saver.dart';
import 'package:rinde_mobile/features/movements/data/attachments_repository.dart';
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/movements/data/movements_repository.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/movements/presentation/detail/movement_detail_screen.dart';
import 'package:rinde_mobile/features/movements/presentation/widgets/linked_origin.dart';

import '../../support/card_fixtures.dart';
import '../../support/fake_cards_repository.dart';
import '../../support/fake_home_repository.dart';
import '../../support/fake_movements_repository.dart';
import '../../support/home_fixtures.dart';

const _ana = Session(
  user: AuthUser(id: 'a', email: 'ana@rinde.co', name: 'Ana'),
  accessToken: 'a',
  refreshToken: 'r',
);

class _NoStore extends HiddenAmountsStore {
  const _NoStore();
  @override
  Future<bool> read() async => false;
  @override
  Future<void> write(bool hidden) async {}
}

final _now = DateTime(2026, 11, 22, 10);

/// Lo que el detalle le devolvió a la lista al cerrarse.
Object? _closedWith;

const _lunch = Movement(
  id: 'm1',
  type: MovementType.expense,
  amount: 12500,
  description: 'Almuerzo',
  source: 'ia',
  date: '2026-11-22',
  category: 'alimentacion',
  card: MovementCard(id: 'c1', name: 'Mi Visa', last4: '4242', deleted: false),
  installments: 3,
);

/// El detalle abierto desde una lista falsa, para ver a dónde vuelve.
Future<GoRouter> _pump(
  WidgetTester tester,
  FakeMovementsRepository repo, {
  bool hidden = false,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool dark = false,
  FakeHomeRepository? home,
  MemoryJsonListStore? store,
  FakeCardsRepository? cards,
  AttachmentsRepository? attachments,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: Routes.movements,
    routes: [
      GoRoute(
        path: Routes.movements,
        builder: (context, _) => Scaffold(
          body: TextButton(
            onPressed: () async => _closedWith = await context.push<bool>('/app/transacciones/m1'),
            child: const Text('LISTA'),
          ),
        ),
      ),
      GoRoute(
        path: '/app/transacciones/:id',
        builder: (_, state) => MovementDetailScreen(movementId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/app/presupuestos/:categoria',
        builder: (_, state) => Scaffold(body: Text('RUTA ${state.uri}')),
      ),
      GoRoute(
        path: '/app/transacciones/:id/editar',
        builder: (_, state) => Scaffold(body: Text('RUTA ${state.uri}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig(apiBaseUrl: '', environment: 'local')),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage(_ana)),
        movementsRepositoryProvider.overrideWithValue(repo),
        pendingStoreProvider.overrideWithValue(store ?? MemoryJsonListStore()),
        clockProvider.overrideWithValue(() => _now),
        initialRegionProvider.overrideWithValue(const Region(country: 'CO', currency: 'COP', language: 'es')),
        initialHiddenAmountsProvider.overrideWithValue(hidden),
        hiddenAmountsStoreProvider.overrideWithValue(const _NoStore()),
        if (home != null) homeRepositoryProvider.overrideWithValue(home),
        if (cards != null) cardsRepositoryProvider.overrideWithValue(cards),
        if (attachments != null) attachmentsRepositoryProvider.overrideWithValue(attachments),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: dark ? RindeTheme.dark : RindeTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('LISTA'));
  await tester.pumpAndSettle();
  return router;
}

void main() {
  late FakeMovementsRepository repo;

  setUp(() {
    repo = FakeMovementsRepository()
      ..onGet = ((_) async => _lunch)
      ..onCategories = () async => const CategoryLists(
        expense: [CategoryOption(key: 'alimentacion', name: 'Alimentación')],
        income: [],
      );
  });

  testWidgets('muestra lo que trae el servidor, como la web', (tester) async {
    await _pump(tester, repo);
    expect(repo.calls, contains('get m1'));
    // La categoría va solo en la pastilla, no también arriba.
    expect(find.text('Gasto'), findsOneWidget);
    expect(find.text('Gasto · Alimentación'), findsNothing);
    expect(find.text('Almuerzo'), findsOneWidget);
    expect(find.textContaining('− '), findsOneWidget);
    expect(find.textContaining('12.500'), findsOneWidget);
    expect(find.textContaining('· sugerida por la IA', findRichText: true), findsOneWidget);
    expect(find.text('Hoy, 22 nov 2026'), findsOneWidget);
    // A lado y lado, como la web: cada fila ocupa todo el ancho del cuadro (si no, quedan centradas).
    final row = find.ancestor(of: find.text('Cuándo'), matching: find.byType(Wrap)).first;
    expect(tester.getSize(row).width, 390 - 2 * (16 + 20));
    expect(find.text('Mi Visa ••4242'), findsOneWidget);
    expect(find.text('Cuotas'), findsOneWidget);
    expect(find.text('Editar gasto'), findsOneWidget);
    expect(find.text('Eliminar gasto'), findsOneWidget);
  });

  group('reflexión y presupuesto (TransactionDetail.jsx)', () {
    testWidgets('tocar una cara guarda solo la emoción y dice «Guardado.»', (tester) async {
      final bodies = <Map<String, dynamic>>[];
      repo.onUpdate = (id, input) async {
        bodies.add(input.changesFrom(repo.froms.last!));
        return _lunch;
      };
      await _pump(tester, repo);
      expect(find.text('¿Cómo te sentiste?'), findsOneWidget);
      expect(find.text('¿Qué tipo de gasto fue?'), findsOneWidget);
      await tester.ensureVisible(find.text('Normal'));
      await tester.tap(find.text('Normal'));
      await tester.pumpAndSettle();
      expect(bodies, [
        {'emotion': 'normal'},
      ]);
      expect(find.text('Guardado.'), findsOneWidget);

      await tester.tap(find.text('Deseo'));
      await tester.pumpAndSettle();
      expect(bodies.last, {'kakeibo': 'deseo'});
    });

    testWidgets('si falla, vuelve a como estaba y dice por qué', (tester) async {
      repo.onUpdate = (_, _) async => throw const ApiException(code: ApiCodes.network);
      await _pump(tester, repo);
      await tester.ensureVisible(find.text('Necesidad'));
      await tester.tap(find.text('Necesidad'));
      await tester.pumpAndSettle();
      expect(find.text('Guardado.'), findsNothing);
      expect(find.text(const ApiException(code: ApiCodes.network).messageFor(fallback: '')), findsOneWidget);
      // Volvió a «ninguno»: tocarla otra vez la vuelve a pedir (si se hubiera quedado, la quitaría).
      final sent = <String?>[];
      repo.onUpdate = (_, input) async {
        sent.add(input.kakeibo);
        return _lunch;
      };
      await tester.tap(find.text('Necesidad'));
      await tester.pumpAndSettle();
      expect(sent, ['necesidad']);
    });

    testWidgets('un ingreso no lleva la reflexión', (tester) async {
      repo.onGet = (_) async => const Movement(
        id: 'm1',
        type: MovementType.income,
        amount: 700000,
        description: 'Salario',
        source: 'manual',
        date: '2026-11-01',
      );
      await _pump(tester, repo);
      expect(find.text('¿Cómo te sentiste?'), findsNothing);
    });

    testWidgets('«Cuenta en el presupuesto» con su avance lleva a ese presupuesto', (tester) async {
      final home = FakeHomeRepository()
        ..onBudgets = () async => [budgetOf(BudgetLevel.none, category: 'alimentacion', percentage: 61.6)];
      await _pump(tester, repo, home: home);
      expect(home.calls, contains('budgets 2026-11'));
      expect(find.text('Cuenta en el presupuesto'), findsOneWidget);
      await tester.tap(find.text('Alimentación · 62 %'));
      await tester.pumpAndSettle();
      expect(find.text('RUTA /app/presupuestos/alimentacion?mes=2026-11'), findsOneWidget);
    });

    testWidgets('sin presupuesto de esa categoría no sale la fila', (tester) async {
      await _pump(tester, repo, home: FakeHomeRepository());
      expect(find.text('Cuenta en el presupuesto'), findsNothing);
    });
  });

  testWidgets('un aporte a una meta no se elimina aquí: dice de dónde salió y lleva a la meta (RIN-009)', (
    tester,
  ) async {
    repo.onGet = (_) async => const Movement(
      id: 'm1',
      type: MovementType.expense,
      amount: 50000,
      description: 'Aporte a la meta "Viaje"',
      source: 'manual',
      date: '2026-11-20',
      category: 'ahorro_inversion',
      link: MovementLink(kind: 'vaca_contribution', parentId: 'v1'),
    );
    await _pump(tester, repo);
    expect(
      find.text('Este movimiento es un aporte a una meta: cambia el monto o bórralo desde la meta'),
      findsOneWidget,
    );
    expect(find.text('Ir a la meta'), findsOneWidget);
    expect(find.text('Eliminar gasto'), findsNothing);
    // La descripción y la categoría sí se cambian aquí.
    expect(find.text('Editar gasto'), findsOneWidget);
  });

  test('el movimiento de un abono lleva a su deuda, no a la pestaña por defecto', () {
    expect(linkedOrigin(const MovementLink(kind: 'debt_payment', parentId: 'd1'))?.route, Routes.debt('d1'));
  });

  testWidgets('un ingreso no muestra con qué se pagó y va en positivo', (tester) async {
    repo.onGet = (_) async => const Movement(
      id: 'm1',
      type: MovementType.income,
      amount: 700000,
      description: 'Salario',
      source: 'manual',
      date: '2026-11-01',
      category: null,
    );
    await _pump(tester, repo);
    expect(find.text('Ingreso · Sin clasificar'), findsOneWidget);
    expect(find.textContaining('+ '), findsOneWidget);
    expect(find.text('Pagado con'), findsNothing);
    expect(find.text('1 nov 2026'), findsOneWidget);
    expect(find.text('Editar ingreso'), findsOneWidget);
  });

  testWidgets('con montos ocultos no sale ni un dígito', (tester) async {
    await _pump(tester, repo, hidden: true);
    expect(find.textContaining('12.500'), findsNothing);
    await tester.ensureVisible(find.text('Eliminar gasto'));
    await tester.tap(find.text('Eliminar gasto'));
    await tester.pumpAndSettle();
    expect(find.textContaining('12.500'), findsNothing);
    expect(find.textContaining('Almuerzo · '), findsOneWidget);
  });

  testWidgets('si falla la carga: el motivo y Reintentar', (tester) async {
    repo.onGet = (_) async => throw const ApiException(code: ApiCodes.network);
    await _pump(tester, repo);
    expect(find.text(ApiMessages.network), findsOneWidget);
    expect(find.text('Eliminar gasto'), findsNothing);
    repo.onGet = (_) async => _lunch;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Almuerzo'), findsOneWidget);
  });

  testWidgets('si ya cargó y al volver a pedirlo responde 404, no queda la copia vieja con Editar', (
    tester,
  ) async {
    await _pump(tester, repo);
    expect(find.text('Eliminar gasto'), findsOneWidget);
    repo.onGet = (_) async =>
        throw const ApiException(code: 'NOT_FOUND', status: 404, serverMessage: 'Transacción no encontrada');
    ProviderScope.containerOf(tester.element(find.byType(MovementDetailScreen)))
        .invalidate(movementDetailProvider);
    await tester.pumpAndSettle();
    expect(find.text('Eliminar gasto'), findsNothing);
    expect(find.text('Editar gasto'), findsNothing);
    expect(find.text('Transacción no encontrada'), findsOneWidget);
  });

  testWidgets('la pastilla de categoría es un botón que abre la edición', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, repo);
    final pill = find.ancestor(
      of: find.textContaining('Alimentación', findRichText: true),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(pill).height, greaterThanOrEqualTo(48));
    final data = tester.getSemantics(pill).getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue);
    expect(data.label, 'Alimentación · sugerida por la IA');
    handle.dispose();
    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(find.text('RUTA /app/transacciones/m1/editar'), findsOneWidget);
  });

  testWidgets('Editar va antes de la reflexión y Eliminar al final, separado', (tester) async {
    await _pump(tester, repo);
    final feeling = tester.getTopLeft(find.text('¿Cómo te sentiste?')).dy;
    expect(tester.getTopLeft(find.text('Editar gasto')).dy, lessThan(feeling));
    expect(tester.getTopLeft(find.text('Eliminar gasto')).dy, greaterThan(feeling));
  });

  testWidgets('la hoja de eliminar dice cuántos soportes se van con él', (tester) async {
    final files = DemoAttachmentsRepository();
    await files.upload('m1', Uint8List(1), 'a.jpg');
    await files.upload('m1', Uint8List(1), 'b.jpg');
    await _pump(tester, repo, attachments: files);
    await tester.ensureVisible(find.text('Eliminar gasto'));
    await tester.tap(find.text('Eliminar gasto'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Se borra para siempre, con sus 2 soportes.'), findsOneWidget);
  });

  testWidgets('Editar abre la ruta de edición', (tester) async {
    await _pump(tester, repo);
    await tester.ensureVisible(find.text('Editar gasto'));
    await tester.tap(find.text('Editar gasto'));
    await tester.pumpAndSettle();
    expect(find.text('RUTA /app/transacciones/m1/editar'), findsOneWidget);
  });

  testWidgets('eliminar pide confirmación; Cancelar no borra nada', (tester) async {
    await _pump(tester, repo);
    await tester.ensureVisible(find.text('Eliminar gasto'));
    await tester.tap(find.text('Eliminar gasto'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar este movimiento?'), findsOneWidget);
    expect(find.textContaining('Almuerzo · \$'), findsOneWidget);
    expect(find.textContaining('Se borra para siempre.'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('delete')), isEmpty);
    expect(find.text('Almuerzo'), findsOneWidget);
  });

  testWidgets('Sí, eliminar borra, cierra y vuelve a la lista', (tester) async {
    final done = Completer<void>();
    repo.onDelete = (_) => done.future;
    await _pump(tester, repo);
    await tester.ensureVisible(find.text('Eliminar gasto'));
    await tester.tap(find.text('Eliminar gasto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, eliminar'));
    await tester.pump();
    expect(repo.calls, contains('delete m1'));
    // Mientras borra no se cierra con Atrás.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('¿Eliminar este movimiento?'), findsOneWidget);
    done.complete();
    await tester.pumpAndSettle();
    expect(find.text('LISTA'), findsOneWidget);
    expect(_closedWith, isTrue, reason: 'la lista muestra «Eliminado: …»');
  });

  testWidgets('si eliminar falla, el movimiento se queda y se dice por qué', (tester) async {
    repo.onDelete = (_) async => throw const ApiException(code: ApiCodes.network);
    await _pump(tester, repo);
    await tester.ensureVisible(find.text('Eliminar gasto'));
    await tester.tap(find.text('Eliminar gasto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sí, eliminar'));
    await tester.pumpAndSettle();
    expect(find.text(ApiMessages.network), findsOneWidget);
    expect(find.text('¿Eliminar este movimiento?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Almuerzo'), findsOneWidget);
  });

  group('sin conexión (paridad nº 25)', () {
    // Como llega del servidor: con su versión, para poder compararse al sincronizar.
    final served = Movement(
      id: _lunch.id,
      type: _lunch.type,
      amount: _lunch.amount,
      description: _lunch.description,
      source: _lunch.source,
      date: _lunch.date,
      category: _lunch.category,
      card: _lunch.card,
      installments: _lunch.installments,
      updatedAt: DateTime.utc(2026, 11, 22, 9),
    );
    const offline = ApiException(code: ApiCodes.network);

    testWidgets('con una edición que espera se ve como quedará, con «Pendiente de sincronizar»', (
      tester,
    ) async {
      final store = MemoryJsonListStore()
        ..data['a'] = jsonEncode([
          PendingChange(
            op: 'update',
            localId: 'm-cambio',
            serverId: 'm1',
            changes: const {'description': 'Almuerzo con postre'},
            updatedAt: _now,
            since: served.updatedAt!,
            name: 'Almuerzo',
            preview: Movement(
              id: 'm1',
              type: MovementType.expense,
              amount: 12500,
              description: 'Almuerzo con postre',
              source: 'ia',
              date: '2026-11-22',
              category: 'alimentacion',
              card: const MovementCard(id: 'c1', name: '', last4: '', deleted: false),
              updatedAt: served.updatedAt,
            ),
            queuedAt: _now,
          ).toJson(),
        ]);
      repo.onGet = (_) async => served;
      await _pump(tester, repo, store: store);
      expect(find.text('Almuerzo con postre'), findsOneWidget);
      expect(find.text('Almuerzo'), findsNothing);
      expect(find.text('Pendiente de sincronizar'), findsOneWidget);
      // En el teléfono no se guarda el nombre de la tarjeta: se dice «Tarjeta», nunca « ••».
      expect(find.text('Tarjeta'), findsOneWidget);
    });

    PendingChange change(String op, {String? rejected}) => PendingChange(
      op: op,
      localId: 'm-$op',
      serverId: 'm1',
      changes: op == 'update' ? const {'description': 'Almuerzo con postre'} : null,
      updatedAt: _now,
      since: served.updatedAt!,
      name: 'Almuerzo',
      preview: Movement(
        id: 'm1',
        type: MovementType.expense,
        amount: 12500,
        description: op == 'update' ? 'Almuerzo con postre' : 'Almuerzo',
        source: 'ia',
        date: '2026-11-22',
        category: 'alimentacion',
        card: const MovementCard(id: 'c1', name: '', last4: '', deleted: false),
        updatedAt: served.updatedAt,
      ),
      queuedAt: _now,
      rejected: rejected,
    );

    testWidgets('la tarjeta de una edición en espera se nombra con las tarjetas, no con el teléfono', (
      tester,
    ) async {
      final store = MemoryJsonListStore()..data['a'] = jsonEncode([change('update').toJson()]);
      final cards = FakeCardsRepository()
        ..onList = () async => [creditCard(id: 'c1', name: 'Mi Visa', last4: '4242')];
      repo.onGet = (_) async => served;
      await _pump(tester, repo, store: store, cards: cards);
      expect(find.text('Almuerzo con postre'), findsOneWidget);
      expect(find.text('Mi Visa ••4242'), findsOneWidget);
    });

    testWidgets('una edición rechazada no tapa la del servidor: se ve esa, con «No se pudo sincronizar»', (
      tester,
    ) async {
      final store = MemoryJsonListStore()
        ..data['a'] = jsonEncode([change('update', rejected: 'Monto: Debe ser mayor que 0').toJson()]);
      repo.onGet = (_) async => served;
      await _pump(tester, repo, store: store);
      expect(find.text('Almuerzo'), findsOneWidget);
      expect(find.text('Almuerzo con postre'), findsNothing);
      expect(find.text('No se pudo sincronizar'), findsOneWidget);
      expect(find.text('Editar gasto'), findsOneWidget);
    });

    testWidgets('con un borrado en espera dice que se elimina al volver internet y no deja editarlo', (
      tester,
    ) async {
      final store = MemoryJsonListStore()..data['a'] = jsonEncode([change('delete').toJson()]);
      repo.onGet = (_) async => served;
      await _pump(tester, repo, store: store);
      expect(
        find.text('Eliminado sin conexión: se borra en el servidor al volver internet.'),
        findsOneWidget,
      );
      expect(find.text('Editar gasto'), findsNothing);
      expect(find.text('Eliminar gasto'), findsNothing);
      expect(find.text('Normal'), findsNothing, reason: 'tampoco la emoción');
    });

    testWidgets('la emoción tocada sin red queda en la cola y lo dice', (tester) async {
      final store = MemoryJsonListStore();
      repo
        ..onGet = ((_) async => served)
        ..onUpdate = (_, _) async => throw offline;
      await _pump(tester, repo, store: store);
      await tester.ensureVisible(find.text('Normal'));
      await tester.tap(find.text('Normal'));
      await tester.pumpAndSettle();
      expect(find.text('Guardado sin conexión. Se sincronizará cuando vuelva internet.'), findsOneWidget);
      final queued = (jsonDecode(store.data['a']!) as List).single as Map;
      expect(queued['op'], 'update');
      expect(queued['changes'], {'emotion': 'normal'});
      expect(find.text('Pendiente de sincronizar'), findsOneWidget);
    });

    testWidgets('eliminar sin red queda en la cola, cierra la hoja y vuelve a la lista', (tester) async {
      final store = MemoryJsonListStore();
      repo
        ..onGet = ((_) async => served)
        ..onDelete = (_) async => throw offline;
      await _pump(tester, repo, store: store);
      await tester.ensureVisible(find.text('Eliminar gasto'));
      await tester.tap(find.text('Eliminar gasto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('LISTA'), findsOneWidget);
      final queued = (jsonDecode(store.data['a']!) as List).single as Map;
      expect((queued['op'], queued['serverId']), ('delete', 'm1'));
    });
  });

  testWidgets('320 de ancho con letra al doble y tema oscuro: sin desbordes', (tester) async {
    await _pump(tester, repo, size: const Size(320, 640), textScale: 2, dark: true);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Eliminar gasto'));
    await tester.tap(find.text('Eliminar gasto'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
