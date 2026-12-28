import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/storage/guest_keychain.dart';
import '../domain/onboarding_draft.dart';

export '../../../core/storage/guest_keychain.dart' show anonDraftId;

/// [DraftStore.read] no pudo leer (p. ej. teléfono bloqueado). No es lo mismo que «no hay borrador»:
/// sobre esto no se escribe ni se borra.
const draftUnreadable = 'borrador ilegible';

/// Dónde vive el BORRADOR LOCAL de la bienvenida. Una clave por usuario (`rinde.bienvenida.<id>`,
/// la misma idea de la web) y cifrado, porque tiene montos de plata. Nunca se registra en logs.
abstract class DraftStore {
  Future<Object?> read(String userId);

  /// false: el llavero no dejó. Lo que dependa de que haya quedado escrito o borrado no sigue (B04-1, A1).
  Future<bool> write(String userId, Map<String, dynamic> draft);
  Future<bool> clear(String userId);
}

class SecureDraftStore implements DraftStore {
  const SecureDraftStore([this._storage = const FlutterSecureStorage(), this._guest = guestKeychain]);
  final FlutterSecureStorage _storage;
  final FlutterSecureStorage _guest;

  FlutterSecureStorage _of(String userId) => userId == anonDraftId ? _guest : _storage;

  String _key(String userId) => 'rinde.bienvenida.$userId';

  @override
  Future<Object?> read(String userId) async {
    final String? raw;
    try {
      raw = await _of(userId).read(key: _key(userId));
    } catch (_) {
      // El llavero no respondió (p. ej. teléfono bloqueado): no se borra lo que no se pudo leer.
      return draftUnreadable;
    }
    try {
      return raw == null ? null : jsonDecode(raw);
    } catch (_) {
      // Dañado: se empieza de cero sin bloquear la app.
      await clear(userId);
      return null;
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
  Future<Object?> read(String userId) async => data[userId] == null ? null : jsonDecode(data[userId]!);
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
}

final draftStoreProvider = Provider<DraftStore>((ref) => const SecureDraftStore());

/// El objetivo que se eligió sin cuenta en este celular; null si no hay o si el borrador no se entiende.
Future<String?> savedGuestGoal(DraftStore store) async {
  final raw = await store.read(anonDraftId);
  if (raw is! Map || OnboardingDraft.isNewer(raw)) return null;
  final goal = raw['improveFirst'];
  return improveFirstOptions.contains(goal) ? goal as String : null;
}
