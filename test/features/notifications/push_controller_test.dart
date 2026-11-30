import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/auth/data/auth_repository.dart';
import 'package:rinde_mobile/features/notifications/application/push_controller.dart';
import 'package:rinde_mobile/features/notifications/data/push_devices_repository.dart';
import 'package:rinde_mobile/features/notifications/data/push_messaging.dart';

const _ana = Session(
  user: AuthUser(id: 'u1', email: 'ana@rinde.co'),
  accessToken: 'a',
  refreshToken: 'r',
);

/// FCM sin Firebase: el permiso, el token y los avisos los decide la prueba.
class FakeMessaging implements PushMessaging {
  /// Lo que responde la persona a la pregunta (o lo que ya dicen los ajustes del teléfono).
  bool allowed = true;
  int asked = 0;
  String? token = 'token-1';
  int deleted = 0;
  Map<String, dynamic>? initial;
  final refreshed = StreamController<String>.broadcast(sync: true);
  final opened = StreamController<Map<String, dynamic>>.broadcast(sync: true);

  @override
  bool get available => true;

  @override
  Future<bool> requestPermission() async {
    asked++;
    return allowed;
  }

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<String?> getToken() async => token;

  @override
  Future<void> deleteToken() async => deleted++;

  @override
  Stream<String> get onTokenRefresh => refreshed.stream;

  @override
  Stream<Map<String, dynamic>> get onMessage => const Stream.empty();

  @override
  Stream<Map<String, dynamic>> get onMessageOpenedApp => opened.stream;

  @override
  Future<Map<String, dynamic>?> getInitialMessage() async => initial;

  Future<void> close() async {
    await refreshed.close();
    await opened.close();
  }
}

class _Devices implements PushDevicesRepository {
  final registered = <String>[];
  final removed = <String>[];
  Object? error;

  @override
  Future<void> register(String token) async => registered.add(token);

  @override
  Future<void> unregister(String token) async {
    removed.add(token);
    if (error case final e?) throw e;
  }
}

class _AskedStore extends PushAskedStore {
  bool asked = false;

  @override
  Future<bool> read() async => asked;

  @override
  Future<void> write() async => asked = true;
}

/// La sesión guardada tarda en leerse, como al abrir la app cerrada.
class _SlowStorage extends MemorySessionStorage {
  _SlowStorage(Session super.session);
  final gate = Completer<void>();

  @override
  Future<Session?> read() async {
    await gate.future;
    return super.read();
  }
}

class _Auth implements AuthRepository {
  _Auth(this.devices);
  final _Devices devices;
  final logouts = <String>[];

  /// Cuántos tokens se habían quitado cuando se cerró la sesión en el servidor.
  int? removedBeforeLogout;

