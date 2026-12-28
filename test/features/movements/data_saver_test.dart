import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/cards/application/cards_providers.dart';
import 'package:rinde_mobile/features/cards/data/cards_repository.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/movements/application/movement_saver.dart';
import 'package:rinde_mobile/features/movements/application/movements_controller.dart';
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/movements/data/movements_repository.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';

import '../../support/fake_cards_repository.dart';
import '../../support/fake_movements_repository.dart';

const _ana = Session(
  user: AuthUser(id: 'a', email: 'ana@rinde.co', name: 'Ana'),
  accessToken: 'a',
  refreshToken: 'r',
);
const _beto = Session(
  user: AuthUser(id: 'b', email: 'beto@rinde.co', name: 'Beto'),
  accessToken: 'b',
  refreshToken: 's',
);

class _Sessions extends SessionController {
  @override
  Future<SessionState> build() => SynchronousFuture(const SessionState(session: _ana));

  void enter(Session? session) => state = AsyncData(SessionState(session: session));
}

const _offline = ApiException(code: ApiCodes.network);

/// La versión del servidor que se abre para editar (su `updatedAt`, con milisegundos).
final _base = DateTime.utc(2026, 11, 20, 15, 0, 0, 123);
final _later = DateTime.utc(2026, 11, 22, 15);

/// Como lo devuelve el servidor: con su versión.
Movement _served(
  String id, {
  String description = 'Café',
  num amount = 1000,
  DateTime? updatedAt,
  MovementCard? card,
  bool deleted = false,
}) => Movement(
  id: id,
  type: MovementType.expense,
  amount: amount,
  description: description,
  source: 'manual',
  date: '2026-11-20',
  category: 'alimentacion',
  updatedAt: updatedAt ?? _base,
  card: card,
  deleted: deleted,
);

/// Un llavero que puede quedarse escribiendo (como SecureJsonListStore) hasta que se abre [gate].
class _GatedStore extends MemoryJsonListStore {
  Completer<void>? gate;

  @override
  Future<void> write(String userId, List<Object?> items) async {
    await gate?.future;
    await super.write(userId, items);
  }
}

/// Lo que manda el formulario al editar [m].
MovementInput _edit(Movement m, {String? description, num? amount, String? category}) => MovementInput(
  type: m.type,
  amount: amount ?? m.amount,
  description: description ?? m.description,
  date: m.date,
  category: category ?? m.category,
  card: m.card?.id,
);

