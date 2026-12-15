import 'package:flutter/semantics.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/region/region_provider.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/movements/application/movement_saver.dart';
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/movements/data/movements_repository.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/movements/presentation/list/swipe_hint_store.dart';
import 'package:rinde_mobile/features/movements/presentation/list/movement_dates.dart';
import 'package:rinde_mobile/features/movements/presentation/list/movement_row.dart';
import 'package:rinde_mobile/features/movements/presentation/list/movements_screen.dart';
import 'package:rinde_mobile/features/movements/presentation/widgets/category_icon.dart';
import 'package:rinde_mobile/design/widgets/rinde_icon.dart';
import 'package:rinde_mobile/features/period/data/period_models.dart';
import 'package:rinde_mobile/features/period/data/period_repository.dart';

import '../../support/fake_movements_repository.dart';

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

/// Alto para ver la cola, los avisos y las filas a la vez, sin que la barra de abajo tape nada.
const _tall = Size(390, 1600);

/// La lista vertical (la fila de filtros también se desplaza, de lado).
final _list = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;

MovementPage _pageOf(MovementQuery q, List<Movement> all) {
  final start = (q.page - 1) * q.pageSize;
  return MovementPage(
    items: all.skip(start).take(q.pageSize).toList(),
    page: q.page,
    pageSize: q.pageSize,
    total: all.length,
  );
}

final _three = [
  movementOf('m1', date: '2026-11-22', description: 'Almuerzo', amount: 12500),
  Movement(
    id: 'm2',
    type: MovementType.income,
    amount: 700000,
    description: 'Salario',
    source: 'manual',
    date: '2026-11-21',
    category: 'salario',
  ),
  movementOf('m3', date: '2026-11-20', description: 'Taxi', amount: 9000),
];

/// Totales del periodo que manda el servidor (GET /transactions/summary).
class _Summary implements PeriodRepository {
  final asked = <(MovementPeriod, String)>[];

  @override
  bool get isDemo => false;

  @override
  Future<PeriodSummary> summary(MovementPeriod period, String date) async {
    asked.add((period, date));
    return PeriodSummary.fromJson({
      'from': '2026-11-01',
      'to': '2026-11-30',
      'income': {'total': 700000, 'byCategory': const []},
      'expense': {'total': 144600, 'byCategory': const []},
    });
  }
}

