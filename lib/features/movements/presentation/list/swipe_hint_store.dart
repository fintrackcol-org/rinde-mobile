import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Marca local «la pista de deslizar ya se mostró»: sale una sola vez por instalación.
abstract class SwipeHintStore {
  Future<bool> seen();
  Future<void> markSeen();
}

class SecureSwipeHintStore implements SwipeHintStore {
  const SecureSwipeHintStore([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;
  static const _key = 'rinde.pistaDeslizar';

  @override
  Future<bool> seen() async {
    try {
      return await _storage.read(key: _key) == '1';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> markSeen() async {
    try {
      await _storage.write(key: _key, value: '1');
    } catch (_) {
      // Sin almacenamiento la pista solo sale otra vez.
    }
  }
}

/// En memoria, para pruebas.
class MemorySwipeHintStore implements SwipeHintStore {
  MemorySwipeHintStore({this.isSeen = false});
  bool isSeen;

  @override
  Future<bool> seen() async => isSeen;
  @override
  Future<void> markSeen() async => isSeen = true;
}

final swipeHintStoreProvider = Provider<SwipeHintStore>((ref) => const SecureSwipeHintStore());