void main() {
  late FakeMovementsRepository repo;
  late FakeCardsRepository cards;
  late MemoryJsonListStore store;
  late ProviderContainer c;
  var now = DateTime(2026, 11, 22, 10);

  setUp(() {
    now = DateTime(2026, 11, 22, 10);
    repo = FakeMovementsRepository();
    cards = FakeCardsRepository();
    store = _GatedStore();
    c = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        sessionControllerProvider.overrideWith(_Sessions.new),
        movementsRepositoryProvider.overrideWithValue(repo),
        cardsRepositoryProvider.overrideWithValue(cards),
        pendingStoreProvider.overrideWithValue(store),
        clockProvider.overrideWithValue(() => now),
      ],
    );
  });

  void enter(Session? session) => (c.read(sessionControllerProvider.notifier) as _Sessions).enter(session);
  MovementSaver saver() => c.read(movementSaverProvider);
  PendingMovements queue() => c.read(pendingMovementsProvider.notifier);
  Future<PendingState> pending() => c.read(pendingMovementsProvider.future);
  List<Object?> saved(String userId) => store.data[userId] == null ? [] : jsonDecode(store.data[userId]!);

  test('localId: m- y 128 bits en hexadecimal, distinto cada vez', () {
    final id = MovementSaver.newLocalId();
    expect(id, matches(RegExp(r'^m-[0-9a-f]{32}$')));
    expect(MovementSaver.newLocalId(), isNot(id));
  });

  test('create manda el localId y un reintento del mismo borrador manda el mismo', () async {
    repo.onCreate = (_, _) async => throw const ApiException(code: 'INTERNAL_ERROR', status: 500);
    final localId = MovementSaver.newLocalId();
    await expectLater(saver().create(inputOf, localId: localId), throwsA(isA<ApiException>()));
    repo.onCreate = (input, id) async => movementOf('srv-$id');
    final created = await saver().create(inputOf, localId: localId);
    expect(repo.localIds, [localId, localId]);
    expect(created.pending, isFalse);
    // Un 500 no entra a la cola.
    expect((await pending()).items, isEmpty);
  });

  for (final code in [ApiCodes.network, ApiCodes.timeout]) {
    test('sin conexión ($code): queda en la cola guardada y vuelve como pendiente', () async {
      repo.onCreate = (_, _) async => throw ApiException(code: code);
      final result = await saver().create(inputOf, localId: 'm-1');
      expect(result.pending, isTrue);
      expect(result.localId, 'm-1');
      expect(result.amount, 12500);
      expect((await pending()).movements.single.id, 'm-1');
      expect(saved('a'), hasLength(1));
      expect((saved('a').single as Map)['localId'], 'm-1');
    });
  }

  test('reintentar el mismo borrador sin conexión no lo duplica en la cola', () async {
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-1');
    await saver().create(inputOf, localId: 'm-1');
    expect((await pending()).items, hasLength(1));
  });

  test('tope de 50: el 51 no se guarda y sale el error de red', () async {
    repo.onCreate = (_, _) async => throw _offline;
    for (var i = 0; i < kMaxPendingMovements; i++) {
      await saver().create(inputOf, localId: 'm-$i');
    }
    await expectLater(
      saver().create(inputOf, localId: 'm-extra'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.network)),
    );
    expect(saved('a'), hasLength(kMaxPendingMovements));
  });

  test('si no se pudo leer la cola guardada no se escribe encima', () async {
    store.data['a'] = jsonEncode([
      {'localId': 'm-viejo', 'input': inputOf.toJson(), 'queuedAt': '2026-11-21T00:00:00.000Z'},
    ]);
    store.failReads = true;
    repo.onCreate = (_, _) async => throw _offline;
    await expectLater(saver().create(inputOf, localId: 'm-1'), throwsA(isA<ApiException>()));
    expect((saved('a').single as Map)['localId'], 'm-viejo');
  });

  test('la cola es de cada usuario y sobrevive a reabrir', () async {
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-ana');
    enter(_beto);
    expect((await pending()).items, isEmpty);
    await saver().create(inputOf, localId: 'm-beto');
    expect([for (final p in saved('b')) (p as Map)['localId']], ['m-beto']);
    enter(_ana);
    expect([for (final p in (await pending()).items) p.localId], ['m-ana']);
  });

  test('con pendientes, la cola se reintenta sola sin tocar nada (se vio en un teléfono real)', () async {
    final before = PendingMovements.retryEvery;
    PendingMovements.retryEvery = const Duration(milliseconds: 20);
    addTearDown(() => PendingMovements.retryEvery = before);
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-1');
    expect((await pending()).items, hasLength(1));
    // Vuelve la señal: nadie toca «Reintentar» ni cambia de pantalla.
    repo.onCreate = (input, id) async => movementOf('srv-$id');
    repo.localIds.clear();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(repo.localIds, ['m-1'], reason: 'un solo envío, con el mismo localId');
    expect((await pending()).items, isEmpty);
  });

  test('lo del invitado no se reintenta por tiempo: no tiene adónde subirlo', () async {
    final before = PendingMovements.retryEvery;
    PendingMovements.retryEvery = const Duration(milliseconds: 20);
    addTearDown(() => PendingMovements.retryEvery = before);
    enter(Session.guest());
    repo.onCreate = (_, _) async => throw const ApiException(code: ApiCodes.guestNoBackend);
    await saver().create(inputOf, localId: 'm-1');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(repo.localIds, ['m-1'], reason: 'solo el intento de anotarlo');
    expect(saved('anon'), hasLength(1));
  });

  test(
    'tras enviar lo pendiente, los nombres de categorías que fallaron sin señal se vuelven a pedir',
    () async {
      final account = c.read(accountProvider);
      repo.onCategories = () async => throw _offline;
      final sub = c.listen(movementCategoriesProvider(account), (_, _) {});
      addTearDown(sub.close);
      await expectLater(c.read(movementCategoriesProvider(account).future), throwsA(anything));
      repo.onCreate = (_, _) async => throw _offline;
      await saver().create(inputOf, localId: 'm-1');
      repo.onCategories = () async => const CategoryLists(
        expense: [CategoryOption(key: 'otros', name: 'Otros')],
        income: [],
      );
      repo.onCreate = (input, id) async => movementOf('srv-$id');
      expect(await c.read(pendingMovementsProvider.notifier).retryPending(), 1);
      expect((await c.read(movementCategoriesProvider(account).future)).names['otros'], 'Otros');
    },
  );

  test(
    'retryPending manda pendingMs: cuánto esperó en la cola, con el reloj del teléfono (RIN-011)',
    () async {
      repo.onCreate = (_, _) async => throw _offline;
      await saver().create(inputOf, localId: 'm-1');
      now = now.add(const Duration(minutes: 90));
      repo.onCreate = (input, id) async => movementOf('srv-$id');
      expect(await queue().retryPending(), 1);
      expect(repo.pendingMsOf['m-1'], const Duration(minutes: 90).inMilliseconds);
    },
  );

  test('un pendiente dañado no se borra en silencio: sigue guardado al escribir la cola', () async {
    store.data['a'] = jsonEncode([
      {'localId': 'm-roto', 'queuedAt': 'no-es-fecha'},
    ]);
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-1');
    expect((await pending()).damaged, hasLength(1));
    expect([for (final p in saved('a')) (p as Map)['localId']], containsAll(['m-1', 'm-roto']));
  });

  test('retryPending: confirma con el mismo localId y vacía la cola', () async {
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-1');
    await saver().create(inputOf, localId: 'm-2');
    repo.onCreate = (input, id) async => movementOf('srv-$id');
    repo.localIds.clear();
    expect(await c.read(pendingMovementsProvider.notifier).retryPending(), 2);
    expect(repo.localIds, ['m-1', 'm-2']);
    expect((await pending()).items, isEmpty);
    expect(saved('a'), isEmpty);
  });

  test('retryPending: un 4xx sale de la cola con el mensaje del servidor; un error de red detiene', () async {
    repo.onCreate = (_, _) async => throw _offline;
    for (final id in ['m-1', 'm-2', 'm-3']) {
      await saver().create(inputOf, localId: id);
    }
    repo.onCreate = (input, id) async => switch (id) {
      'm-1' => throw const ApiException(
        code: ApiCodes.validation,
        status: 422,
        fields: {'date': 'La fecha no puede ser futura'},
      ),
      _ => throw _offline,
    };
    expect(await c.read(pendingMovementsProvider.notifier).retryPending(), 0);
    final state = await pending();
    expect([for (final p in state.items) p.localId], ['m-2', 'm-3']);
    expect(state.rejected.single.movement.localId, 'm-1');
    expect(state.rejected.single.message, 'La fecha no puede ser futura');
    expect(repo.localIds.where((id) => id == 'm-3'), hasLength(1)); // solo el envío original
  });

  test('un rechazado sigue guardado al reabrir, no se reenvía, y «Descartar» lo borra', () async {
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-1');
    repo.onCreate = (_, _) async => throw const ApiException(code: ApiCodes.validation, status: 422);
    await c.read(pendingMovementsProvider.notifier).retryPending();
    c.invalidate(pendingMovementsProvider); // como cerrar y reabrir la app
    final reopened = await pending();
    expect(reopened.items, isEmpty);
    expect(reopened.rejected.single.movement.localId, 'm-1');
    final sent = repo.localIds.length;
    await c.read(pendingMovementsProvider.notifier).retryPending();
    expect(repo.localIds, hasLength(sent));
    await c.read(pendingMovementsProvider.notifier).discardRejected('m-1');
    expect(saved('a'), isEmpty);
  });

  test('si la cuenta cambia mientras va el envío, el gasto no entra en la cola de la otra', () async {
    await pending();
    repo.onCreate = (_, _) async {
      enter(_beto);
      throw _offline;
    };
    await expectLater(saver().create(inputOf, localId: 'm-1'), throwsA(isA<ApiException>()));
    expect(saved('b'), isEmpty);
    expect(saved('a'), isEmpty);
  });

  test('retryPending: 401 y 429 no descartan el movimiento', () async {
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-1');
    for (final status in [401, 429]) {
      repo.onCreate = (_, _) async => throw ApiException(code: 'X', status: status);
      await c.read(pendingMovementsProvider.notifier).retryPending();
      expect((await pending()).items, hasLength(1));
    }
  });

  test('crear con éxito un borrador que estaba en la cola lo saca de ella', () async {
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-1');
    repo.onCreate = (input, id) async => movementOf('srv-$id');
    await saver().create(inputOf, localId: 'm-1');
    expect((await pending()).items, isEmpty);
  });

  test('editar y borrar sin la versión del servidor (from) necesitan conexión: no hay cola', () async {
    repo.onUpdate = (_, _) async => throw _offline;
    repo.onDelete = (_) async => throw _offline;
    await expectLater(saver().update('x', inputOf), throwsA(isA<ApiException>()));
    await expectLater(saver().delete('x'), throwsA(isA<ApiException>()));
    expect((await pending()).items, isEmpty);
  });

  test('borrar: un 404 (ya estaba borrado) cuenta como hecho; otro error no', () async {
    repo.onDelete = (_) async => throw const ApiException(code: 'NOT_FOUND', status: 404);
    await saver().delete('x');
    repo.onDelete = (_) async => throw const ApiException(code: 'INTERNAL_ERROR', status: 500);
    await expectLater(saver().delete('x'), throwsA(isA<ApiException>()));
  });

  test('tras guardar se recarga la lista y se invalida el detalle', () async {
    c.listen(movementsControllerProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    c.listen(movementDetailProvider((_ana, 'x')), (_, _) {});
    await c.read(movementDetailProvider((_ana, 'x')).future);
    repo.calls.clear();
    await saver().update('x', inputOf);
    await c.read(movementDetailProvider((_ana, 'x')).future);
    await Future<void>.delayed(Duration.zero);
    expect(repo.calls, containsAll(['update x', 'list 1', 'get x']));
  });

  test('los pendientes salen primero en la lista, si cumplen los filtros', () async {
    repo.onList = (q) async => MovementPage(items: [movementOf('s1')], page: 1, pageSize: 20, total: 1);
    c.listen(movementsControllerProvider, (_, _) {});
    repo.onCreate = (_, _) async => throw _offline;
    await saver().create(inputOf, localId: 'm-1');
    await Future<void>.delayed(Duration.zero);
    expect([for (final m in c.read(movementsControllerProvider).items) m.id], ['m-1', 's1']);
    expect(c.read(movementsControllerProvider).items.first.pending, isTrue);
    await c
        .read(movementsControllerProvider.notifier)
        .setQuery(const MovementQuery(type: MovementType.income));
    expect([for (final m in c.read(movementsControllerProvider).items) m.id], ['s1']);
  });

  group('editar y borrar sin conexión (paridad nº 25)', () {
    final s1 = _served('s1');

    setUp(() {
      repo.onUpdate = (_, _) async => throw _offline;
      repo.onDelete = (_) async => throw _offline;
      repo.onSync = (_) async => throw _offline;
    });

    test(
      'editar sin conexión: queda en la cola con lo cambiado, la versión base y la vista previa',
      () async {
        final preview = await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
        expect((preview.pending, preview.id, preview.description), (true, 's1', 'Almuerzo'));
        final state = await pending();
        final change = state.changes.single;
        expect((change.op, change.serverId, change.since, change.name), ('update', 's1', _base, 'Café'));
        expect(change.changes, {'description': 'Almuerzo'});
        expect(change.waiting, isTrue);
        expect(state.waitingCount, 1);
        expect(state.view(s1)?.description, 'Almuerzo', reason: 'la fila se ve como quedará');
        expect((saved('a').single as Map)['op'], 'update');
        expect(repo.syncs, isEmpty, reason: 'sin red no se intentó nada más');
      },
    );

    test(
      'la vista previa de un vinculado editado sin conexión sigue vinculada (sin borrar ni cambiar su plata)',
      () async {
        final linked = Movement(
          id: 's1',
          type: MovementType.expense,
          amount: 1000,
          description: 'Café',
          source: 'manual',
          date: '2026-11-20',
          category: 'alimentacion',
          updatedAt: _base,
          link: const MovementLink(kind: 'vaca_contribution', parentId: 'v1'),
        );
        final preview = await saver().update('s1', _edit(linked, description: 'Paseo'), from: linked);
        expect(
          (preview.pending, preview.link?.kind, preview.link?.parentId),
          (true, 'vaca_contribution', 'v1'),
        );
        expect((await pending()).view(linked)?.link?.kind, 'vaca_contribution');
      },
    );

    test('dos ediciones del mismo se juntan en una: nada se duplica', () async {
      final first = await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      now = now.add(const Duration(minutes: 5));
      // Primero intenta enviar la que esperaba; sigue sin red y la nueva va en la misma entrada.
      final second = await saver().update('s1', _edit(first, amount: 2000), from: first);
      expect((second.description, second.amount), ('Almuerzo', 2000));
      expect(repo.syncs, hasLength(1));
      final change = (await pending()).changes.single;
      expect(change.changes, {'description': 'Almuerzo', 'amount': 2000});
      expect(change.since, _base, reason: 'la versión base no cambia');
      expect(change.updatedAt, now);
      expect(saved('a'), hasLength(1));
    });

    test('al volver la señal se envía por /sync/batch contra la versión base y sale de la cola', () async {
      await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      final queued = (await pending()).changes.single;
      repo.onSync = (_) async => SyncReply(
        version: _served('s1', description: 'Almuerzo', updatedAt: _later),
      );
      repo.calls.clear();
      expect(await queue().retryPending(), 1);
      final sent = repo.syncs.single;
      expect(
        (sent.op, sent.localId, sent.serverId, sent.since, sent.updatedAt),
        ('update', queued.localId, 's1', _base, now),
      );
      expect(sent.changes, {'description': 'Almuerzo'});
      expect(
        repo.calls.where((call) => call.startsWith('update')),
        isEmpty,
        reason: 'nunca reintenta el PUT',
      );
      expect((await pending()).changes, isEmpty);
      expect(saved('a'), isEmpty);
    });

    test('borrar sin conexión: queda en la cola, quita las ediciones y otro borrado no lo duplica', () async {
      final preview = await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      expect(await saver().delete('s1', from: preview), isTrue);
      expect(await saver().delete('s1', from: preview), isTrue);
      final state = await pending();
      final change = state.changes.single;
      expect((change.op, change.since, change.name, change.changes), ('delete', _base, 'Café', null));
      expect(state.view(s1), isNull, reason: 'en la lista ya no se ve');
      expect(saved('a'), hasLength(1));

      repo.onSync = (_) async => const SyncReply();
      expect(await queue().retryPending(), 1);
      expect(repo.syncs.last.op, 'delete');
      expect(repo.syncs.last.changes, isNull);
      expect((await pending()).changes, isEmpty);
    });

    test('editar o borrar un nuevo que aún no subió no entra a la cola: sale el error de red', () async {
      repo.onCreate = (_, _) async => throw _offline;
      final fresh = await saver().create(inputOf, localId: 'm-1');
      await expectLater(
        saver().update(fresh.id, _edit(fresh, description: 'Otra'), from: fresh),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.network)),
      );
      await expectLater(saver().delete(fresh.id, from: fresh), throwsA(isA<ApiException>()));
      final state = await pending();
      expect(state.changes, isEmpty);
      expect(state.items.single.input.description, 'Almuerzo', reason: 'el nuevo sigue igual');
    });

    test(
      'conflicto: server_wins y client_wins quedan como aviso, no se reenvían y «Entendido» los quita',
      () async {
        await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
        expect(await saver().delete('s2', from: _served('s2', description: 'Pan')), isTrue);
        repo.onSync = (sync) async => sync.serverId == 's1'
            ? SyncReply(
                resolution: 'server_wins',
                version: _served('s1', description: 'Desayuno', updatedAt: _later),
              )
            : SyncReply(resolution: 'client_wins', version: _served('s2', deleted: true));
        expect(await queue().retryPending(), 0, reason: 'un conflicto no es una confirmación');
        final state = await pending();
        expect(
          [for (final c in state.changes) (c.serverId, c.resolution, c.removed)],
          [('s1', 'server_wins', false), ('s2', 'client_wins', true)],
        );
        expect(state.waitingCount, 0);
        expect(state.view(s1), same(s1), reason: 'la fila muestra la versión del servidor');
        await queue().retryPending();
        expect(repo.syncs, hasLength(2));
        c.invalidate(pendingMovementsProvider);
        expect(
          (await pending()).changes.first.resolution,
          'server_wins',
          reason: 'al reabrir sigue el aviso',
        );
        await queue().discardRejected((await pending()).changes.first.localId);
        expect([for (final c in (await pending()).changes) c.serverId], ['s2']);
        await queue().dismissConflicts();
        expect(saved('a'), isEmpty);
      },
    );

    test(
      'rechazo: otro 422 queda con «Monto: …», no se reenvía, no tapa la del servidor y «Descartar» lo quita',
      () async {
        await saver().update('s1', _edit(s1, amount: 0), from: s1);
        repo.onSync = (_) async => throw const ApiException(
          code: ApiCodes.validation,
          status: 422,
          fields: {'operations[0].transaction.amount': 'Debe ser mayor que 0'},
        );
        expect(await queue().retryPending(), 0);
        final change = (await pending()).changes.single;
        expect(change.rejected, 'Monto: Debe ser mayor que 0');
        expect((change.waiting, change.open), (false, true));
        // Como la web con conexión: la fila es la del servidor, marcada, hasta descartarlo.
        expect((await pending()).view(s1), same(s1));
        expect((await pending()).openChangeOf('s1'), same(change));
        await queue().retryPending();
        expect(repo.syncs, hasLength(1));
        await queue().discardRejected(change.localId);
        expect((await pending()).openChangeOf('s1'), isNull);
        expect(saved('a'), isEmpty);
      },
    );

    test('422 solo por la categoría: se reenvía una vez sin ella y la IA la sugiere', () async {
      await saver().update('s1', _edit(s1, category: 'mascotas'), from: s1);
      repo.onSync = (sync) async {
        if (sync.changes?['category'] != null) {
          throw const ApiException(
            code: ApiCodes.validation,
            status: 422,
            fields: {'operations[0].transaction.category': 'No es una categoría de gasto del catálogo'},
          );
        }
        return const SyncReply();
      };
      expect(await queue().retryPending(), 1);
      expect(
        [for (final s in repo.syncs) s.changes],
        [
          {'category': 'mascotas'},
          {'category': null},
        ],
      );
      expect((await pending()).changes, isEmpty);
    });

    test('sin red, 401, 429, 5xx o respuesta ilegible: el cambio se queda en espera', () async {
      await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      for (final Object error in [
        _offline,
        const ApiException(code: 'UNAUTHORIZED', status: 401),
        const ApiException(code: ApiCodes.rateLimited, status: 429),
        const ApiException(code: 'INTERNAL_ERROR', status: 500),
        const ContractException('ilegible'),
      ]) {
        repo.onSync = (_) async => throw error;
        expect(await queue().retryPending(), 0);
        expect((await pending()).changes.single.waiting, isTrue, reason: '$error');
      }
    });

    test(
      'si la cuenta cambia mientras va el envío, la respuesta no se aplica y sigue para su dueño',
      () async {
        await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
        repo.onSync = (_) async {
          enter(_beto);
          return const SyncReply();
        };
        await queue().retryPending();
        expect((saved('a').single as Map)['op'], 'update');
        expect(saved('b'), isEmpty);
        enter(_ana);
        expect((await pending()).changes.single.waiting, isTrue);
      },
    );

    test('si la cuenta cambia mientras va la edición directa, no entra en la cola de la otra', () async {
      await pending();
      repo.onUpdate = (_, _) async {
        enter(_beto);
        throw _offline;
      };
      await expectLater(
        saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1),
        throwsA(isA<ApiException>()),
      );
      expect(saved('a'), isEmpty);
      expect(saved('b'), isEmpty);
    });

    test(
      'un cambio que llega mientras se envía otro va aparte y se compara contra la versión nueva',
      () async {
        await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
        final reply = Completer<SyncReply>();
        repo.onSync = (_) => reply.future;
        final retry = queue().retryPending();
        await pumpEventQueue();
        expect(repo.syncs, hasLength(1));
        // Si se juntara con la que va en camino, la respuesta la borraría con el cambio nuevo adentro.
        final preview = (await pending()).changes.single.preview;
        expect(await queue().queueUpdate(preview, {'amount': 2000}, preview), isTrue);
        expect((await pending()).changes, hasLength(2));
        reply.complete(
          SyncReply(
            version: _served('s1', description: 'Almuerzo', updatedAt: _later),
          ),
        );
        expect(await retry, 1);
        final left = (await pending()).changes.single;
        expect(left.changes, {'amount': 2000});
        expect(left.since, _later, reason: 'si no, chocaría contra el propio cambio');
        repo.onSync = (_) async => const SyncReply();
        expect(await queue().retryPending(), 1);
        expect(repo.syncs.last.since, _later);
      },
    );

    test('primero la cola: con señal, la edición que esperaba se envía antes que la nueva', () async {
      final first = await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      repo.onSync = (_) async => SyncReply(
        version: _served('s1', description: 'Almuerzo', updatedAt: _later),
      );
      repo.onUpdate = (id, input) async => _served(id, description: input.description, amount: input.amount);
      repo.calls.clear();
      final saved = await saver().update('s1', _edit(first, amount: 2000), from: first);
      expect(saved.pending, isFalse);
      expect(repo.calls.where((call) => call.startsWith('sync') || call.startsWith('update')), [
        'sync update s1',
        'update s1',
      ]);
      expect((await pending()).changes, isEmpty);
    });

    test('un cambio directo que sí llega quita el rechazado de ese movimiento', () async {
      final preview = await saver().update('s1', _edit(s1, amount: 0), from: s1);
      repo.onSync = (_) async => throw const ApiException(code: ApiCodes.validation, status: 422);
      await queue().retryPending();
      expect((await pending()).changes.single.rejected, isNotNull);
      repo.onUpdate = (id, input) async => _served(id, amount: input.amount);
      await saver().update('s1', _edit(preview, amount: 3000), from: preview);
      expect((await pending()).changes, isEmpty);
    });

    test('tope de 50 compartido con los nuevos; juntar con uno que espera no suma', () async {
      repo.onCreate = (_, _) async => throw _offline;
      for (var i = 0; i < kMaxPendingMovements - 1; i++) {
        await saver().create(inputOf, localId: 'm-$i');
      }
      final first = await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      final s2 = _served('s2');
      await expectLater(
        saver().update('s2', _edit(s2, description: 'Pan'), from: s2),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.network)),
      );
      await expectLater(saver().delete('s2', from: s2), throwsA(isA<ApiException>()));
      await expectLater(saver().create(inputOf, localId: 'm-extra'), throwsA(isA<ApiException>()));
      await saver().update('s1', _edit(first, amount: 2000), from: first);
      expect((await pending()).waitingCount, kMaxPendingMovements);
    });

    test('si no se pudo leer la cola, la edición no se guarda encima y sale el error', () async {
      store.failReads = true;
      await expectLater(
        saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1),
        throwsA(isA<ApiException>()),
      );
      expect(store.data, isEmpty);
    });

    test('en el disco el cambio guarda solo el id de la tarjeta, nunca su nombre ni últimos 4', () async {
      const visa = MovementCard(id: 'c1', name: 'Mi Visa', last4: '4242', deleted: false);
      final withCard = _served('s1', card: visa);
      await saver().update('s1', _edit(withCard, description: 'Almuerzo'), from: withCard);
      expect((await pending()).changes.single.preview.card?.name, 'Mi Visa', reason: 'en memoria');
      final disk = store.data['a']!;
      expect(disk, isNot(contains('Mi Visa')));
      expect(disk, isNot(contains('4242')));
      c.invalidate(pendingMovementsProvider);
      final card = (await pending()).changes.single.preview.card;
      expect((card?.id, card?.name, card?.last4), ('c1', '', ''));
    });

    test('una cola guardada antes de esta versión (sin «op») sigue cargando junto a los cambios', () async {
      store.data['a'] = jsonEncode([
        {'localId': 'm-viejo', 'input': inputOf.toJson(), 'queuedAt': '2026-11-21T00:00:00.000Z'},
        PendingChange(
          op: 'delete',
          localId: 'm-borrar',
          serverId: 's9',
          updatedAt: _later,
          since: _base,
          name: 'Pan',
          preview: _served('s9'),
          queuedAt: _later,
        ).toJson(),
        {'op': 'raro', 'localId': 'm-dañado'},
      ]);
      final state = await pending();
      expect(state.items.single.localId, 'm-viejo');
      expect((state.changes.single.serverId, state.changes.single.since), ('s9', _base));
      expect(state.waitingCount, 2);
    });

    test(
      'cardDropped o dateClamped en una edición: aviso aplicado, no rechazo; la fila es la del servidor',
      () async {
        for (final (code, message) in [
          ('cardDropped', kCardDroppedMessage),
          ('dateClamped', kDateClampedMessage),
        ]) {
          await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
          repo.onSync = (_) async => SyncReply(
            version: _served('s1', updatedAt: _later),
            notices: [code],
          );
          expect(await queue().retryPending(), 1);
          final change = (await pending()).changes.single;
          expect(
            (change.rejected, change.applied, change.waiting, change.open),
            (message, true, false, false),
          );
          expect((await pending()).view(s1), same(s1));
          await queue().discardRejected(change.localId);
          repo.onSync = (_) async => throw _offline;
        }
      },
    );

    test('con solo cambios en espera la cola también se reintenta sola', () async {
      final before = PendingMovements.retryEvery;
      PendingMovements.retryEvery = const Duration(milliseconds: 20);
      addTearDown(() => PendingMovements.retryEvery = before);
      await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      repo.onSync = (_) async => const SyncReply();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(repo.syncs, hasLength(1));
      expect((await pending()).changes, isEmpty);
    });

    test(
      'la lista: la fila editada se ve como quedará (si cumple los filtros) y la borrada no se ve',
      () async {
        final s2 = _served('s2', description: 'Pan');
        repo.onList = (q) async => MovementPage(items: [s1, s2], page: 1, pageSize: 20, total: 2);
        c.listen(movementsControllerProvider, (_, _) {});
        await Future<void>.delayed(Duration.zero);
        await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
        await saver().delete('s2', from: s2);
        await Future<void>.delayed(Duration.zero);
        expect([for (final m in c.read(movementsControllerProvider).rows) m.description], ['Almuerzo']);
        await c.read(movementsControllerProvider.notifier).setQuery(const MovementQuery(search: 'café'));
        expect(c.read(movementsControllerProvider).rows, isEmpty, reason: 'editada ya no coincide');
      },
    );

    const amountRejected = ApiException(
      code: ApiCodes.validation,
      status: 422,
      fields: {'operations[0].transaction.amount': 'Debe ser mayor que 0'},
    );

    test('un rechazado no tapa la versión del servidor ni una edición que sí llegó, ni da la versión base al borrar', () async {
      await saver().update('s1', _edit(s1, amount: 0), from: s1);
      repo.onSync = (_) async => throw amountRejected;
      await queue().retryPending();
      expect((await pending()).view(s1), same(s1), reason: 'la fila es la del servidor, marcada');
      expect((await pending()).openChangeOf('s1')?.rejected, isNotNull, reason: 'sigue el aviso');
      repo.onSync = (_) async => throw _offline;
      await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      final fresh = _served('s1', description: 'Almuerzo', updatedAt: _later);
      repo.onSync = (_) async => SyncReply(version: fresh);
      expect(await queue().retryPending(), 1);
      expect((await pending()).view(fresh)?.description, 'Almuerzo');
      // Borrar después se compara contra la versión que escribió este teléfono, no contra la del rechazado.
      expect(await saver().delete('s1', from: fresh), isTrue);
      final delete = (await pending()).changes.single;
      expect((delete.op, delete.since), ('delete', _later));
    });

    test(
      'editar desde la vista previa de un cambio que el servidor rechazó manda todo lo que se ve',
      () async {
        final w = await saver().update('s1', _edit(s1, description: 'Almuerzo', amount: 0), from: s1);
        repo.onSync = (_) async => throw amountRejected;
        final inputs = <MovementInput>[];
        repo.onUpdate = (id, input) async {
          inputs.add(input);
          return _served(id, description: input.description, amount: input.amount, updatedAt: _later);
        };
        // Vuelve la señal con el formulario abierto sobre la vista previa: W da 422 y luego va el PUT.
        await saver().update('s1', _edit(w, amount: 2000), from: w);
        final from = repo.froms.last;
        // El cuerpo del PUT, como lo arma ApiMovementsRepository.update.
        final body = from == null ? inputs.single.toJson(update: true) : inputs.single.changesFrom(from);
        expect(body, allOf(containsPair('description', 'Almuerzo'), containsPair('amount', 2000)));
        expect((await pending()).changes, isEmpty, reason: 'lo rechazado llegó con el PUT');
      },
    );

    test('y si ese envío completo no llega por falta de red, en la cola queda todo lo que se ve', () async {
      final w = await saver().update('s1', _edit(s1, description: 'Almuerzo', amount: 0), from: s1);
      repo.onSync = (_) async => throw amountRejected;
      await queue().retryPending();
      final again = await saver().update('s1', _edit(w, amount: 2000), from: w);
      expect(again.pending, isTrue);
      expect(
        (await pending()).changes.last.changes,
        allOf(containsPair('description', 'Almuerzo'), containsPair('amount', 2000)),
      );
    });

    test('una edición que se junta mientras arranca un envío no se pierde (llavero lento)', () async {
      final w = await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      final gated = store as _GatedStore;
      final gate = gated.gate = Completer<void>();
      repo.onSync = (_) async => SyncReply(
        version: _served('s1', description: 'Almuerzo', updatedAt: _later),
      );
      // Se junta con W y se queda escribiendo; en ese hueco arranca una pasada.
      final joined = queue().queueUpdate(w, {'amount': 2000}, w);
      await pumpEventQueue();
      final retry = queue().retryPending();
      await pumpEventQueue();
      gated.gate = null;
      gate.complete();
      expect(await joined, isTrue);
      await retry;
      await queue().retryPending();
      expect([for (final s in repo.syncs) s.changes?['amount']], contains(2000));
      expect((await pending()).changes, isEmpty);
    });

    test('una edición que llega mientras se aplica la respuesta de otra va aparte', () async {
      final w = await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      final reply = Completer<SyncReply>();
      repo.onSync = (_) => reply.future;
      final retry = queue().retryPending();
      await pumpEventQueue();
      // Otro cambio tiene la cola escribiendo cuando llega la respuesta de W.
      final gated = store as _GatedStore;
      final gate = gated.gate = Completer<void>();
      final other = queue().queueUpdate(_served('s2'), {'description': 'Pan'}, _served('s2'));
      await pumpEventQueue();
      final joined = queue().queueUpdate(w, {'amount': 2000}, w);
      reply.complete(
        SyncReply(
          version: _served('s1', description: 'Almuerzo', updatedAt: _later),
        ),
      );
      await pumpEventQueue();
      gated.gate = null;
      gate.complete();
      await (other, joined).wait;
      await retry;
      final left = (await pending()).changes.where((c) => c.serverId == 's1').single;
      expect(left.changes, {'amount': 2000});
    });

    test('al reconstruirse la cola (salir y volver) el reintento solo sigue andando', () async {
      final before = PendingMovements.retryEvery;
      PendingMovements.retryEvery = const Duration(milliseconds: 20);
      addTearDown(() => PendingMovements.retryEvery = before);
      await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      c.invalidate(pendingMovementsProvider);
      await pending();
      repo.onSync = (_) async => const SyncReply();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(repo.syncs, isNotEmpty);
      expect((await pending()).changes, isEmpty);
    });

    test(
      'con la versión del servidor, un error que no es de red no entra en la cola: sale el error',
      () async {
        const failed = ApiException(code: 'INTERNAL_ERROR', status: 500);
        repo.onUpdate = (_, _) async => throw failed;
        repo.onDelete = (_) async => throw failed;
        await expectLater(
          saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1),
          throwsA(same(failed)),
        );
        await expectLater(saver().delete('s1', from: s1), throwsA(same(failed)));
        expect((await pending()).changes, isEmpty);
      },
    );

    test('con un borrado en espera, editar sin red no se pone detrás: sale el error', () async {
      expect(await saver().delete('s1', from: s1), isTrue);
      await expectLater(
        saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1),
        throwsA(isA<ApiException>()),
      );
      expect([for (final c in (await pending()).changes) c.op], ['delete']);
    });

    test('tras enviarse lo que esperaba, otro cambio sin red desde la pantalla abierta va contra la versión '
        'que escribió este teléfono (si no, el servidor lo toma por otro dispositivo)', () async {
      final p1 = await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      repo.onSync = (_) async => SyncReply(
        version: _served('s1', description: 'Almuerzo', updatedAt: _later),
      );
      await queue().retryPending();
      repo.onSync = (_) async => throw _offline;
      await saver().update('s1', _edit(p1, amount: 2000), from: p1);
      expect((await pending()).changes.single.since, _later);
      await queue().drop((_) => true);
      expect(await saver().delete('s1', from: p1), isTrue);
      expect((await pending()).changes.single.since, _later);
      // Lo mismo tras un PUT que sí llegó, si la pantalla sigue con la versión de antes.
      await queue().drop((_) => true);
      final put = DateTime.utc(2026, 11, 23);
      repo.onUpdate = (id, input) async => _served(id, amount: input.amount, updatedAt: put);
      await saver().update('s1', _edit(s1, amount: 3000), from: s1);
      repo.onDelete = (_) async => throw _offline;
      expect(await saver().delete('s1', from: s1), isTrue);
      expect((await pending()).changes.single.since, put);
    });

    test('al llegar un cambio, la lista toma la versión del servidor aunque su recarga falle', () async {
      final s2 = _served('s2', description: 'Pan');
      repo.onList = (q) async => MovementPage(items: [s1, s2], page: 1, pageSize: 20, total: 2);
      c.listen(movementsControllerProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      await saver().delete('s2', from: s2);
      final fresh = _served('s1', description: 'Almuerzo', updatedAt: _later);
      repo.onSync = (s) async => SyncReply(version: s.op == 'update' ? fresh : null);
      repo.onList = (_) async => throw _offline;
      expect(await queue().retryPending(), 2);
      await pumpEventQueue();
      expect(c.read(movementsControllerProvider).rows, [same(fresh)]);
    });

    test(
      'tras reabrir la app, editar desde la vista previa de un cambio que se rechaza también manda todo',
      () async {
        await saver().update('s1', _edit(s1, description: 'Almuerzo', amount: 0), from: s1);
        c.invalidate(pendingMovementsProvider);
        final w = (await pending()).view(s1)!;
        repo.onSync = (_) async => throw amountRejected;
        final inputs = <MovementInput>[];
        repo.onUpdate = (id, input) async {
          inputs.add(input);
          return _served(id, description: input.description, amount: input.amount, updatedAt: _later);
        };
        await saver().update('s1', _edit(w, amount: 2000), from: w);
        final from = repo.froms.last;
        final body = from == null ? inputs.single.toJson(update: true) : inputs.single.changesFrom(from);
        expect(body, allOf(containsPair('description', 'Almuerzo'), containsPair('amount', 2000)));
        expect((await pending()).changes, isEmpty);
      },
    );

    test(
      'editar desde la vista previa de OTRO cambio no manda todo ni quita el aviso de un rechazado',
      () async {
        await saver().update('s1', _edit(s1, description: 'Una descripción rechazada'), from: s1);
        repo.onSync = (_) async => throw const ApiException(
          code: ApiCodes.validation,
          status: 422,
          fields: {'operations[0].transaction.description': 'Muy larga'},
        );
        await queue().retryPending();
        repo.onSync = (_) async => throw _offline;
        final w = await saver().update('s1', _edit(s1, amount: 3000), from: s1);
        repo.onSync = (_) async => SyncReply(version: _served('s1', amount: 3000, updatedAt: _later));
        final inputs = <MovementInput>[];
        repo.onUpdate = (id, input) async {
          inputs.add(input);
          return _served(id, amount: input.amount, updatedAt: _later);
        };
        await saver().update('s1', _edit(w, amount: 4000), from: w);
        expect(repo.froms.last, same(w), reason: 'solo lo distinto a lo que se veía');
        expect([for (final c in (await pending()).changes) c.rejected], ['Descripción: Muy larga']);
      },
    );

    test('si se perdió la respuesta de un envío que sí se aplicó, el reenvío cuenta como llegado', () async {
      await saver().update('s1', _edit(s1, description: 'Almuerzo'), from: s1);
      repo.onSync = (_) async => throw const ApiException(code: ApiCodes.timeout);
      await queue().retryPending();
      // El servidor ya la tiene: ve su propio cambio después de la versión base y responde server_wins.
      repo.onSync = (_) async => SyncReply(
        resolution: 'server_wins',
        version: _served('s1', description: 'Almuerzo', updatedAt: _later),
      );
      expect(await queue().retryPending(), 1);
      expect((await pending()).changes, isEmpty, reason: 'no se avisa «no se aplicó»');
    });
  });

  group('tarjeta en la cola (regla cardDropped)', () {
    const withCard = MovementInput(
      type: MovementType.expense,
      amount: 12500,
      description: 'Almuerzo',
      date: '2026-11-21',
      card: 't1',
      installments: 3,
    );

    test(
      'anotar con tarjeta: la app no resta nada; vuelve a pedir las tarjetas (lo usado lo da el servidor)',
      () async {
        final account = c.read(accountProvider);
        c.listen(cardsProvider(account), (_, _) {});
        await c.read(cardsProvider(account).future);
        expect(cards.calls, ['list']);
        await saver().create(withCard, localId: 'm-1');
        await pumpEventQueue();
        expect(cards.calls, ['list', 'list']);
        expect(repo.calls.where((call) => call.startsWith('create')), hasLength(1));
      },
    );

    test(
      'la cola guarda en el disco el id de la tarjeta y las cuotas, nunca su nombre ni últimos 4',
      () async {
        repo.onCreate = (_, _) async => throw _offline;
        await saver().create(withCard, localId: 'm-1', cardName: 'Mi Visa', cardLast4: '4242');
        // Mientras la sesión sigue, la etiqueta vive en memoria.
        expect((await pending()).items.single.toMovement().card?.name, 'Mi Visa');
        final disk = store.data['a']!;
        expect(disk, isNot(contains('Mi Visa')));
        expect(disk, isNot(contains('4242')));
        expect(disk, isNot(contains('cardName')));
        c.invalidate(pendingMovementsProvider);
        final p = (await pending()).items.single;
        expect((p.input.card, p.input.installments), ('t1', 3), reason: 'al reabrir');
        expect(p.toMovement().card?.id, 't1');
      },
    );

    test(
      'la tarjeta ya no existe al reenviar: UNA vez sin tarjeta ni cuotas, mismo localId, y avisa',
      () async {
        repo.onCreate = (_, _) async => throw _offline;
        await saver().create(withCard, localId: 'm-1');
        final sent = <MovementInput>[];
        repo.onCreate = (input, id) async {
          sent.add(input);
          if (input.card != null) {
            throw const ApiException(
              code: ApiCodes.validation,
              status: 422,
              fields: {'card': 'No es una de tus tarjetas'},
            );
          }
          return movementOf('srv-$id');
        };
        expect(await c.read(pendingMovementsProvider.notifier).retryPending(), 1);
        expect(repo.localIds, ['m-1', 'm-1', 'm-1']);
        expect([for (final i in sent) (i.card, i.installments)], [('t1', 3), (null, null)]);
        final state = await pending();
        expect(state.items, isEmpty);
        final notice = state.rejected.single;
        expect(notice.cardDropped, isTrue, reason: 'no es un rechazo: el gasto quedó guardado');
        expect(
          notice.message,
          'Guardamos el gasto sin tarjeta: esa tarjeta ya no existe. Puedes asignarle una al editarlo.',
        );
        // Al reabrir sigue siendo el aviso, y no se reenvía nada.
        c.invalidate(pendingMovementsProvider);
        expect((await pending()).rejected.single.cardDropped, isTrue);
        await c.read(pendingMovementsProvider.notifier).retryPending();
        expect(repo.localIds, hasLength(3));
      },
    );

    test('si el reenvío sin tarjeta también se rechaza, queda como rechazo normal', () async {
      repo.onCreate = (_, _) async => throw _offline;
      await saver().create(withCard, localId: 'm-1');
      repo.onCreate = (input, id) async => throw ApiException(
        code: ApiCodes.validation,
        status: 422,
        fields: input.card != null ? const {'card': 'No es una de tus tarjetas'} : const {'date': 'Futura'},
      );
      await c.read(pendingMovementsProvider.notifier).retryPending();
      final rejected = (await pending()).rejected.single;
      expect((rejected.cardDropped, rejected.message), (false, 'Futura'));
    });
  });
}
