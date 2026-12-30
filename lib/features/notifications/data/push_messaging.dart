import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lo que la app usa de Firebase Cloud Messaging, para probar los avisos push sin Firebase.
/// - [FirebasePushMessaging]: la real.
/// - [OffPushMessaging]: apagada (sin google-services.json, o Firebase no arrancó).
/// Un aviso llega como su `data` (p. ej. `{url: /app/tarjetas/{id}}`); el título y el texto los muestra
/// el sistema.
abstract interface class PushMessaging {
  /// false: no hay avisos en esta compilación y no se pide ni registra nada.
  bool get available;

  /// Muestra la pregunta del sistema (Android 13+, iOS). true si quedaron permitidos.
  Future<bool> requestPermission();

  /// Si ya están permitidos, sin preguntar.
  Future<bool> hasPermission();

  /// El token de este teléfono (null si Firebase aún no lo tiene).
  Future<String?> getToken();

  /// Invalida el token de este teléfono en Firebase (al cerrar sesión).
  Future<void> deleteToken();

  Stream<String> get onTokenRefresh;

  /// Llegó un aviso con la app abierta (el sistema no lo muestra).
  Stream<Map<String, dynamic>> get onMessage;

  /// Tocaron un aviso con la app en segundo plano.
  Stream<Map<String, dynamic>> get onMessageOpenedApp;

  /// El aviso que abrió la app cerrada, o null.
  Future<Map<String, dynamic>?> getInitialMessage();
}

class FirebasePushMessaging implements PushMessaging {
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  /// main.dart: si Firebase no arranca (falta google-services.json), los avisos quedan apagados y la app
  /// sigue normal.
  static Future<PushMessaging> start() async {
    try {
      await Firebase.initializeApp();
      return FirebasePushMessaging();
    } catch (_) {
      return const OffPushMessaging();
    }
  }

  @override
  bool get available => true;

  @override
  Future<bool> requestPermission() async => _allowed(await _messaging.requestPermission());

  @override
  Future<bool> hasPermission() async => _allowed(await _messaging.getNotificationSettings());

  // El servidor envía al token de FCM (firebase-admin, `send({token})`). register()/onRegistered, que
  // reemplazan a estos dos, dan el ID de instalación y exigen el envío directo a FID en el servidor.
  @override
  // ignore: deprecated_member_use
  Future<String?> getToken() => _messaging.getToken();

  // Obsoleta por lo mismo que getToken: invalida el token de FCM al que el servidor envía.
  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  // ignore: deprecated_member_use
  Stream<String> get onTokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<Map<String, dynamic>> get onMessage => FirebaseMessaging.onMessage.map((m) => m.data);

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp.map((m) => m.data);

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async => (await _messaging.getInitialMessage())?.data;

  static bool _allowed(NotificationSettings settings) =>
      settings.authorizationStatus == AuthorizationStatus.authorized ||
      settings.authorizationStatus == AuthorizationStatus.provisional;
}

class OffPushMessaging implements PushMessaging {
  const OffPushMessaging();

  @override
  bool get available => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> hasPermission() async => false;

  @override
  Future<String?> getToken() async => null;

  @override
  Future<void> deleteToken() async {}

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get onMessage => const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp => const Stream.empty();

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async => null;
}

/// La decide main.dart al arrancar; en pruebas, apagada.
final pushMessagingProvider = Provider<PushMessaging>((ref) => const OffPushMessaging());

/// Si este teléfono puede mostrar avisos (null: se está leyendo o esta compilación no tiene avisos). Al
/// volver a la app se lee otra vez: pudo cambiarlo en los ajustes del teléfono.
final pushAllowedProvider = FutureProvider.autoDispose<bool?>((ref) async {
  final messaging = ref.watch(pushMessagingProvider);
  if (!messaging.available) return null;
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(lifecycle.dispose);
  try {
    return await messaging.hasPermission();
  } catch (_) {
    return null;
  }
});
