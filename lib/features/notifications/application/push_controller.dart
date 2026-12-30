import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';

import '../../../app/routes.dart';
import '../../account/application/account_providers.dart';
import '../../account/application/account_writer.dart';
import '../../account/data/account_models.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart';
import '../../home/application/home_providers.dart' show clockProvider, homeUnreadProvider;
import '../data/notification_settings.dart';
import '../data/push_devices_repository.dart';
import '../data/push_messaging.dart';
import 'notifications_writer.dart';

/// Marca del teléfono «ya se preguntó por los avisos»: una vez por instalación, no por cuenta ni por
/// apertura (quien dijo que no los activa en los ajustes del teléfono). Y cuándo dijo «Ahora no» a la
/// invitación de Rinde, que no gasta la pregunta del sistema.
class PushAskedStore {
  const PushAskedStore([this._storage = const FlutterSecureStorage()]);

  static const _key = 'rinde.avisosPreguntados';
  static const _declinedKey = 'rinde.avisosAhoraNo';
  static const _pendingKey = 'rinde.avisosHorasPendientes';
  final FlutterSecureStorage _storage;

  /// Cuándo dijo «Ahora no» a la invitación, o null.
  Future<DateTime?> declinedAt() async {
    try {
      final raw = await _storage.read(key: _declinedKey);
      return raw == null ? null : DateTime.fromMillisecondsSinceEpoch(int.parse(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> decline(DateTime at) async {
    try {
      await _storage.write(key: _declinedKey, value: '${at.millisecondsSinceEpoch}');
    } catch (_) {
      // Sin almacenamiento se vuelve a ofrecer en la próxima apertura.
    }
  }

  /// La cuenta (id) que dijo «Sí, avísame» y aún no quedó con sus horas, o null.
  Future<String?> pendingDefaultsFor() async {
    try {
      return await _storage.read(key: _pendingKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> setPendingDefaults(String? userId) async {
    try {
      if (userId == null) {
        await _storage.delete(key: _pendingKey);
      } else {
        await _storage.write(key: _pendingKey, value: userId);
      }
    } catch (_) {
      // Sin almacenamiento: las horas se ponen en esta apertura o no se ponen.
    }
  }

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

  /// Tras «Ahora no» a la invitación, cuánto esperar para volver a ofrecerla.
  static const offerAgainAfter = Duration(days: 3);

  /// Las horas con que quedó quien acaba de aceptar, hasta que el Inicio se lo confirme (una sola vez).
  List<String>? _toConfirm;

  /// Si hay una confirmación esperando a que el Inicio esté libre.
  bool get hasConfirmation => _toConfirm != null;

  /// La confirmación pendiente, para mostrarla: la segunda llamada ya no la recibe.
  List<String>? takeConfirmation() {
    final times = _toConfirm;
    _toConfirm = null;
    return times;
  }

  /// Al entrar al Inicio. Mientras no se haya preguntado en este teléfono, [offer] muestra la invitación
  /// de Rinde (true: «Sí, avísame»; false: «Ahora no»; null: no se pudo mostrar ahora); solo con el sí sale
  /// la pregunta del sistema. Con permiso, la cuenta que aceptó queda con [kDefaultReminderTimes] si no
  /// tenía horas (queda pendiente hasta lograrlo: sin red se reintenta) y la confirmación espera en
  /// [takeConfirmation]. Con permiso, registra el token una vez por apertura y cuenta (el servidor lo acepta
  /// repetido). Si falla (sin red), se intenta de nuevo al volver al Inicio.
  Future<void> onHome({Future<bool?> Function()? offer}) =>
      _registering ??= _register(offer).whenComplete(() {
        _registering = null;
      });

  Future<void> _register(Future<bool?> Function()? offer) async {
    final account = _ref.read(accountProvider);
    final messaging = _messaging;
    if (!messaging.available || account == null || account.local) return;
    try {
      final store = _ref.read(pushAskedStoreProvider);
      final bool allowed;
      if (await store.read()) {
        allowed = await messaging.hasPermission();
      } else if (offer != null && await _mayOffer(store)) {
        switch (await offer()) {
          case true:
            await store.write();
            await store.setPendingDefaults(account.user.id);
            allowed = await messaging.requestPermission();
          case false:
            await store.decline(_ref.read(clockProvider)());
            allowed = await messaging.hasPermission();
          case null:
            allowed = await messaging.hasPermission();
        }
      } else {
        // Sin invitación (o aún no toca repetirla): solo si ya estaban permitidos (Android 12 o antes, o
        // los activó en los ajustes del teléfono).
        allowed = await messaging.hasPermission();
      }
      if (!allowed) return;
      // Antes del token y aparte: si el registro falla, las horas igual quedan.
      await _startReminders(store, account);
      if (account == _registeredFor) return;
      final token = await messaging.getToken();
      // Mientras tanto pudo salir: el token no queda en la cuenta equivocada.
      if (token == null || _ref.read(accountProvider) != account) return;
      _token = token;
      await _ref.read(pushDevicesRepositoryProvider).register(token);
      _registeredFor = account;
    } catch (_) {
      // Sin red o Firebase sin token todavía: no se interrumpe a la persona, se reintenta luego.
    }
  }

  Future<bool> _mayOffer(PushAskedStore store) async {
    final declined = await store.declinedAt();
    return declined == null || _ref.read(clockProvider)().difference(declined) >= offerAgainAfter;
  }

  /// La cuenta que dijo «Sí, avísame» y tiene permiso: si no tenía horas (ni en la web), queda con las de
  /// siempre; las que ya tenía se respetan. Solo para esa cuenta; sin red queda pendiente.
  Future<void> _startReminders(PushAskedStore store, Session account) async {
    if (await store.pendingDefaultsFor() != account.user.id) return;
    try {
      final current = await _ref.read(reminderSettingsProvider(account).future);
      if (_ref.read(accountProvider) != account) return;
      final times = current.times.isNotEmpty
          ? current.times
          : (await _ref.read(accountWriterProvider).saveReminderTimes(kDefaultReminderTimes)).times;
      await store.setPendingDefaults(null);
      _toConfirm = times;
    } catch (_) {
      // Sin red: se intenta al volver al Inicio.
    }
  }

  /// Desde Yo › Avisos y recordatorios, al activar un recordatorio: si en este teléfono nunca se preguntó
  /// (dijo «Ahora no» a la invitación), sale la pregunta del sistema y, con permiso, se registra el teléfono.
  /// Devuelve si los avisos quedaron permitidos (null en la demostración, de invitado o sin Firebase).
  Future<bool?> askFromSettings() async {
    final account = _ref.read(accountProvider);
    final messaging = _messaging;
    if (!messaging.available || account == null || account.local) return null;
    try {
      final store = _ref.read(pushAskedStoreProvider);
      if (await store.read()) return await messaging.hasPermission();
      await store.write();
      final allowed = await messaging.requestPermission();
      if (allowed) await onHome();
      return allowed;
    } catch (_) {
      return null;
    }
  }

  /// «Activar avisos», cuando están apagados: si nunca se preguntó en este teléfono sale la pregunta del
  /// sistema; si ya se respondió, el sistema no la repite y se abren sus ajustes.
  Future<void> turnOn() async {
    if (!await _ref.read(pushAskedStoreProvider).read() && await askFromSettings() != null) {
      _ref.invalidate(pushAllowedProvider);
      return;
    }
    await openNotificationSettings();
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
