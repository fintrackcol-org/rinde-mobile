import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Lo que se marcó al crear la cuenta con correo, antes de tener sesión (contrato E0-15 §5.1, caso 3).
/// Solo existe si se marcó: sin marcar no hay nada que confirmar.
class RegisteredConsent {
  const RegisteredConsent({
    required this.email,
    required this.version,
    required this.locale,
    required this.expires,
  });

  final String email;
  final String version;
  final String locale;
  final DateTime expires;

  /// Lo que dura el enlace para confirmar el correo (VERIFY_TOKEN_HOURS del servidor).
  static const life = Duration(hours: 24);

  static RegisteredConsent? fromJson(Object? json) {
    if (json case {
      'email': final String email,
      'granted': true,
      'version': final String version,
      'locale': final String locale,
      'expira': final String expires,
    }) {
      final at = DateTime.tryParse(expires);
      if (at != null) return RegisteredConsent(email: email, version: version, locale: locale, expires: at);
    }
    return null;
  }

  Map<String, Object> toJson() => {
    'email': email,
    'granted': true,
    'version': version,
    'locale': locale,
    'expira': expires.toUtc().toIso8601String(),
  };
}

/// Lo del permiso de datos que vive en el teléfono, cifrado y aparte del borrador de la bienvenida.
abstract class DataConsentStore {
  /// null: no hay nada, o no se entiende. Lanza si el llavero no responde.
  Future<RegisteredConsent?> readRegistered();
  Future<void> writeRegistered(RegisteredConsent value);

  Future<void> clearRegistered();

  /// «Retiro pendiente» de esa cuenta: la revisión sobre la que se pidió. Lanza si el llavero no responde: no
  /// es lo mismo que no tener uno.
  Future<String?> readWithdrawal(String userId);
  Future<void> writeWithdrawal(String userId, String revision);
  Future<void> clearWithdrawal(String userId);
}

class SecureDataConsentStore implements DataConsentStore {
  const SecureDataConsentStore([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  // El nombre lo fija el contrato B04-1 (A4).
  static const _registered = 'rinde.permiso.pendiente';
  String _withdrawal(String userId) => 'rinde.permiso.retiro.$userId';

  @override
  Future<RegisteredConsent?> readRegistered() async {
    final raw = await _storage.read(key: _registered);
    if (raw == null) return null;
    try {
      return RegisteredConsent.fromJson(jsonDecode(raw));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> writeRegistered(RegisteredConsent value) async {
    try {
      await _storage.write(key: _registered, value: jsonEncode(value.toJson()));
    } catch (_) {
      // Sin almacenamiento no se pregunta al entrar: el permiso se da en Cuenta.
    }
  }

  @override
  Future<void> clearRegistered() async {
    try {
      await _storage.delete(key: _registered);
    } catch (_) {
      // Vence solo a las 24 horas.
    }
  }

  @override
  Future<String?> readWithdrawal(String userId) => _storage.read(key: _withdrawal(userId));

  @override
  Future<void> writeWithdrawal(String userId, String revision) async {
    try {
      await _storage.write(key: _withdrawal(userId), value: revision);
    } catch (_) {
      // Dura hasta cerrar la app.
    }
  }

  @override
  Future<void> clearWithdrawal(String userId) async {
    try {
      await _storage.delete(key: _withdrawal(userId));
    } catch (_) {
      // Si quedó, al leer el perfil se ve que ya no hace falta.
    }
  }
}

/// En memoria, para pruebas.
class MemoryDataConsentStore implements DataConsentStore {
  RegisteredConsent? registered;
  final withdrawals = <String, String>{};

  /// Simula un llavero que no responde.
  bool failing = false;

  void _check() {
    if (failing) throw StateError('llavero');
  }

  @override
  Future<RegisteredConsent?> readRegistered() async {
    _check();
    return registered;
  }

  @override
  Future<void> writeRegistered(RegisteredConsent value) async => registered = value;
  @override
  Future<void> clearRegistered() async => registered = null;

  @override
  Future<String?> readWithdrawal(String userId) async {
    _check();
    return withdrawals[userId];
  }

  @override
  Future<void> writeWithdrawal(String userId, String revision) async => withdrawals[userId] = revision;
  @override
  Future<void> clearWithdrawal(String userId) async => withdrawals.remove(userId);
}

final dataConsentStoreProvider = Provider<DataConsentStore>((ref) => const SecureDataConsentStore());
