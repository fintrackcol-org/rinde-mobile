import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/storage/guest_keychain.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/account/data/data_consent_store.dart';
import 'package:rinde_mobile/features/entry/application/first_open.dart';
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';

const _ana = Session(
  user: AuthUser(id: 'u1', email: 'ana@rinde.co', name: 'Ana'),
  accessToken: 'a',
  refreshToken: 'r',
);

/// Doble del llavero: guarda por clave y puede quedarse sin responder.
class _Keychain implements FlutterSecureStorage {
  final data = <String, String>{};
  bool locked = false;

  /// Deja leer, pero no escribir ni borrar.
  bool failWrites = false;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final key = invocation.namedArguments[#key] as String?;
    final refuses = locked || (failWrites && !'${invocation.memberName}'.contains('read'));
    Future<T> answer<T>(T Function() run) async => refuses ? throw PlatformException(code: 'locked') : run();
    return switch (invocation.memberName) {
      #read => answer<String?>(() => data[key]),
      #write => answer<void>(() => data[key!] = invocation.namedArguments[#value] as String),
      #delete => answer<void>(() => data.remove(key)),
      #readAll => answer<Map<String, String>>(() => {...data}),
      _ => super.noSuchMethod(invocation),
    };
  }
}

void main() {
  group('lo del invitado va en su propio espacio del llavero', () {
    late _Keychain accounts;
    late _Keychain guest;

    setUp(() {
      accounts = _Keychain();
      guest = _Keychain();
    });

    test('el borrador y la cola del invitado no tocan el de las cuentas, ni al revés', () async {
      final drafts = SecureDraftStore(accounts, guest);
      final queue = SecureJsonListStore('rinde.pendientes.', accounts, guest);
      await drafts.write(anonDraftId, {'v': 2, 'balance': '5000'});
      await queue.write(anonDraftId, ['gasto']);
      await drafts.write('u1', {'v': 2, 'balance': '1'});
      await queue.write('u1', ['otro']);

      expect(guest.data.keys, ['rinde.bienvenida.anon', 'rinde.pendientes.anon']);
      expect(accounts.data.keys, ['rinde.bienvenida.u1', 'rinde.pendientes.u1']);

      // Lo que hace el paquete en el espacio de siempre cuando la llave no cuadra.
      accounts.data.clear();
      expect((await drafts.read(anonDraftId) as Map)['balance'], '5000');
      expect(await queue.read(anonDraftId), ['gasto']);
    });

    test('el espacio del invitado nunca se borra solo', () {
      final options = guestKeychain.aOptions.toMap();
      expect(options['resetOnError'], 'false');
      expect(options['storageNamespace'], 'rinde_invitado');
    });

    test('con el llavero bloqueado avisa que no escribió ni borró, y conserva lo que había', () async {
      final drafts = SecureDraftStore(accounts, guest);
      final queue = SecureJsonListStore('rinde.pendientes.', accounts, guest);
      expect(await drafts.write(anonDraftId, {'v': 2}), isTrue);
      guest.locked = true;

      expect(await drafts.write(anonDraftId, {'v': 2, 'balance': '9'}), isFalse);
      expect(await drafts.clear(anonDraftId), isFalse);
      expect(await drafts.read(anonDraftId), draftUnreadable);
      expect(await queue.clear(anonDraftId), isFalse);
      expect(await queue.read(anonDraftId), isNull);

      guest.locked = false;
      expect(await drafts.read(anonDraftId), {'v': 2});
      expect(await drafts.clear(anonDraftId), isTrue);
      expect(await drafts.read(anonDraftId), isNull);
    });
  });

  group('un borrador que no se puede abrir se aparta sin borrarlo (B04-1, A2)', () {
    late _Keychain accounts;
    late _Keychain guest;
    late SecureDraftStore drafts;
    late SecureJsonListStore queue;
    const cut = '{"v":2,"balance":"50';

    setUp(() {
      accounts = _Keychain();
      guest = _Keychain();
      drafts = SecureDraftStore(accounts, guest);
      queue = SecureJsonListStore('rinde.pendientes.', accounts, guest);
    });

    List<String> aside() => [
      for (final key in guest.data.keys)
        if (key.startsWith('rinde.pendientes.anon.apartada.')) key,
    ];

    test('dañado o de una app más nueva: va tal cual con su cola, y se empieza en blanco', () async {
      for (final raw in [cut, '[1]', '{"v":3,"balance":"5000"}']) {
        guest.data
          ..clear()
          ..['rinde.bienvenida.anon'] = raw
          ..['rinde.pendientes.anon'] = '["gasto de Ana"]';
        expect(await drafts.read(anonDraftId), isNull, reason: raw);
        expect(await drafts.hasDamaged(anonDraftId), isTrue);
        expect(guest.data['rinde.bienvenida.anon.danado'], raw);
        expect(guest.data[aside().single], '["gasto de Ana"]');
        // El invitado siguiente empieza con una cola limpia.
        expect(guest.data.containsKey('rinde.bienvenida.anon'), isFalse);
        expect(await queue.read(anonDraftId), isEmpty);
      }
    });

    test('«Empezar de nuevo» borra la copia y no la cola apartada; con la cola, se va todo', () async {
      guest.data['rinde.bienvenida.anon'] = cut;
      await queue.write(anonDraftId, ['gasto de Ana']);
      await drafts.read(anonDraftId);
      await queue.write(anonDraftId, ['gasto de Bruno']);

      expect(await drafts.clearDamaged(anonDraftId), isTrue);
      expect(await drafts.hasDamaged(anonDraftId), isFalse);
      expect(aside(), hasLength(1));
      expect(await drafts.clearDamaged(anonDraftId, withQueues: true), isTrue);
      expect(aside(), isEmpty);
      expect(await queue.read(anonDraftId), ['gasto de Bruno']);
    });

    test('si no lo deja apartar, no se pierde: queda donde estaba', () async {
      guest.data['rinde.bienvenida.anon'] = cut;
      guest.failWrites = true;
      expect(await drafts.read(anonDraftId), draftUnreadable);
      expect(guest.data, {'rinde.bienvenida.anon': cut});
    });

    test('el de una cuenta se aparta en su espacio y no toca la cola del invitado', () async {
      accounts.data['rinde.bienvenida.u1'] = cut;
      await queue.write(anonDraftId, ['gasto']);
      expect(await drafts.read('u1'), isNull);
      expect(accounts.data, {'rinde.bienvenida.u1.danado': cut});
      expect(await queue.read(anonDraftId), ['gasto']);
    });

    test('al reinstalar se va lo apartado, también si el borrador de ahora tiene dueño', () async {
      final folder = await Directory.systemTemp.createTemp('rinde_apartado');
      addTearDown(() => folder.delete(recursive: true));
      guest.data['rinde.bienvenida.anon'] = cut;
      await queue.write(anonDraftId, ['gasto de Ana']);
      await drafts.read(anonDraftId);
      await drafts.write(anonDraftId, {
        'v': 2,
        'claim': {'userId': 'u1'},
      });
      await queue.write(anonDraftId, ['gasto de u1']);
      await forgetGuestAfterReinstall(
        folder: () async => folder,
        drafts: drafts,
        queue: queue,
        sessions: MemorySessionStorage(),
      );
      expect(guest.data.keys, ['rinde.bienvenida.anon', 'rinde.pendientes.anon']);
    });
  });

  group('primera apertura después de instalar', () {
    late Directory folder;
    late MemoryDraftStore drafts;
    late MemoryJsonListStore queue;
    late MemorySessionStorage sessions;
    late MemoryDataConsentStore consent;

    setUp(() async {
      folder = await Directory.systemTemp.createTemp('rinde_primera');
      drafts = MemoryDraftStore();
      queue = MemoryJsonListStore();
      sessions = MemorySessionStorage(Session.guest());
      consent = MemoryDataConsentStore()
        ..registered = RegisteredConsent(
          email: 'ana@rinde.co',
          version: 'v1',
          locale: 'es',
          expires: DateTime.utc(2026, 12, 31),
        );
      for (final id in [anonDraftId, 'u1']) {
        await drafts.write(id, {'v': 2, 'balance': '5000'});
        await queue.write(id, ['gasto']);
      }
    });
    tearDown(() => folder.delete(recursive: true));

    Future<void> open() => forgetGuestAfterReinstall(
      folder: () async => folder,
      drafts: drafts,
      queue: queue,
      sessions: sessions,
      consent: consent,
    );

    test('borra lo del invitado anterior y no lo de una cuenta', () async {
      await open();
      expect(drafts.data.keys, ['u1']);
      expect(queue.data.keys, ['u1']);
      expect(await sessions.read(), isNull);
      expect(consent.registered, isNull, reason: 'el permiso marcado antes de reinstalar tampoco sirve');
    });

    test('la sesión de una cuenta sigue', () async {
      sessions = MemorySessionStorage(_ana);
      await open();
      expect(await sessions.read(), _ana);
      expect(drafts.data.keys, ['u1']);
    });

    test('en las siguientes aperturas (o al actualizar) no borra nada', () async {
      await open();
      await drafts.write(anonDraftId, {'v': 2, 'balance': '7000'});
      await queue.write(anonDraftId, ['otro gasto']);
      await sessions.write(Session.guest());
      await open();
      expect((await drafts.read(anonDraftId) as Map)['balance'], '7000');
      expect(await queue.read(anonDraftId), ['otro gasto']);
      expect((await sessions.read())?.guest, isTrue);
    });

    test('un borrador que ya tiene dueño se conserva con su cola', () async {
      await drafts.write(anonDraftId, {
        'v': 2,
        'claim': {'userId': 'u1'},
      });
      await open();
      expect(drafts.data.containsKey(anonDraftId), isTrue);
      expect(queue.data.containsKey(anonDraftId), isTrue);
    });

    test('si el llavero no dejó borrar, se intenta otra vez en la próxima apertura', () async {
      queue.failWrites = true;
      await open();
      expect(queue.data.containsKey(anonDraftId), isTrue);
      queue.failWrites = false;
      await open();
      expect(queue.data.containsKey(anonDraftId), isFalse);
    });

    test('si no se puede dejar la marca, no borra nada', () async {
      final blocked = File('${folder.path}/archivo')..createSync();
      await forgetGuestAfterReinstall(
        folder: () async => Directory(blocked.path),
        drafts: drafts,
        queue: queue,
        sessions: sessions,
      );
      expect(drafts.data.containsKey(anonDraftId), isTrue);
      expect(queue.data.containsKey(anonDraftId), isTrue);
    });
  });

  group('lo respondido sin cuenta vence a los 30 días', () {
    late MemoryDraftStore drafts;
    late MemoryJsonListStore queue;

    setUp(() {
      drafts = MemoryDraftStore();
      queue = MemoryJsonListStore();
    });

    Future<bool> expires(Map<String, dynamic> draft, {int days = 30}) async {
      await drafts.write(anonDraftId, {'v': 2, 'updatedAt': '2026-12-01T15:00:00.000Z', ...draft});
      await forgetOldGuestDraft(
        drafts: drafts,
        queue: queue,
        now: () => DateTime.utc(2026, 12, 1, 15).add(Duration(days: days)),
      );
      return !drafts.data.containsKey(anonDraftId);
    }

    test('a los 30 días sí; antes, o si no se sabe cuándo se editó, no', () async {
      expect(await expires({}), isTrue);
      expect(await expires({}, days: 29), isFalse);
      expect(await expires({'updatedAt': null}), isFalse);
      expect(await expires({'updatedAt': 'ayer'}), isFalse);
    });

    test('con una meta o con dueño no se borra; el de una app más nueva queda aparte', () async {
      expect(
        await expires({
          'goal': <String, dynamic>{'name': 'Moto'},
        }),
        isFalse,
      );
      expect(
        await expires({
          'claim': <String, dynamic>{'userId': 'u1'},
        }),
        isFalse,
      );
      await expires({'v': 3});
      expect(await drafts.hasDamaged(anonDraftId), isTrue);
    });

    test('con gastos anotados, o si no se pueden leer, tampoco', () async {
      await queue.write(anonDraftId, ['gasto']);
      expect(await expires({}), isFalse);
      await queue.clear(anonDraftId);
      queue.failReads = true;
      expect(await expires({}), isFalse);
      queue.failReads = false;
      expect(await expires({}), isTrue);
    });
  });
}
