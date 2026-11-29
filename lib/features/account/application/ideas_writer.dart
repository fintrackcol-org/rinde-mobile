import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart';
import '../../onboarding/data/onboarding_repository.dart' show pendingSourcesProvider;
import '../data/ideas_repository.dart';

/// GET /ideas de quien está dentro.
final ideasProvider = perAccount<IdeasBoard>((ref) => ref.watch(ideasRepositoryProvider).list());

/// Escrituras de «Lo que viene», con el patrón de CardsWriter:
/// - un solo envío a la vez por operación y cuenta ([_once]): un segundo toque en el mismo voto espera
///   al primero (y a la lista nueva) sin mandar otro;
/// - `_sameAccount` antes de enviar y bienvenida pendiente bloquea toda escritura;
/// - sin reintentos solos: en duda el error llega a la pantalla. Votar y quitar el voto se pueden repetir
///   sin riesgo; una idea en duda no se puede confirmar leyendo (queda en revisión, fuera de la lista).
class IdeasWriter {
  IdeasWriter(this._ref);
  final Ref _ref;
  final _running = <String, Future<Object?>>{};

  IdeasRepository get _repo => _ref.read(ideasRepositoryProvider);

  Future<T> _once<T>(String operation, Future<T> Function() send) {
    final key = '$operation ${_ref.read(accountProvider)?.user.id}';
    return (_running[key] ??= send().whenComplete(() {
          _running.remove(key);
        }))
        as Future<T>;
  }

  Future<void> _welcomeDone() async {
    final pending = _ref.read(pendingSourcesProvider(_ref.read(accountProvider)).future);
    if (await pending.catchError((_) => false)) {
      throw const ApiException(
        code: ApiCodes.welcomePending,
        serverMessage: 'Primero terminemos de guardar tu bienvenida.',
      );
    }
  }

  void _sameAccount(Session? account) {
    if (_ref.read(accountProvider)?.user.id != account?.user.id) {
      throw StateError('Cambió la cuenta antes de enviar');
    }
  }

  /// POST /ideas con el texto sin espacios sobrantes.
  Future<void> send(String title) => _once('idea-send', () async {
    final account = _ref.read(accountProvider);
    await _welcomeDone();
    _sameAccount(account);
    await _repo.send(title.trim());
  });

  /// Pone o quita el voto según cómo estaba [idea], y espera la lista nueva (como `reload()` de la web).
  Future<void> toggleVote(Idea idea) => _once('idea-vote ${idea.id}', () async {
    final account = _ref.read(accountProvider);
    await _welcomeDone();
    _sameAccount(account);
    try {
      await _repo.setVote(idea.id, !idea.voted);
    } finally {
      // También si falló: en duda pudo quedar, y la lista dice cómo quedó.
      if (_ref.read(accountProvider) == account) {
        _ref.invalidate(ideasProvider(account), asReload: true);
        await _ref
            .read(ideasProvider(account).future)
            .catchError((_) => const IdeasBoard(upcoming: [], done: []));
      }
    }
  });
}

final ideasWriterProvider = Provider<IdeasWriter>(IdeasWriter.new);
