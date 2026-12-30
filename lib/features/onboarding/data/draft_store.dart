import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/storage/guest_keychain.dart';
import '../../movements/application/movement_saver.dart' show securePendingStore;
import '../domain/onboarding_draft.dart';

export '../../../core/storage/guest_keychain.dart' show anonDraftId;

/// [DraftStore.read] no pudo leer (p. ej. teléfono bloqueado). No es lo mismo que «no hay borrador»:
/// sobre esto no se escribe ni se borra.
const draftUnreadable = 'borrador ilegible';

/// Dónde vive el BORRADOR LOCAL de la bienvenida. Una clave por usuario (`rinde.bienvenida.<id>`,
/// la misma idea de la web) y cifrado, porque tiene montos de plata. Nunca se registra en logs.
abstract class DraftStore {
  /// null: no hay, o no se pudo abrir y se apartó (ver [hasDamaged]).
  Future<Object?> read(String userId);

  /// false: el llavero no dejó. Lo que dependa de que haya quedado escrito o borrado no sigue (B04-1, A1).
  Future<bool> write(String userId, Map<String, dynamic> draft);
  Future<bool> clear(String userId);

  /// Hay una copia apartada: estaba dañada o la escribió una app más nueva (contrato B04-1, A2).
  Future<bool> hasDamaged(String userId);

  /// Borra esa copia. [withQueues]: también los movimientos del invitado que se apartaron con ella.
  Future<bool> clearDamaged(String userId, {bool withQueues = false});
}

/// El borrador, o null si esta app no lo entiende: está dañado o es de una más nueva.
Map<String, dynamic>? _open(String raw) {
  try {
    final draft = jsonDecode(raw);
    return draft is Map<String, dynamic> && !OnboardingDraft.isNewer(draft) ? draft : null;
  } on FormatException {
    return null;
  }
}

String _damaged(String userId) => '$userId.danado';

class SecureDraftStore implements DraftStore {
  const SecureDraftStore([this._storage = const FlutterSecureStorage(), this._guest = guestKeychain]);
  final FlutterSecureStorage _storage;
  final FlutterSecureStorage _guest;

  FlutterSecureStorage _of(String userId) => userId == anonDraftId ? _guest : _storage;

  String _key(String userId) => 'rinde.bienvenida.$userId';

  static final _queue = '${securePendingStore.prefix}$anonDraftId';

  @override
  Future<Object?> read(String userId) async {
    final String? raw;
    try {
      raw = await _of(userId).read(key: _key(userId));
    } catch (_) {
      // El llavero no respondió (p. ej. teléfono bloqueado): no se borra lo que no se pudo leer.
      return draftUnreadable;
    }
    if (raw == null) return null;
    if (_open(raw) case final draft?) return draft;
    return await _setAside(userId, raw) ? null : draftUnreadable;
  }

  /// Puede ser el único ejemplar: se aparta tal cual en vez de borrarlo. Con el del invitado se aparta su
  /// cola, que no se sabe de quién era: ni se muestra ni pasa a una cuenta. El original se borra de último,
  /// para que un corte a la mitad se repita al abrir otra vez.
  Future<bool> _setAside(String userId, String raw) async {
    final store = _of(userId);
    try {
      await store.write(key: _key(_damaged(userId)), value: raw);
      if (userId == anonDraftId) {
        if (await store.read(key: _queue) case final queue?) {
          await store.write(key: '$_queue.apartada.${DateTime.now().toIso8601String()}', value: queue);
          await store.delete(key: _queue);
        }
      }
      await store.delete(key: _key(userId));
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hasDamaged(String userId) async {
    try {
      return await _of(userId).read(key: _key(_damaged(userId))) != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> clearDamaged(String userId, {bool withQueues = false}) async {
    final store = _of(userId);
    try {
      await store.delete(key: _key(_damaged(userId)));
      if (withQueues && userId == anonDraftId) {
        for (final key in (await store.readAll()).keys) {
          if (key.startsWith('$_queue.apartada.')) await store.delete(key: key);
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> write(String userId, Map<String, dynamic> draft) async {
    try {
      await _of(userId).write(key: _key(userId), value: jsonEncode(draft));
      return true;
    } catch (_) {
      // Si el llavero falla, las respuestas siguen en memoria mientras la app esté abierta.
      return false;
    }
  }

  @override
  Future<bool> clear(String userId) async {
    try {
      await _of(userId).delete(key: _key(userId));
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// En memoria, para pruebas.
class MemoryDraftStore implements DraftStore {
  final data = <String, String>{};
  int writes = 0;

  /// Simula un llavero que no deja escribir ni borrar.
  bool failing = false;

  @override
  Future<Object?> read(String userId) async {
    final raw = data[userId];
    if (raw == null) return null;
    if (_open(raw) case final draft?) return draft;
    data[_damaged(userId)] = data.remove(userId)!;
    return null;
  }

  @override
  Future<bool> write(String userId, Map<String, dynamic> draft) async {
    if (failing) return false;
    writes++;
    data[userId] = jsonEncode(draft);
    return true;
  }

  @override
  Future<bool> clear(String userId) async {
    if (failing) return false;
    data.remove(userId);
    return true;
  }

  @override
  Future<bool> hasDamaged(String userId) async => data.containsKey(_damaged(userId));

  @override
  Future<bool> clearDamaged(String userId, {bool withQueues = false}) => clear(_damaged(userId));
}

final draftStoreProvider = Provider<DraftStore>((ref) => const SecureDraftStore());

/// El objetivo que se eligió sin cuenta en este celular; null si no hay o si el borrador no se entiende.
Future<String?> savedGuestGoal(DraftStore store) async {
  final raw = await store.read(anonDraftId);
  if (raw is! Map) return null;
  final goal = raw['improveFirst'];
  return improveFirstOptions.contains(goal) ? goal as String : null;
}
