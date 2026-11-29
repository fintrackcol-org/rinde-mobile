import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/account/application/ideas_writer.dart';
import 'package:rinde_mobile/features/account/data/ideas_repository.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/onboarding/data/onboarding_repository.dart' show pendingSourcesProvider;

const _ana = Session(
  user: AuthUser(id: 'ana', email: 'ana@rinde.co'),
  accessToken: 'a',
  refreshToken: 'r',
);

const _idea = Idea(id: 'i1', title: 'Recordarme el arriendo', status: 'planeada', votes: 3, voted: false);

class _FakeIdeas implements IdeasRepository {
  final votes = <(String, bool)>[];
  final sent = <String>[];
  Completer<void>? gate;
  Object? voteError;
  var lists = 0;

  @override
  Future<IdeasBoard> list() async {
    lists++;
    return const IdeasBoard(upcoming: [_idea], done: []);
  }

  @override
  Future<void> send(String title) async => sent.add(title);

  @override
  Future<void> setVote(String id, bool voted) async {
    votes.add((id, voted));
    await gate?.future;
    if (voteError case final e?) throw e;
  }
}

void main() {
  late _FakeIdeas repo;

  Future<ProviderContainer> container({bool welcomePending = false}) async {
    repo = _FakeIdeas();
    final c = ProviderContainer.test(
      overrides: [
        sessionStorageProvider.overrideWithValue(MemorySessionStorage(_ana)),
        ideasRepositoryProvider.overrideWithValue(repo),
        pendingSourcesProvider.overrideWith((ref, _) async => welcomePending),
      ],
    );
    c.listen(sessionControllerProvider, (_, _) {});
    await c.read(sessionControllerProvider.future);
    return c;
  }

  test('dos toques al mismo voto mandan un solo POST y esperan la lista nueva', () async {
    final c = await container();
    repo.gate = Completer<void>();
    final writer = c.read(ideasWriterProvider);

    final first = writer.toggleVote(_idea);
    final second = writer.toggleVote(_idea);
    await Future<void>.delayed(Duration.zero);
    repo.gate!.complete();
    await Future.wait([first, second]);

    expect(repo.votes, [('i1', true)]);
    expect(repo.lists, 1);
  });

  test('una idea ya votada quita el voto (DELETE)', () async {
    final c = await container();
    await c.read(ideasWriterProvider).toggleVote(_idea.withVote(true));
    expect(repo.votes, [('i1', false)]);
  });

  test('en duda no reintenta solo: el error llega y la lista se vuelve a leer', () async {
    final c = await container();
    repo.voteError = const ApiException(code: ApiCodes.timeout);
    await expectLater(c.read(ideasWriterProvider).toggleVote(_idea), throwsA(isA<ApiException>()));
    expect(repo.votes, hasLength(1));
    expect(repo.lists, 1);
  });

  test('con la bienvenida pendiente no se vota ni se envía', () async {
    final c = await container(welcomePending: true);
    final writer = c.read(ideasWriterProvider);
    for (final write in [() => writer.toggleVote(_idea), () => writer.send('Una idea nueva')]) {
      await expectLater(
        write(),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.welcomePending)),
      );
    }
    expect(repo.votes, isEmpty);
    expect(repo.sent, isEmpty);
  });

  test('envía la idea sin espacios sobrantes', () async {
    final c = await container();
    await c.read(ideasWriterProvider).send('  Leer el extracto  ');
    expect(repo.sent, ['Leer el extracto']);
  });

  test('el límite de la idea es el de la API (5 a 120)', () {
    expect(isValidIdea('    abcd  '), isFalse);
    expect(isValidIdea('abcde'), isTrue);
    expect(isValidIdea('a' * 121), isFalse);
  });
}
