import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/storage/guest_keychain.dart';

/// Una lista JSON por usuario en el almacenamiento seguro (`<prefijo><userId>`). La usan la cola de
/// pendientes y los movimientos de la demostración.
abstract class JsonListStore {
  /// null: el llavero no respondió o el valor está dañado. Quien escribe no debe pisar lo que no
  /// pudo leer.
  Future<List<Object?>?> read(String userId);

  Future<void> write(String userId, List<Object?> items);

  /// Borra la lista de ese usuario (al eliminar su cuenta no queda ni la llave). false: el llavero no dejó.
  Future<bool> clear(String userId);
}

class SecureJsonListStore implements JsonListStore {
  const SecureJsonListStore(
    this.prefix, [
    this._storage = const FlutterSecureStorage(),
    this._guest = guestKeychain,
  ]);

  final String prefix;
  final FlutterSecureStorage _storage;
  final FlutterSecureStorage _guest;

  FlutterSecureStorage _of(String userId) => userId == anonDraftId ? _guest : _storage;

  @override
  Future<List<Object?>?> read(String userId) async {
    try {
      final raw = await _of(userId).read(key: '$prefix$userId');
      if (raw == null) return [];
      final list = jsonDecode(raw);
      return list is List ? list : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String userId, List<Object?> items) =>
      _of(userId).write(key: '$prefix$userId', value: jsonEncode(items));

  @override
  Future<bool> clear(String userId) async {
    try {
      await _of(userId).delete(key: '$prefix$userId');
      return true;
    } catch (_) {
      // Si el llavero falla al borrar, igual se sigue con lo demás.
      return false;
    }
  }
}

/// En memoria, para pruebas. Guarda el JSON, como el almacenamiento real.
class MemoryJsonListStore implements JsonListStore {
  final data = <String, String>{};

  /// Simula un llavero que no responde al leer.
  bool failReads = false;

  /// Simula un llavero que no deja escribir ni borrar.
  bool failWrites = false;

  @override
  Future<List<Object?>?> read(String userId) async {
    if (failReads) return null;
    final raw = data[userId];
    return raw == null ? [] : jsonDecode(raw) as List;
  }

  @override
  Future<void> write(String userId, List<Object?> items) async {
    if (failWrites) throw StateError('El llavero no dejó escribir');
    data[userId] = jsonEncode(items);
  }

  @override
  Future<bool> clear(String userId) async {
    if (failWrites) return false;
    data.remove(userId);
    return true;
  }
}
