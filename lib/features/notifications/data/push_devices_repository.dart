import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../auth/application/session_controller.dart';

/// Los teléfonos que reciben los avisos push de la cuenta.
abstract interface class PushDevicesRepository {
  /// POST /push/devices: registra (o vuelve a registrar) el token de este teléfono. Repetirlo no cambia nada.
  Future<void> register(String token);

  /// DELETE /push/devices: al cerrar sesión, este teléfono deja de recibir los avisos de la cuenta.
  Future<void> unregister(String token);
}

class ApiPushDevicesRepository implements PushDevicesRepository {
  ApiPushDevicesRepository(this._api);
  final ApiClient _api;

  @override
  Future<void> register(String token) => _api.post(
    '/push/devices',
    auth: true,
    body: {'token': token, 'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android'},
  );

  @override
  Future<void> unregister(String token) => _api.delete('/push/devices', body: {'token': token});
}

/// MODO DEMOSTRACIÓN: ningún teléfono se registra en un servidor.
class DemoPushDevicesRepository implements PushDevicesRepository {
  @override
  Future<void> register(String token) async {}

  @override
  Future<void> unregister(String token) async {}
}

final pushDevicesRepositoryProvider = Provider<PushDevicesRepository>((ref) {
  final session = ref.watch(accountProvider);
  if (session != null && session.demo) return DemoPushDevicesRepository();
  return ApiPushDevicesRepository(ref.watch(apiClientProvider));
});
