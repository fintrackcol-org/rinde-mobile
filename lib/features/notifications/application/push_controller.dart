import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart';
import '../../home/application/home_providers.dart' show homeUnreadProvider;
import '../data/push_devices_repository.dart';
import '../data/push_messaging.dart';
import 'notifications_writer.dart';

/// Marca del teléfono «ya se preguntó por los avisos»: una vez por instalación, no por cuenta ni por
/// apertura (quien dijo que no los activa en los ajustes del teléfono).
class PushAskedStore {
  const PushAskedStore([this._storage = const FlutterSecureStorage()]);

  static const _key = 'rinde.avisosPreguntados';
  final FlutterSecureStorage _storage;

  /// Si no se puede leer se vuelve a preguntar: el sistema no insiste si ya le respondieron.
  Future<bool> read() async {
    try {
      return await _storage.read(key: _key) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> write() async {
    try {
      await _storage.write(key: _key, value: '1');
    } catch (_) {
      // Sin almacenamiento se pregunta otra vez en la próxima apertura.
    }
  }
}

final pushAskedStoreProvider = Provider<PushAskedStore>((ref) => const PushAskedStore());

/// Avisos push (FCM) de una cuenta real: registrar este teléfono, quitarlo al salir y abrir lo que se toca.
/// No corre en la demostración ni sin Firebase.
class PushController {
  PushController(this._ref);
  final Ref _ref;

  final _subscriptions = <StreamSubscription<Object?>>[];

  /// La cuenta y el token que el servidor ya tiene en esta apertura: el Inicio lo pide muchas veces.
  Session? _registeredFor;
  String? _token;
  Future<void>? _registering;

  PushMessaging get _messaging => _ref.read(pushMessagingProvider);

  /// Desde que abre la app (RindeApp), una sola vez: los avisos tocados abren su pantalla y los que llegan
  /// con la app abierta refrescan la campana.
  void listen(GoRouter router) {
    final messaging = _messaging;
    if (!messaging.available || _subscriptions.isNotEmpty) return;
    _subscriptions.addAll([
      messaging.onMessage.listen((_) => _refreshInbox()),
      messaging.onMessageOpenedApp.listen((data) => _open(data, router, launched: false)),
      messaging.onTokenRefresh.listen(_tokenRefreshed),
    ]);
    unawaited(_openInitial(router));
  }

  void _dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
  }

  /// Al entrar al Inicio. La primera vez en este teléfono pregunta si permite los avisos; con permiso,
  /// registra el token una vez por apertura y cuenta (el servidor lo acepta repetido). Si falla (sin red),
  /// se intenta de nuevo al volver al Inicio.
  Future<void> onHome() => _registering ??= _register().whenComplete(() {
    _registering = null;
  });

  Future<void> _register() async {
    final account = _ref.read(accountProvider);
    final messaging = _messaging;
    if (!messaging.available || account == null || account.demo || account == _registeredFor) return;
    try {
      final store = _ref.read(pushAskedStoreProvider);
      final bool allowed;
      if (await store.read()) {
        allowed = await messaging.hasPermission();
      } else {
        await store.write();
        allowed = await messaging.requestPermission();
      }
      final token = allowed ? await messaging.getToken() : null;
      // Mientras tanto pudo salir: el token no queda en la cuenta equivocada.
      if (token == null || _ref.read(accountProvider) != account) return;
      _token = token;
      await _ref.read(pushDevicesRepositoryProvider).register(token);
      _registeredFor = account;
    } catch (_) {
      // Sin red o Firebase sin token todavía: no se interrumpe a la persona, se reintenta luego.
    }
  }

  /// Firebase cambió el token: si esta cuenta ya tenía uno registrado, el nuevo lo reemplaza.
  Future<void> _tokenRefreshed(String token) async {
    final account = _registeredFor;
    if (account == null || _ref.read(accountProvider) != account) return;
    _token = token;
    try {
      await _ref.read(pushDevicesRepositoryProvider).register(token);
    } catch (_) {
      // Al volver al Inicio se registra de nuevo.
      _registeredFor = null;
    }
  }

  /// Al cerrar sesión, antes de perderla (después ya no hay con qué pedirlo): el servidor deja de mandar a
  /// este teléfono los avisos de la cuenta. Además se invalida el token en Firebase: si el DELETE no llega
  /// (sin red), un teléfono prestado no seguiría recibiendo los avisos (con montos) de quien salió; el
  /// servidor recibe «no registrado» y lo borra. En paralelo: nunca lanza ni demora la salida más de 3 s.
  Future<void> unregister() async {
    final token = _token;
    _token = null;
    _registeredFor = null;
    Future<void> quietly(Future<void> Function() step) async {
      try {
        await step().timeout(const Duration(seconds: 3));
      } catch (_) {
        // Sin red o sin Firebase: la sesión se cierra igual.
      }
    }

    await Future.wait([
      if (token != null) quietly(() => _ref.read(pushDevicesRepositoryProvider).unregister(token)),
      quietly(_messaging.deleteToken),
    ]);
  }

  Future<void> _openInitial(GoRouter router) async {
    try {
      final data = await _messaging.getInitialMessage();
      if (data != null) await _open(data, router, launched: true);
    } catch (_) {
      // Sin el aviso que la abrió, la app abre como siempre.
    }
  }

  /// Con la app cerrada el aviso llega antes que la sesión: primero se carga. Sin sesión no se abre nada
  /// (queda el login).
  Future<void> _open(Map<String, dynamic> data, GoRouter router, {required bool launched}) async {
    _refreshInbox();
    if (!(await _ref.read(sessionControllerProvider.future)).signedIn) return;
    final target = _routeOf(data['url'], router);
    // Recién abierta no hay nada que conservar (el arranque); en segundo plano se abre encima de donde
    // estaba. Sin nada debajo, «Volver» lleva al Inicio (PushedFrame).
    if (launched) {
      router.go(target);
    } else {
      unawaited(router.push(target));
    }
  }

  /// Como la bandeja: solo una ruta de la app que existe; cualquier otra cosa abre la bandeja.
  static String _routeOf(Object? url, GoRouter router) {
    if (url is String && url.startsWith('/app/')) {
      final uri = Uri.tryParse(url);
      if (uri != null && !router.configuration.findMatch(uri).isError) return url;
    }
    return Routes.notifications;
  }

  /// La campana del Inicio y la bandeja (si está abierta) vuelven a pedir los avisos.
  void _refreshInbox() => _ref.container
    ..invalidate(homeUnreadProvider)
    ..invalidate(notificationsListProvider);
}

final pushControllerProvider = Provider<PushController>((ref) {
  final controller = PushController(ref);
  ref.onDispose(controller._dispose);
  return controller;
});
