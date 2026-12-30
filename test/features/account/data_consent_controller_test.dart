import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/analytics/analytics.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/network/api_client.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/network/session_holder.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/account/application/data_consent_controller.dart';
import 'package:rinde_mobile/features/account/data/account_repository.dart';
import 'package:rinde_mobile/features/account/data/data_consent_store.dart';
import 'package:rinde_mobile/features/account/domain/data_consent_text.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/auth/data/auth_repository.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart' show clockProvider;

import '../../core/analytics/analytics_test.dart' show FakeSink, layer;
import '../../support/fake_consent.dart';
import '../../support/fake_http.dart';

const _offline = ApiException(code: ApiCodes.network);
const _lost = ApiException(code: ApiCodes.timeout);

/// Un llavero que se demora en borrar el retiro.
class _SlowStore extends MemoryDataConsentStore {
  final clearing = Completer<void>();
  @override
  Future<void> clearWithdrawal(String userId) async {
    await clearing.future;
    await super.clearWithdrawal(userId);
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FakeConsentServer server;
  late MemoryDataConsentStore store;
  late FakeSink sink;
  late AnalyticsLayer analytics;
  late DateTime now;

  setUp(() {
    server = FakeConsentServer();
    store = MemoryDataConsentStore();
    sink = FakeSink();
    analytics = layer(sink);
    now = DateTime.utc(2026, 12, 30, 12);
  });

  Future<ProviderContainer> open({Session? session = consentAna, ConsentText? text}) async {
    final c = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        sessionStorageProvider.overrideWithValue(MemorySessionStorage(session)),
        authRepositoryProvider.overrideWithValue(FakeConsentAuth(server)),
        accountRepositoryProvider.overrideWithValue(FakeConsentAccount(server)),
        dataConsentStoreProvider.overrideWithValue(store),
        analyticsProvider.overrideWithValue(analytics),
        clockProvider.overrideWithValue(() => now),
        consentTextProvider.overrideWithValue(text ?? testConsentText),
      ],
    );
    addTearDown(c.dispose);
    c.listen(dataConsentProvider, (_, _) {});
    await c.read(sessionControllerProvider.future);
    await pumpEventQueue();
    return c;
  }

  DataConsentState state(ProviderContainer c) => c.read(dataConsentProvider);
  DataConsentController ctl(ProviderContainer c) => c.read(dataConsentProvider.notifier);

  group('encender la analítica al abrir y al volver', () {
    test('sin permiso sigue apagada', () async {
      final c = await open();
      expect(state(c).ready, isTrue);
      expect(state(c).on, isFalse);
      expect(analytics.enabled, isFalse);
    });

    test('con permiso guardado se enciende después de leer el perfil', () async {
      server.elsewhere(true);
      server.holdRead = Completer();
      final c = await open();
      expect(analytics.enabled, isFalse, reason: 'el perfil no ha llegado');
      server.holdRead!.complete();
      await pumpEventQueue();
      expect(analytics.enabled, isTrue);
      expect(state(c).on, isTrue);
    });

    test('sin red al abrir no se enciende; al volver con red, sí', () async {
      server
        ..elsewhere(true)
        ..failRead = _offline;
      final c = await open();
      expect(analytics.enabled, isFalse);
      server.failRead = null;
      await ctl(c).refresh();
      expect(analytics.enabled, isTrue);
    });

    test(
      'al volver a la app se lee otra vez: se enciende, o se apaga si lo retiró en otro teléfono',
      () async {
        final lifecycle = watchLifecycle(analytics);
        addTearDown(lifecycle.dispose);
        server.elsewhere(true);
        final c = await open();
        Future<void> leaveAndReturn() async {
          for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
            binding.handleAppLifecycleStateChanged(s);
          }
          expect(analytics.enabled, isFalse);
          for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
            binding.handleAppLifecycleStateChanged(s);
          }
          expect(analytics.enabled, isFalse, reason: 'todavía no se lee el permiso');
          await pumpEventQueue();
        }

        binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await pumpEventQueue();
        await leaveAndReturn();
        expect(analytics.enabled, isTrue);

        server.elsewhere(false);
        await leaveAndReturn();
        expect(analytics.enabled, isFalse);
        expect(state(c).on, isFalse);
      },
    );

    test('lo que se pidió antes de salir de la app no la enciende al volver', () async {
      server.elsewhere(true);
      final c = await open();
      await analytics.setEnabled(false);
      server.holdRead = Completer();
      final old = server.holdRead!;
      unawaited(ctl(c).refresh());
      await pumpEventQueue();
      server.holdRead = Completer();
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        binding.handleAppLifecycleStateChanged(s);
      }
      old.complete();
      await pumpEventQueue();
      expect(analytics.enabled, isFalse, reason: 'falta la consulta de esta vuelta');
      server.holdRead!.complete();
      await pumpEventQueue();
      expect(analytics.enabled, isTrue);
    });

    test('una respuesta que llega mientras se cierra la sesión no la enciende', () async {
      server.elsewhere(true);
      final c = await open();
      server.holdRead = Completer();
      unawaited(ctl(c).refresh());
      await pumpEventQueue();
      // Salir la apaga de primero; la cuenta sigue ahí mientras se le avisa al servidor.
      analytics.shutdown();
      server.holdRead!.complete();
      await pumpEventQueue();
      expect(state(c).on, isTrue, reason: 'la respuesta sí llegó');
      expect(analytics.enabled, isFalse);
    });

    test('la respuesta tardía de quien salió no la enciende para quien entró (N18)', () async {
      server
        ..elsewhere(true)
        ..holdRead = Completer();
      final c = await open();
      await c.read(sessionControllerProvider.notifier).signOut();
      final late = server.holdRead!;
      server
        ..holdRead = null
        ..granted = false
        ..revision = 0;
      await c.read(sessionHolderProvider).save(consentLuis);
      c.invalidate(sessionControllerProvider);
      await c.read(sessionControllerProvider.future);
      await pumpEventQueue();
      late.complete();
      await pumpEventQueue();
      expect(analytics.enabled, isFalse);
      expect(state(c).on, isFalse);
    });

    test('el invitado no pide nada', () async {
      await open(session: Session.guest());
      expect(server.reads, 0);
      expect(analytics.enabled, isFalse);
    });
  });

  group('interruptor de Cuenta', () {
    test('encender: la analítica espera al 200 y manda la revisión que se mostraba', () async {
      server
        ..elsewhere(true)
        ..elsewhere(false);
      final c = await open();
      server.holdWrite = Completer();
      final done = ctl(c).turnOn(testConsentText);
      await pumpEventQueue();
      expect(analytics.enabled, isFalse);
      expect(state(c).busy, isTrue);
      server.holdWrite!.complete();
      await done;
      expect(server.writes.single, {
        'granted': true,
        'version': 'v1',
        'locale': 'es',
        'source': 'cuenta',
        'expectedRevision': '2',
      });
      expect(state(c).on, isTrue);
      expect(analytics.enabled, isTrue);
    });

    test('encender sin red: sigue apagado y lo dice (C18)', () async {
      final c = await open();
      server.failWrite = _offline;
      await expectLater(ctl(c).turnOn(testConsentText), throwsA(isA<ApiException>()));
      expect(state(c).on, isFalse);
      expect(state(c).busy, isFalse);
      expect(analytics.enabled, isFalse);
    });

    test('encender: si solo se perdió la respuesta, queda encendido y sin error', () async {
      final c = await open();
      server
        ..failWrite = _lost
        ..applyBeforeFailing = true;
      await ctl(c).turnOn(testConsentText);
      expect(state(c).on, isTrue);
      expect(state(c).busy, isFalse);
      expect(analytics.enabled, isTrue);
      expect(server.writes, hasLength(1));
    });

    test('encender con un 409 muestra el estado real y no reenvía el true', () async {
      final c = await open();
      server
        ..elsewhere(true)
        ..elsewhere(false);
      await expectLater(ctl(c).turnOn(testConsentText), throwsA(isA<ApiException>()));
      expect(server.writes, hasLength(1));
      expect(state(c).revision, '2');
      expect(state(c).on, isFalse);
      expect(analytics.enabled, isFalse);
    });

    test('un 200 no quiere decir «otorgado»: manda el permiso de la respuesta (R14)', () async {
      final c = await open();
      server.holdWrite = Completer();
      final done = ctl(c).turnOn(testConsentText);
      server.holdWrite!.complete();
      await done;
      // El texto se revocó: el servidor responde 200 con el permiso efectivo en false.
      server
        ..granted = false
        ..revision = 2;
      await ctl(c).refresh();
      expect(analytics.enabled, isFalse);
    });

    test('apagar: la analítica se apaga antes de tocar la red', () async {
      server.elsewhere(true);
      final c = await open();
      expect(analytics.enabled, isTrue);
      final done = ctl(c).turnOff();
      expect(analytics.enabled, isFalse);
      expect(server.writes, isEmpty);
      await done;
      expect(server.writes.single, {'granted': false, 'source': 'cuenta', 'expectedRevision': '1'});
      expect(server.granted, isFalse);
      expect(state(c).withdrawal, isNull);
      expect(store.withdrawals, isEmpty);
    });

    test('apagar: mientras se confirma nunca se ve encendido, ni con un GET viejo', () async {
      server.elsewhere(true);
      final slow = _SlowStore();
      store = slow;
      final c = await open();
      server.holdRead = Completer();
      unawaited(ctl(c).refresh());
      await pumpEventQueue();
      final seen = <bool>[];
      c.listen(dataConsentProvider, (_, s) => seen.add(s.on));
      final done = ctl(c).turnOff();
      await pumpEventQueue();
      expect(server.granted, isFalse, reason: 'el servidor ya lo confirmó');
      server.holdRead!.complete();
      await pumpEventQueue();
      expect(analytics.enabled, isFalse, reason: 'el retiro todavía se está borrando del llavero');
      slow.clearing.complete();
      await done;
      expect(seen, isNotEmpty);
      expect(seen, everyElement(isFalse));
      expect(analytics.enabled, isFalse);
      expect(store.withdrawals, isEmpty);
    });

    test('apagar sin red: queda pendiente, un GET viejo no lo revive y se reenvía al volver (N17)', () async {
      server.elsewhere(true);
      final c = await open();
      server.failWrite = _offline;
      await ctl(c).turnOff();
      expect(state(c).on, isFalse);
      expect(state(c).withdrawal, '1');
      expect(store.withdrawals, {'ana': '1'});

      await ctl(c).refresh();
      expect(server.granted, isTrue);
      expect(state(c).on, isFalse);
      expect(analytics.enabled, isFalse);

      server.failWrite = null;
      await ctl(c).refresh();
      expect(server.granted, isFalse);
      expect(state(c).withdrawal, isNull);
      expect(store.withdrawals, isEmpty);
    });

    test('el retiro pendiente sobrevive a cerrar la app: al abrir se envía y nunca se enciende', () async {
      server.elsewhere(true);
      store.withdrawals['ana'] = '1';
      final c = await open();
      expect(server.granted, isFalse);
      expect(state(c).withdrawal, isNull);
      expect(sink.persisted, isFalse);
    });

    test('si se encendió después en otro teléfono no se reenvía solo: se pregunta', () async {
      server
        ..elsewhere(true)
        ..elsewhere(false)
        ..elsewhere(true);
      store.withdrawals['ana'] = '1';
      final c = await open();
      expect(state(c).conflict, isTrue);
      expect(server.writes, isEmpty);
      expect(analytics.enabled, isFalse);

      await ctl(c).turnOff();
      expect(server.writes.single['expectedRevision'], '3');
      expect(server.granted, isFalse);
      expect(state(c).conflict, isFalse);
    });

    test('…y «Dejarlo encendido» olvida el retiro', () async {
      server.revision = 2;
      server.elsewhere(true);
      store.withdrawals['ana'] = '1';
      final c = await open();
      await ctl(c).keepOn();
      expect(state(c).on, isTrue);
      expect(analytics.enabled, isTrue);
      expect(store.withdrawals, isEmpty);
      expect(server.writes, isEmpty);
    });

    test('apagar con un 409 pregunta en vez de insistir', () async {
      server.elsewhere(true);
      final c = await open();
      server
        ..elsewhere(false)
        ..elsewhere(true);
      await ctl(c).turnOff();
      expect(server.writes, hasLength(1));
      expect(state(c).conflict, isTrue);
      expect(analytics.enabled, isFalse);
    });

    test('se perdió la respuesta del retiro: al leer el perfil ya está hecho', () async {
      server.elsewhere(true);
      final c = await open();
      server
        ..failWrite = _lost
        ..applyBeforeFailing = true;
      await ctl(c).turnOff();
      expect(state(c).withdrawal, '1');
      await ctl(c).refresh();
      expect(state(c).withdrawal, isNull);
      expect(server.writes, hasLength(1));
    });

    test('un perfil pedido antes del cambio y que llega después se descarta', () async {
      server.elsewhere(true);
      final c = await open();
      server.holdRead = Completer();
      final old = ctl(c).refresh();
      await ctl(c).turnOff();
      expect(server.granted, isFalse);
      server.holdRead!.complete();
      await old;
      expect(state(c).on, isFalse);
      expect(analytics.enabled, isFalse);
    });

    test('si el llavero no responde no se sabe si hay un retiro: no se enciende', () async {
      server.elsewhere(true);
      store.failing = true;
      final c = await open();
      expect(state(c).ready, isFalse);
      expect(state(c).readError, isNotNull);
      expect(analytics.enabled, isFalse);
      store.failing = false;
      await ctl(c).refresh();
      expect(state(c).readError, isNull);
      expect(analytics.enabled, isTrue);
    });
  });

  group('lo marcado al registrarse', () {
    RegisteredConsent saved({String email = 'ana@rinde.co', String version = 'v1'}) => RegisteredConsent(
      email: email,
      version: version,
      locale: 'es',
      expires: now.add(RegisteredConsent.life),
    );

    test('con el mismo correo espera la confirmación; no sube nada solo', () async {
      store.registered = saved(email: 'Ana@Rinde.co');
      final c = await open();
      expect(await ctl(c).registered(), isNotNull);
      expect(server.writes, isEmpty);
    });

    test('con otro correo se borra sin subir (C19)', () async {
      store.registered = saved(email: 'otra@rinde.co');
      await open();
      expect(store.registered, isNull);
      expect(server.writes, isEmpty);
      expect(server.granted, isFalse);
    });

    test('a las 24 horas vence (N10)', () async {
      store.registered = saved();
      now = now.add(const Duration(hours: 24));
      await open();
      expect(store.registered, isNull);
    });

    test('si ya decidió antes no se pregunta', () async {
      server
        ..elsewhere(true)
        ..elsewhere(false);
      final c = await open();
      store.registered = saved();
      expect(await ctl(c).registered(), isNull);
      expect(store.registered, isNull);
    });

    test('confirmar manda source registro y enciende según la respuesta', () async {
      final c = await open();
      await ctl(c).confirmRegistered(testConsentText);
      expect(server.writes.single, {'granted': true, 'version': 'v1', 'locale': 'es', 'source': 'registro'});
      expect(analytics.enabled, isTrue);
    });

    test('409 de versión y 503 terminan sin permiso y sin error', () async {
      final c = await open();
      for (final version in ['v2', null]) {
        server.current = version;
        await ctl(c).confirmRegistered(testConsentText);
        expect(analytics.enabled, isFalse);
      }
    });

    test('sin red lanza para poder reintentar; si solo se perdió la respuesta, ya quedó', () async {
      final c = await open();
      server.failWrite = _offline;
      await expectLater(ctl(c).confirmRegistered(testConsentText), throwsA(isA<ApiException>()));
      server
        ..failWrite = _lost
        ..applyBeforeFailing = true;
      await ctl(c).confirmRegistered(testConsentText);
      expect(analytics.enabled, isTrue);
    });
  });

  group('texto', () {
    ConsentText? offered(AppConfig config, {String language = 'es'}) {
      final c = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(config),
          displayLanguageProvider.overrideWithBuild((_, _) => language),
        ],
      );
      addTearDown(c.dispose);
      return c.read(consentTextProvider);
    }

    AppConfig config(String environment, String version) =>
        AppConfig(apiBaseUrl: '', environment: environment, consentTestVersion: version);

    test('sin aprobar no se ofrece; en QA, solo con la versión de prueba y en español', () {
      expect(consentTexts['es']!.version, isEmpty, reason: 'al aprobarse, esta prueba se actualiza');
      expect(offered(config('qa', '')), isNull);
      expect(offered(config('qa', 'prueba-1'))?.version, 'prueba-1');
      expect(offered(config('qa', 'prueba-1'), language: 'en'), isNull);
      expect(offered(config('production', 'prueba-1')), isNull);
    });

    test('la versión cabe en el servidor (10 caracteres) y el idioma coincide con su llave', () {
      for (final MapEntry(:key, :value) in consentTexts.entries) {
        expect(value.version.length, lessThanOrEqualTo(10));
        expect(value.locale, key);
      }
    });
  });

  test('la API: PUT /users/me/data-consent y los campos nuevos del perfil', () async {
    final adapter = FakeHttpAdapter(
      (options) => jsonBody(200, {
        'id': 'ana',
        'email': 'ana@rinde.co',
        'dataConsent': true,
        'dataConsentRevision': '7',
      }),
    );
    final holder = SessionHolder(MemorySessionStorage(consentAna));
    await holder.load();
    final api = ApiClient(
      config: const AppConfig(apiBaseUrl: 'https://qa.example.com', environment: 'qa'),
      session: holder,
      adapter: adapter,
    );
    final profile = await ApiAccountRepository(api)
        .saveDataConsent(const DataConsentChange.withdraw(expectedRevision: '6'));
    expect(profile.dataConsent, isTrue);
    expect(profile.dataConsentRevision, '7');
    final sent = adapter.requests.single;
    expect((sent.method, sent.path), ('PUT', '/users/me/data-consent'));
    expect(sent.data, {'granted': false, 'source': 'cuenta', 'expectedRevision': '6'});
    // Un servidor anterior a E0-16 no los trae.
    final old = UserProfile.fromJson(const {'id': 'ana', 'email': 'ana@rinde.co'});
    expect((old.dataConsent, old.dataConsentRevision), (false, '0'));
  });
}