Future<void> _pump(
  WidgetTester tester,
  FakeMovementsRepository repo, {
  PeriodRepository? period,
  MemoryJsonListStore? store,
  SwipeHintStore? hintStore,
  bool hidden = false,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: Routes.movements,
    routes: [
      GoRoute(path: Routes.movements, builder: (_, _) => const MovementsScreen()),
      GoRoute(
        path: '/app/transacciones/:id',
        // Tocarla cierra el detalle como si se hubiera eliminado allá.
        builder: (context, state) => Scaffold(
          body: TextButton(onPressed: () => context.pop(true), child: Text('RUTA ${state.uri}')),
        ),
      ),
      GoRoute(
        path: '/app/transacciones/:id/editar',
        builder: (_, state) => Scaffold(body: Text('RUTA ${state.uri}')),
      ),
      GoRoute(
        path: '/app/:a',
        builder: (_, state) => Scaffold(body: Text('RUTA ${state.uri}')),
      ),
      GoRoute(
        path: Routes.app,
        builder: (_, _) => const Scaffold(body: Text('INICIO')),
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
        swipeHintStoreProvider.overrideWithValue(hintStore ?? MemorySwipeHintStore()),
        clockProvider.overrideWithValue(() => _now),
        initialRegionProvider.overrideWithValue(const Region(country: 'CO', currency: 'COP', language: 'es')),
        initialHiddenAmountsProvider.overrideWithValue(hidden),
        hiddenAmountsStoreProvider.overrideWithValue(const _NoStore()),
        if (period != null) periodRepositoryProvider.overrideWithValue(period),
      ],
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
  await tester.pumpAndSettle();
}

void main() {
  late FakeMovementsRepository repo;

  setUp(() {
    repo = FakeMovementsRepository()
      ..onList = ((q) async => _pageOf(q, _three))
      ..onCategories = () async => const CategoryLists(
        expense: [CategoryOption(key: 'alimentacion', name: 'Alimentación')],
        income: [CategoryOption(key: 'salario', name: 'Salario')],
      );
  });

  testWidgets('TalkBack: el buscador es su propio campo, no todo el encabezado', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, repo);
    final field = tester.getSemantics(find.bySemanticsLabel('Buscar movimiento')).getSemanticsData();
    expect(field.flagsCollection.isTextField, isTrue);
    final title = tester.getSemantics(find.text('¿En qué se te fue?')).getSemanticsData();
    expect(title.flagsCollection.isTextField, isFalse);
    handle.dispose();
  });

  testWidgets('arranca en el mes actual y agrupa por día con signo y categoría', (tester) async {
    await _pump(tester, repo);
    final q = repo.queries.last;
    expect((q.from, q.to, q.page, q.type, q.search), ('2026-11-01', '2026-11-30', 1, null, null));
    expect(find.text('¿En qué se te fue?'), findsOneWidget);
    expect(find.text('noviembre'), findsOneWidget);
    expect(find.text('HOY'), findsOneWidget);
    expect(find.text('AYER'), findsOneWidget);
    expect(find.text('20 NOV'), findsOneWidget);
    // El lector oye el mes entero: «20 NOV» lo deletrearía.
    final handle = tester.ensureSemantics();
    await tester.pump();
    expect(find.bySemanticsLabel('20 de noviembre'), findsOneWidget);
    handle.dispose();
    expect(find.textContaining('−'), findsNWidgets(2));
    expect(find.textContaining('+'), findsOneWidget);
    expect(find.textContaining('12.500'), findsOneWidget);
    expect(find.text('Alimentación'), findsNWidgets(2));
    expect(find.text('3 movimientos'), findsOneWidget);
    // Cada fila con el ícono de su categoría (CategoryIcon.jsx): alimentación lleva cubiertos.
    expect(find.byType(CategoryIcon), findsNWidgets(3));
    expect(
      find.descendant(
        of: find.byType(CategoryIcon).first,
        matching: find.byWidgetPredicate((w) => w is RindeIcon && w.icon == RindeIcons.utensilsCrossed),
      ),
      findsOneWidget,
    );
  });

  testWidgets('la línea de resumen lleva los totales del periodo del servidor, como la web', (tester) async {
    final summary = _Summary();
    await _pump(tester, repo, period: summary);
    expect(summary.asked.last, (MovementPeriod.month, '2026-11-22'));
    expect(
      find.textContaining(RegExp(r'^3 movimientos · gastos \$\s144\.600 · ingresos \$\s700\.000$')),
      findsOneWidget,
    );

    // Con un filtro, los totales del periodo no corresponden: solo la cuenta.
    await tester.enterText(find.byType(TextField), 'uber');
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.textContaining('gastos'), findsNothing);
  });

  testWidgets('«Exportar» junto al título abre Exportar', (tester) async {
    await _pump(tester, repo);
    await tester.tap(find.text('Exportar'));
    await tester.pumpAndSettle();
    expect(find.text('RUTA ${Routes.export}'), findsOneWidget);
  });

  testWidgets('tocar el nombre del periodo salta directo a otro mes; los futuros no se eligen', (
    tester,
  ) async {
    await _pump(tester, repo);
    await tester.tap(find.text('noviembre'));
    await tester.pumpAndSettle();
    expect(find.text('Ir a otro periodo'), findsOneWidget);
    // Diciembre de 2026 todavía no llega.
    await tester.tap(find.text('Dic'));
    await tester.pumpAndSettle();
    expect(find.text('Ir a otro periodo'), findsOneWidget);
    await tester.tap(find.text('Mar'));
    await tester.pumpAndSettle();
    expect(find.text('Ir a otro periodo'), findsNothing);
    final q = repo.queries.last;
    expect((q.from, q.to), ('2026-03-01', '2026-03-31'));
    expect(find.text('marzo'), findsOneWidget);
  });

  testWidgets('TalkBack: en Semana cada semana del salto se elige con doble toque y mide 48', (tester) async {
    await _pump(tester, repo);
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('esta semana'));
    await tester.pumpAndSettle();
    final week = find.bySemanticsLabel(RegExp(r'^Semana del 16 nov al 22 nov'));
    expect(tester.getSemantics(week).getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    expect(tester.getSize(week).height, 48);
  });

  testWidgets('en Año salta a otro año', (tester) async {
    await _pump(tester, repo);
    await tester.tap(find.text('Año'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024'));
    await tester.pumpAndSettle();
    expect((repo.queries.last.from, repo.queries.last.to), ('2024-01-01', '2024-12-31'));
  });

  testWidgets('la X de la búsqueda mide 48 y borra el texto', (tester) async {
    await _pump(tester, repo);
    expect(find.byTooltip('Borrar búsqueda'), findsNothing);
    await tester.enterText(find.byType(TextField), 'almu');
    await tester.pump();
    final x = find.byTooltip('Borrar búsqueda');
    expect(tester.getSize(x).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(x).height, greaterThanOrEqualTo(48));
    await tester.tap(x);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
    expect(find.byTooltip('Borrar búsqueda'), findsNothing);
  });

  group('deslizar una fila (SwipeRow.jsx)', () {
    Future<void> swipe(WidgetTester tester, String row) async {
      await tester.drag(find.text(row), const Offset(-200, 0));
      await tester.pumpAndSettle();
    }

    testWidgets('a la izquierda muestra Editar y Eliminar; Editar abre la edición', (tester) async {
      await _pump(tester, repo);
      const hint = 'Desliza una fila a la izquierda para editarla o eliminarla.';
      expect(find.text(hint), findsOneWidget);
      expect(tester.getTopLeft(find.text(hint)).dy, lessThan(tester.getTopLeft(find.text('Almuerzo')).dy));
      expect(find.text('Editar'), findsNothing);
      await swipe(tester, 'Almuerzo');
      expect(find.text('Editar'), findsOneWidget);
      expect(find.text('Eliminar'), findsOneWidget);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(find.text('RUTA /app/transacciones/m1/editar'), findsOneWidget);
    });

    testWidgets('la pista sale una sola vez', (tester) async {
      final hints = MemorySwipeHintStore();
      await _pump(tester, repo, hintStore: hints);
      const hint = 'Desliza una fila a la izquierda para editarla o eliminarla.';
      expect(find.text(hint), findsOneWidget);
      expect(hints.isSeen, isTrue);
      await _pump(tester, repo, hintStore: hints);
      expect(find.text(hint), findsNothing);
    });

    testWidgets('sin filas la pista no se dibuja y tampoco se marca como vista', (tester) async {
      repo.onList = (q) async => _pageOf(q, const []);
      final hints = MemorySwipeHintStore();
      await _pump(tester, repo, hintStore: hints);
      expect(find.text('Desliza una fila a la izquierda para editarla o eliminarla.'), findsNothing);
      expect(hints.isSeen, isFalse);
    });

    testWidgets('Eliminar pide confirmar en la hoja de siempre', (tester) async {
      await _pump(tester, repo);
      await swipe(tester, 'Almuerzo');
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Eliminar este movimiento?'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('delete')), isEmpty);
    });

    testWidgets('abierta, tocar la fila la cierra y no abre el detalle', (tester) async {
      await _pump(tester, repo);
      await swipe(tester, 'Almuerzo');
      // El centro de la fila: el texto quedó corrido fuera de la pantalla.
      await tester.tap(find.byType(MovementRow).first);
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsNothing);
      expect(find.textContaining('RUTA'), findsNothing);
      // Cerrada, tocarla sí abre el detalle.
      await tester.tap(find.text('Almuerzo'));
      await tester.pumpAndSettle();
      expect(find.text('RUTA /app/transacciones/m1'), findsOneWidget);
    });

    testWidgets('un deslizamiento corto vuelve a cerrarse', (tester) async {
      await _pump(tester, repo);
      await tester.timedDrag(find.text('Almuerzo'), const Offset(-40, 0), const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsNothing);
    });

    testWidgets('el lector de pantalla tiene Editar y Eliminar como acciones de la fila', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, repo);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              {
                for (final a in w.properties.customSemanticsActions?.keys ?? const <CustomSemanticsAction>[])
                  a.label,
              }.containsAll({'Editar Almuerzo', 'Eliminar Almuerzo'}),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  testWidgets('con montos ocultos no aparece ni un dígito de plata', (tester) async {
    await _pump(tester, repo, hidden: true);
    expect(find.textContaining('12.500'), findsNothing);
    expect(find.textContaining('700.000'), findsNothing);
    expect(find.textContaining('••••••'), findsNWidgets(3));
    expect(find.bySemanticsLabel(RegExp('Gasto de Monto oculto')), findsNWidgets(2));
  });

  testWidgets('la fila no dice con qué tarjeta se pagó y no hay filtro por tarjeta (MovementRow.jsx)', (
    tester,
  ) async {
    repo.onList = (q) async => _pageOf(q, [
      Movement(
        id: 'm1',
        type: MovementType.expense,
        amount: 12500,
        description: 'Almuerzo',
        source: 'manual',
        date: '2026-11-22',
        category: 'alimentacion',
        card: const MovementCard(id: 't1', name: 'Mi Visa', last4: '4242', deleted: false),
        installments: 3,
      ),
    ]);
    await _pump(tester, repo);
    expect(find.text('Almuerzo'), findsOneWidget);
    for (final text in ['Mi Visa', '4242', 'Tarjeta', 'Pagado con', 'Cuotas']) {
      expect(find.textContaining(text), findsNothing, reason: text);
    }
    // Ni la consulta ni sus parámetros llevan tarjeta: el servidor tampoco filtra por ella.
    expect(repo.queries.last.toParams().keys, isNot(contains('card')));
  });

  testWidgets('sin movimientos dice el periodo, sin datos inventados, y ofrece anotar uno', (tester) async {
    repo.onList = (q) async => _pageOf(q, const []);
    await _pump(tester, repo);
    expect(find.text('No hay movimientos en noviembre.'), findsOneWidget);
    expect(find.textContaining('movimiento '), findsNothing);
    await tester.ensureVisible(find.text('Anotar un movimiento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anotar un movimiento'));
    await tester.pumpAndSettle();
    expect(find.text('RUTA ${Routes.record}'), findsOneWidget);
  });

  testWidgets('el buscador espera 300 ms y manda el texto recortado', (tester) async {
    await _pump(tester, repo);
    repo.onList = (q) async => _pageOf(q, const []);
    await tester.enterText(find.byType(TextField), '  café ');
    await tester.pump(const Duration(milliseconds: 200));
    expect(repo.queries.last.search, isNull);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(repo.queries.last.search, 'café');
    expect(repo.queries.last.page, 1);
    expect(find.text('Ningún movimiento coincide en noviembre.'), findsOneWidget);
    // Con filtro, la salida es ampliar la búsqueda, no anotar.
    expect(find.text('Anotar un movimiento'), findsNothing);
    await tester.tap(find.text('Buscar en todo el año'));
    await tester.pumpAndSettle();
    final q = repo.queries.last;
    expect((q.from, q.to, q.search), ('2026-01-01', '2026-12-31', 'café'));
    expect(find.text('Ningún movimiento coincide en 2026.'), findsOneWidget);
    expect(find.text('Buscar en todo el año'), findsNothing);
  });

  testWidgets('la categoría se elige en la hoja y cambiar el tipo la borra', (tester) async {
    await _pump(tester, repo);
    await tester.ensureVisible(find.text('Categoría'));
    await tester.tap(find.text('Categoría'));
    await tester.pumpAndSettle();
    expect(find.text('Todas las categorías'), findsOneWidget);
    await tester.tap(find.text('Alimentación').last);
    await tester.pumpAndSettle();
    expect(repo.queries.last.category, 'alimentacion');
    await tester.tap(find.text('Ingresos'));
    await tester.pumpAndSettle();
    expect((repo.queries.last.type, repo.queries.last.category), (MovementType.income, null));
  });

  testWidgets('el periodo cambia el rango y no deja pasar del actual', (tester) async {
    await _pump(tester, repo);
    await tester.tap(find.byTooltip('Periodo siguiente'));
    await tester.pumpAndSettle();
    expect(repo.queries.last.from, '2026-11-01');
    await tester.tap(find.byTooltip('Periodo anterior'));
    await tester.pumpAndSettle();
    expect((repo.queries.last.from, repo.queries.last.to), ('2026-10-01', '2026-10-31'));
    expect(find.text('octubre'), findsOneWidget);
    await tester.tap(find.text('Semana'));
    await tester.pumpAndSettle();
    expect((repo.queries.last.from, repo.queries.last.to), ('2026-11-16', '2026-11-22'));
  });

  testWidgets('sin conexión y sin datos: el motivo y Reintentar, sin cifras', (tester) async {
    repo.onList = (_) async => throw const ApiException(code: ApiCodes.network);
    await _pump(tester, repo);
    expect(find.text(ApiMessages.network), findsOneWidget);
    expect(find.textContaining('movimientos'), findsNothing);
    repo.onList = (q) async => _pageOf(q, _three);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Almuerzo'), findsOneWidget);
    expect(find.text(ApiMessages.network), findsNothing);
  });

  testWidgets('si falla la recarga se conserva lo último y se marca', (tester) async {
    await _pump(tester, repo);
    repo.onList = (_) async => throw const ApiException(code: ApiCodes.network);
    await tester.fling(find.text('¿En qué se te fue?'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Almuerzo'), findsOneWidget);
    expect(find.text(ApiMessages.network), findsOneWidget);
    expect(find.text('Lo que ves puede estar desactualizado: es lo último que llegó.'), findsOneWidget);
  });

  testWidgets('pide la página siguiente al acercarse al final, sin repetir', (tester) async {
    final many = [
      for (var i = 0; i < 45; i++)
        movementOf('m$i', date: '2026-11-${(22 - i ~/ 3).toString().padLeft(2, '0')}'),
    ];
    repo.onList = (q) async => _pageOf(q, many);
    await _pump(tester, repo);
    expect(repo.calls.where((c) => c == 'list 2'), isEmpty);
    for (var i = 0; i < 12; i++) {
      await tester.drag(_list, const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    expect(repo.calls.where((c) => c.startsWith('list ') && c != 'list 1'), ['list 2', 'list 3']);
    expect(find.text('Ver más'), findsNothing);
    expect(find.text('45 movimientos'), findsNothing); // quedó arriba, fuera de la vista
  });

  testWidgets('tocar una fila abre su detalle', (tester) async {
    await _pump(tester, repo);
    await tester.tap(find.text('Almuerzo'));
    await tester.pumpAndSettle();
    expect(find.text('RUTA /app/transacciones/m1'), findsOneWidget);
  });

  testWidgets('lo guardado sin conexión se marca y Reintentar lo envía con el mismo localId', (tester) async {
    final store = MemoryJsonListStore()
      ..data['a'] = jsonEncode([
        PendingMovement(localId: 'm-local', input: inputOf, queuedAt: _now).toJson(),
      ]);
    final arrived = Completer<Movement>();
    repo.onCreate = (input, localId) => arrived.future;
    await _pump(tester, repo, store: store);
    expect(find.text('Pendientes de sincronizar (1)'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Pendiente de sincronizar')), findsOneWidget);
    await tester.tap(find.text('Reintentar'));
    await tester.pump();
    expect(repo.localIds, ['m-local']);
    arrived.complete(movementOf('srv'));
    await tester.pumpAndSettle();
    expect(find.text('Pendientes de sincronizar (1)'), findsNothing);
    // Como la web: avisa que llegó.
    expect(find.text('Se sincronizó 1 movimiento guardado sin conexión.'), findsOneWidget);
  });

  testWidgets('cada rechazado se descarta solo, no todos de una vez', (tester) async {
    Map<String, dynamic> rejected(String id, String description) => {
      ...PendingMovement(
        localId: id,
        input: MovementInput(
          type: MovementType.expense,
          amount: 1000,
          description: description,
          date: '2026-11-22',
        ),
        queuedAt: _now,
      ).toJson(),
      'rejected': 'Datos inválidos',
    };
    final store = MemoryJsonListStore()
      ..data['a'] = jsonEncode([rejected('m-1', 'Pan'), rejected('m-2', 'Leche')]);
    await _pump(tester, repo, store: store);
    expect(find.text('Descartar'), findsNWidgets(2));
    await tester.tap(find.bySemanticsLabel('Descartar Pan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pan ·'), findsNothing);
    expect(find.textContaining('Leche ·'), findsOneWidget);
  });

  testWidgets('deslizar para recargar también envía los pendientes, con el mismo localId', (tester) async {
    final store = MemoryJsonListStore()
      ..data['a'] = jsonEncode([
        PendingMovement(localId: 'm-local', input: inputOf, queuedAt: _now).toJson(),
      ]);
    repo.onCreate = (input, localId) async => movementOf('srv');
    await _pump(tester, repo, store: store);
    expect(find.text('Pendientes de sincronizar (1)'), findsOneWidget);
    await tester.fling(find.text('¿En qué se te fue?'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(repo.localIds, ['m-local']);
    expect(find.text('Pendientes de sincronizar (1)'), findsNothing);
  });

  testWidgets('un reintento que sigue sin conexión lo deja en la cola y lo dice', (tester) async {
    final store = MemoryJsonListStore()
      ..data['a'] = jsonEncode([
        PendingMovement(localId: 'm-local', input: inputOf, queuedAt: _now).toJson(),
      ]);
    repo.onCreate = (_, _) async => throw const ApiException(code: ApiCodes.network);
    await _pump(tester, repo, store: store);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Pendientes de sincronizar (1)'), findsOneWidget);
    expect(find.text('No se pudo sincronizar'), findsOneWidget);
  });

  testWidgets('cardDropped: la fila avisa que se guardó sin tarjeta, sin decir «No se pudo sincronizar»', (
    tester,
  ) async {
    final store = MemoryJsonListStore()
      ..data['a'] = jsonEncode([
        {
          ...PendingMovement(localId: 'm-local', input: inputOf, queuedAt: _now).toJson(),
          'rejected': kCardDroppedMessage,
          'cardDropped': true,
        },
      ]);
    await _pump(tester, repo, store: store);
    expect(find.text('Almuerzo · $kCardDroppedMessage'), findsOneWidget);
    expect(find.textContaining('No se pudo sincronizar'), findsNothing);
    expect(find.text('Descartar'), findsOneWidget);
  });

  testWidgets('la franja de arriba dice lo que sigue en el teléfono y lo rechazado (SyncStatus.jsx)', (
    tester,
  ) async {
    final store = MemoryJsonListStore()
      ..data['a'] = jsonEncode([
        PendingMovement(localId: 'm-1', input: inputOf, queuedAt: _now).toJson(),
        {
          ...PendingMovement(localId: 'm-2', input: inputOf, queuedAt: _now).toJson(),
          'rejected': 'Datos inválidos',
        },
      ]);
    await _pump(tester, repo, store: store);
    expect(
      find.text('1 movimiento pendiente de sincronizar. Se reintentará automáticamente.'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Un movimiento guardado sin conexión no se pudo sincronizar. Revisar',
        findRichText: true,
      ),
      findsOneWidget,
    );
  });

  group('editar y eliminar sin conexión (paridad nº 25)', () {
    PendingChange change(
      String op,
      String serverId,
      String description, {
      String? rejected,
      String? resolution,
      bool removed = false,
    }) => PendingChange(
      op: op,
      localId: 'm-$op-$serverId',
      serverId: serverId,
      changes: op == 'update' ? {'description': description} : null,
      updatedAt: _now,
      since: _now,
      name: description,
      preview: movementOf(serverId, date: '2026-11-22', description: description, amount: 12500),
      queuedAt: _now,
      rejected: rejected,
      resolution: resolution,
      removed: removed,
    );

    MemoryJsonListStore storeWith(List<PendingChange> changes) =>
        MemoryJsonListStore()..data['a'] = jsonEncode([for (final c in changes) c.toJson()]);

    testWidgets('la fila editada se ve como quedará, marcada y sin deslizar; la eliminada no se ve', (
      tester,
    ) async {
      final store = storeWith([change('update', 'm1', 'Almuerzo grande'), change('delete', 'm3', 'Taxi')]);
      await _pump(tester, repo, store: store, size: _tall);
      expect(find.text('Pendientes de sincronizar (2)'), findsOneWidget);
      expect(find.text('Editar: Almuerzo grande'), findsOneWidget);
      expect(find.text('Eliminar: Taxi'), findsOneWidget);
      // En la lista: la editada con su marca y la eliminada fuera.
      expect(find.text('Almuerzo grande'), findsOneWidget);
      expect(find.text('Taxi'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp(r'^Almuerzo grande, Alimentación, Pendiente de sincronizar')),
        findsOneWidget,
      );
      expect(
        find.text(
          '2 movimientos pendientes de sincronizar. Se reintentará automáticamente.',
          skipOffstage: false,
        ),
        findsOneWidget,
      );
      // No se desliza, pero sí se abre.
      await tester.drag(find.text('Almuerzo grande'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(find.text('Editar'), findsNothing);
      await tester.tap(find.text('Almuerzo grande'));
      await tester.pumpAndSettle();
      expect(find.text('RUTA /app/transacciones/m1'), findsOneWidget);
    });

    testWidgets('al volver la señal, Reintentar los envía y avisa cuántos llegaron', (tester) async {
      final store = storeWith([change('update', 'm1', 'Almuerzo grande'), change('delete', 'm3', 'Taxi')]);
      await _pump(tester, repo, store: store, size: _tall);
      await tester.ensureVisible(find.text('Reintentar'));
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect([for (final s in repo.syncs) '${s.op} ${s.serverId}'], ['update m1', 'delete m3']);
      expect(find.text('Pendientes de sincronizar (2)'), findsNothing);
      expect(find.text('Se sincronizaron 2 movimientos guardados sin conexión.'), findsOneWidget);
    });

    testWidgets('rechazado: el motivo y «Descartar»; conflictos: «Entendido» por fila y «Entendido todos»', (
      tester,
    ) async {
      final store = storeWith([
        change('update', 'm1', 'Almuerzo grande', rejected: 'Monto: Debe ser mayor que 0'),
        change('update', 'm2', 'Salario', resolution: 'server_wins'),
        change('delete', 'm3', 'Taxi', resolution: 'client_wins', removed: true),
      ]);
      // Más alto: con la pista de deslizar arriba, las filas quedan debajo de los tres paneles.
      await _pump(tester, repo, store: store, size: const Size(390, 2000));
      expect(
        find.text('Editar: Almuerzo grande · No se pudo sincronizar: Monto: Debe ser mayor que 0'),
        findsOneWidget,
      );
      // En la lista, la fila del servidor marcada (MovementList.jsx): lo rechazado no la tapa.
      expect(find.bySemanticsLabel(RegExp(r'^Almuerzo, .*No se pudo sincronizar')), findsOneWidget);
      expect(find.text('Conflictos de sincronización (2)'), findsOneWidget);
      expect(find.text('Entendido todos'), findsOneWidget);
      const lost =
          'Tu edición de «Salario» no se aplicó: otro dispositivo lo cambió después. Quedó la versión más reciente.';
      expect(find.text(lost), findsOneWidget);
      expect(find.text('Eliminaste «Taxi», que otro dispositivo había modificado.'), findsOneWidget);
      // La franja: el rechazado y el cambio perdido, con el enlace a Movimientos.
      expect(
        find.textContaining(
          'Un movimiento guardado sin conexión no se pudo sincronizar. Revisar',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          '1 cambio tuyo no se aplicó porque otro dispositivo lo modificó después. Ver detalle',
          findRichText: true,
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(find.bySemanticsLabel('Entendido: $lost'));
      await tester.tap(find.bySemanticsLabel('Entendido: $lost'));
      await tester.pumpAndSettle();
      expect(find.text('Conflictos de sincronización (1)'), findsOneWidget);
      expect(find.text('Entendido todos'), findsNothing);
      expect(
        find.textContaining(
          'Un conflicto de sincronización se resolvió a tu favor. Ver detalle',
          findRichText: true,
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Entendido'));
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Conflictos de sincronización'), findsNothing);

      await tester.tap(find.text('Descartar'));
      await tester.pumpAndSettle();
      expect(find.text('Almuerzo'), findsOneWidget, reason: 'la versión del servidor');
      expect(find.bySemanticsLabel(RegExp(r'No se pudo sincronizar')), findsNothing);
      expect(jsonDecode(store.data['a']!), isEmpty);
    });

    testWidgets('eliminar sin conexión desde la lista: la fila se va y se dice que se borra al volver', (
      tester,
    ) async {
      // Como llegan del servidor: con su versión.
      repo
        ..onList = ((q) async => _pageOf(q, [
          for (final m in _three)
            Movement(
              id: m.id,
              type: m.type,
              amount: m.amount,
              description: m.description,
              source: m.source,
              date: m.date,
              category: m.category,
              updatedAt: DateTime.utc(2026, 11, 20),
            ),
        ]))
        ..onDelete = (_) async => throw const ApiException(code: ApiCodes.network);
      final store = MemoryJsonListStore();
      await _pump(tester, repo, store: store, size: _tall);
      await tester.drag(find.text('Almuerzo'), const Offset(-200, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();
      expect(
        find.text('Eliminado sin conexión: se borra en el servidor al volver internet.'),
        findsOneWidget,
      );
      expect(find.text('Almuerzo'), findsNothing);
      expect(find.text('Eliminar: Almuerzo'), findsOneWidget);
      expect(((jsonDecode(store.data['a']!) as List).single as Map)['op'], 'delete');
    });

    // Como llegan del servidor: con su versión.
    List<Movement> served() => [
      for (final m in _three)
        Movement(
          id: m.id,
          type: m.type,
          amount: m.amount,
          description: m.description,
          source: m.source,
          date: m.date,
          category: m.category,
          updatedAt: DateTime.utc(2026, 11, 20),
        ),
    ];

    Future<void> deleteRow(WidgetTester tester, String description) async {
      // .first: en «Salario» la categoría se llama igual.
      await tester.drag(find.text(description).first, const Offset(-200, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sí, eliminar'));
      await tester.pumpAndSettle();
    }

    testWidgets('con conexión dice cuál se eliminó, también si fue desde el detalle', (tester) async {
      await _pump(tester, repo, size: _tall);
      await deleteRow(tester, 'Taxi');
      expect(find.textContaining('Eliminado: Taxi · \$'), findsOneWidget);
      await tester.tap(find.text('Almuerzo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('RUTA /app/transacciones/m1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Eliminado: Almuerzo · \$'), findsOneWidget);
      expect(find.textContaining('Eliminado: Taxi'), findsNothing, reason: 'un aviso a la vez');
    });

    testWidgets('un aviso a la vez, el último y arriba: lo que llega reemplaza al anterior y no se acumula', (
      tester,
    ) async {
      repo
        ..onList = ((q) async => _pageOf(q, served()))
        ..onDelete = (_) async => throw const ApiException(code: ApiCodes.network);
      await _pump(tester, repo, size: _tall);
      const deleted = 'Eliminado sin conexión: se borra en el servidor al volver internet.';
      const one = 'Se sincronizó 1 movimiento guardado sin conexión.';
      await deleteRow(tester, 'Almuerzo');
      expect(find.text(deleted), findsOneWidget);
      // Como MovementList.jsx: el aviso va antes de lo pendiente.
      expect(
        tester.getTopLeft(find.text(deleted)).dy,
        lessThan(tester.getTopLeft(find.text('Pendientes de sincronizar (1)')).dy),
      );
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text(one), findsOneWidget);
      expect(find.text(deleted), findsNothing, reason: 'el borrado ya llegó');
      await deleteRow(tester, 'Taxi');
      expect(find.text(deleted), findsOneWidget);
      expect(find.text(one), findsNothing);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text(one), findsOneWidget, reason: 'cuenta solo lo de esta vez');
    });

    testWidgets('si ese borrado pierde el conflicto, se quita «Eliminado sin conexión»: la fila volvió', (
      tester,
    ) async {
      repo
        ..onList = ((q) async => _pageOf(q, served()))
        ..onDelete = (_) async => throw const ApiException(code: ApiCodes.network);
      await _pump(tester, repo, size: _tall);
      const deleted = 'Eliminado sin conexión: se borra en el servidor al volver internet.';
      await deleteRow(tester, 'Taxi');
      expect(find.text(deleted), findsOneWidget);
      repo.onSync = (_) async => SyncReply(resolution: 'server_wins', version: served()[2]);
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();
      expect(find.text('No se eliminó «Taxi»: otro dispositivo lo modificó después.'), findsOneWidget);
      expect(find.text('Taxi'), findsOneWidget);
      expect(find.text(deleted), findsNothing);
    });

    testWidgets('al llegar un cambio la fila es la versión del servidor mientras la lista se recarga', (
      tester,
    ) async {
      repo.onList = (q) async => _pageOf(q, served());
      final store = storeWith([change('update', 'm1', 'Almuerzo grande'), change('delete', 'm3', 'Taxi')]);
      await _pump(tester, repo, store: store, size: _tall);
      // La recarga no vuelve (red lenta).
      repo
        ..onList = ((_) => Completer<MovementPage>().future)
        ..onSync = (s) async => SyncReply(
          version: s.op == 'delete'
              ? null
              : Movement(
                  id: 'm1',
                  type: MovementType.expense,
                  amount: 12500,
                  description: 'Almuerzo grande',
                  source: 'manual',
                  date: '2026-11-22',
                  category: 'alimentacion',
                  updatedAt: DateTime.utc(2026, 11, 22, 15),
                ),
        );
      await tester.ensureVisible(find.text('Reintentar'));
      await tester.tap(find.text('Reintentar'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('Se sincronizaron 2 movimientos guardados sin conexión.'), findsOneWidget);
      expect(find.text('Almuerzo grande'), findsOneWidget);
      expect(find.text('Almuerzo'), findsNothing, reason: 'la edición llegó: no vuelve la versión vieja');
      expect(find.text('Taxi'), findsNothing, reason: 'el borrado llegó: la fila no reaparece');
    });

    testWidgets('la línea de resumen cuadra con las filas: cuenta y suma lo que se ve, y sin filas no sale', (
      tester,
    ) async {
      repo
        ..onList = ((q) async => _pageOf(q, served()))
        ..onDelete = (_) async => throw const ApiException(code: ApiCodes.network);
      await _pump(tester, repo, period: _Summary(), size: _tall);
      await deleteRow(tester, 'Taxi');
      expect(
        find.textContaining(RegExp(r'^2 movimientos · gastos \$\s12\.500 · ingresos \$\s700\.000$')),
        findsOneWidget,
      );
      await deleteRow(tester, 'Almuerzo');
      await deleteRow(tester, 'Salario');
      expect(find.text('No hay movimientos en noviembre.'), findsOneWidget);
      expect(find.textContaining('movimiento ·'), findsNothing);
    });

    testWidgets('la franja no cuenta como rechazo lo que se guardó con aviso (cardDropped, dateClamped)', (
      tester,
    ) async {
      final store = MemoryJsonListStore()
        ..data['a'] = jsonEncode([
          {
            ...PendingMovement(localId: 'm-local', input: inputOf, queuedAt: _now).toJson(),
            'rejected': kCardDroppedMessage,
            'cardDropped': true,
          },
          {
            ...change('update', 'm1', 'Almuerzo grande', rejected: kDateClampedMessage).toJson(),
            'applied': true,
          },
        ]);
      await _pump(tester, repo, store: store, size: _tall);
      expect(find.text('Editar: Almuerzo grande · $kDateClampedMessage'), findsOneWidget);
      expect(find.textContaining('no se pud', findRichText: true), findsNothing);
    });
  });

  testWidgets('sin nada en la cola no hay franja', (tester) async {
    await _pump(tester, repo);
    expect(find.textContaining('de sincronizar.'), findsNothing);
    expect(find.textContaining('no se pud', findRichText: true), findsNothing);
  });

  for (final (size, scale) in [(const Size(320, 568), 1.3), (const Size(320, 640), 2.0)]) {
    testWidgets('$size con letra ×$scale: sin desbordes', (tester) async {
      await _pump(tester, repo, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Almuerzo'), 300, scrollable: _list);
      expect(tester.takeException(), isNull);
    });
  }
}
