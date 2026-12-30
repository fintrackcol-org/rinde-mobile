import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Si la persona silenció a Rin en el Inicio. Se guarda en este teléfono y uno por cuenta: otra cuenta en el
/// mismo teléfono empieza con Rin encendido.
abstract class RinPrefs {
  Future<bool> muted(String userId);

  /// En falso no deja ni la llave: es lo mismo que no haberlo tocado.
  Future<void> setMuted(String userId, bool value);
}

class SecureRinPrefs implements RinPrefs {
  const SecureRinPrefs([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  String _key(String userId) => 'rinde.rinSilenciado.$userId';

  @override
  Future<bool> muted(String userId) async {
    try {
      return await _storage.read(key: _key(userId)) == '1';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> setMuted(String userId, bool value) async {
    try {
      if (value) {
        await _storage.write(key: _key(userId), value: '1');
      } else {
        await _storage.delete(key: _key(userId));
      }
    } catch (_) {
      // Sin almacenamiento dura hasta cerrar la app.
    }
  }
}

/// En memoria, para pruebas.
class MemoryRinPrefs implements RinPrefs {
  final silenced = <String>{};

  @override
  Future<bool> muted(String userId) async => silenced.contains(userId);
  @override
  Future<void> setMuted(String userId, bool value) async =>
      value ? silenced.add(userId) : silenced.remove(userId);
}

final rinPrefsProvider = Provider<RinPrefs>((ref) => const SecureRinPrefs());