  @override
  Future<void> logout(String refreshToken) async {
    removedBeforeLogout = devices.removed.length;
    logouts.add(refreshToken);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

void main() {
  late FakeMessaging messaging;
  late _Devices devices;
  late _AskedStore store;
  late _Auth auth;

  setUp(() {
    messaging = FakeMessaging();
    devices = _Devices();
    store = _AskedStore();
    auth = _Auth(devices);
  });
  tearDown(() => messaging.close());

  /// Una apertura de la app con [session] guardada. Sin [withFirebase], como sin google-services.json.
  /// Con [storage] no espera a que la sesión cargue.
  Future<ProviderContainer> open({
    Session? session = _ana,
    SessionStorage? storage,
    bool withFirebase = true,
  }) async {
    final c = ProviderContainer.test(
      overrides: [
        sessionStorageProvider.overrideWithValue(storage ?? MemorySessionStorage(session)),
        authRepositoryProvider.overrideWithValue(auth),
        pushDevicesRepositoryProvider.overrideWithValue(devices),
        pushAskedStoreProvider.overrideWithValue(store),
        if (withFirebase) pushMessagingProvider.overrideWithValue(messaging),
      ],
    );
    // Vivo como lo mantiene el router.
    c.listen(sessionControllerProvider, (_, _) {});
    if (storage == null) await c.read(sessionControllerProvider.future);
    return c;
  }

  test('con permiso, al entrar al Inicio registra el token una vez por apertura', () async {
    final c = await open();
    final push = c.read(pushControllerProvider);

    await push.onHome();
    await push.onHome();

    expect(messaging.asked, 1);
    expect(devices.registered, ['token-1']);
    // La apertura siguiente lo vuelve a registrar (el servidor lo acepta repetido), sin preguntar.
    final next = await open();
    await next.read(pushControllerProvider).onHome();
    expect(messaging.asked, 1);
    expect(devices.registered, ['token-1', 'token-1']);
  });

  test(
    'pregunta una sola vez por instalación: si dijo que no, no insiste; si luego lo activa, registra',
    () async {
      messaging.allowed = false;
      final c = await open();
      await c.read(pushControllerProvider).onHome();
      expect(messaging.asked, 1);
      expect(devices.registered, isEmpty);

      final next = await open();
      await next.read(pushControllerProvider).onHome();
      expect(messaging.asked, 1);
      expect(devices.registered, isEmpty);

      // Lo activó en los ajustes del teléfono.
      messaging.allowed = true;
      final later = await open();
      await later.read(pushControllerProvider).onHome();
      expect(messaging.asked, 1);
      expect(devices.registered, ['token-1']);
    },
  );

  test('al cerrar sesión quita el token en el servidor antes del logout', () async {
    final c = await open();
    await c.read(pushControllerProvider).onHome();

    await c.read(sessionControllerProvider.notifier).signOut();

    expect(devices.removed, ['token-1']);
    // Y en Firebase: si el DELETE no llegara, el token ya no sirve para avisos de esta cuenta.
    expect(messaging.deleted, 1);
    expect(auth.removedBeforeLogout, 1, reason: 'después del logout ya no hay sesión con qué quitarlo');
    expect(auth.logouts, ['r']);
    expect(c.read(sessionControllerProvider).value?.signedIn, isFalse);
  });

  test('si el servidor falla al quitar el token, la sesión se cierra igual', () async {
    devices.error = const ApiException(code: 'NETWORK');
    final c = await open();
    await c.read(pushControllerProvider).onHome();

    await c.read(sessionControllerProvider.notifier).signOut();

    expect(devices.removed, ['token-1']);
    // El servidor no se enteró, pero el token igual queda invalidado en Firebase: un teléfono prestado
    // no seguiría recibiendo los avisos de quien salió.
    expect(messaging.deleted, 1);
    expect(auth.logouts, ['r']);
    expect(c.read(sessionControllerProvider).value?.signedIn, isFalse);
  });

  test('en la demostración o sin Firebase no pregunta ni registra nada', () async {
    final demo = await open(session: Session.demo('nuevo'));
    await demo.read(pushControllerProvider).onHome();
    final off = await open(withFirebase: false);
    await off.read(pushControllerProvider).onHome();
    await off.read(sessionControllerProvider.notifier).signOut();

    expect(messaging.asked, 0);
    expect(store.asked, isFalse, reason: 'con Firebase más adelante, todavía se debe preguntar');
    expect(devices.registered, isEmpty);
    expect(devices.removed, isEmpty);
  });

  group('con la app y su router', () {
    String location(GoRouter router) => router.routerDelegate.currentConfiguration.uri.toString();

    Future<GoRouter> pumpApp(WidgetTester tester, ProviderContainer c) async {
      final router = GoRouter(
        initialLocation: Routes.boot,
        routes: [
          for (final path in [
            Routes.boot,
            Routes.app,
            Routes.card(':id'),
            Routes.toConfirm,
            Routes.notifications,
          ])
            GoRoute(path: path, builder: (_, state) => Text(state.uri.toString())),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      c.read(pushControllerProvider).listen(router);
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('al renovarse el token lo vuelve a registrar', (tester) async {
      final c = await open();
      await pumpApp(tester, c);
      await c.read(pushControllerProvider).onHome();

      messaging.refreshed.add('token-2');
      await tester.pump();

      expect(devices.registered, ['token-1', 'token-2']);
    });

    testWidgets('tocar un aviso abre su ruta; una ruta que no existe o una url de afuera abre la bandeja', (
      tester,
    ) async {
      final c = await open();
      final router = await pumpApp(tester, c);
      router.go(Routes.app);
      await tester.pumpAndSettle();

      messaging.opened.add({'url': Routes.card('c1')});
      await tester.pumpAndSettle();
      // push no cambia la ubicación de go_router: se mira la pantalla de arriba.
      expect(find.text(Routes.card('c1')), findsOneWidget);
      // Encima de donde estaba: «Volver» regresa.
      expect(router.canPop(), isTrue);

      for (final url in ['/app/no-existe', 'https://otro.sitio/app/tarjetas/c1', null]) {
        router.go(Routes.app);
        await tester.pumpAndSettle();
        messaging.opened.add({'url': ?url});
        await tester.pumpAndSettle();
        expect(find.text(Routes.notifications), findsOneWidget, reason: '$url');
      }
    });

    testWidgets('el aviso que abre la app cerrada espera la sesión y abre su pantalla', (tester) async {
      messaging.initial = {'url': Routes.toConfirm};
      final storage = _SlowStorage(_ana);
      final router = await pumpApp(tester, await open(storage: storage));
      expect(location(router), Routes.boot);

      storage.gate.complete();
      await tester.pumpAndSettle();
      expect(location(router), Routes.toConfirm);
    });

    testWidgets('sin sesión, el aviso tocado no abre nada', (tester) async {
      messaging.initial = {'url': Routes.toConfirm};
      final c = await open(session: null);
      final router = await pumpApp(tester, c);

      expect(location(router), Routes.boot);
      expect(devices.registered, isEmpty);
    });
  });
}
