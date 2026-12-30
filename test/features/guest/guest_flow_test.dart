import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/features/account/data/data_consent_store.dart';
import 'package:rinde_mobile/app/app.dart';
import 'package:rinde_mobile/app/router.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/network/api_client.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/region/region_provider.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/network/session_holder.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/auth/data/auth_repository.dart';
import 'package:rinde_mobile/features/auth/presentation/login_screen.dart';
import 'package:rinde_mobile/features/auth/presentation/register_screen.dart';
import 'package:rinde_mobile/features/guest/presentation/save_account_screen.dart';
import 'package:rinde_mobile/features/home/application/tour_controller.dart';
import 'package:rinde_mobile/features/home/presentation/home_screen.dart';
import 'package:rinde_mobile/features/money/application/money_providers.dart';
import 'package:rinde_mobile/features/movements/application/movement_saver.dart';
import 'package:rinde_mobile/features/movements/application/movements_controller.dart';
import 'package:rinde_mobile/features/movements/application/recent_categories.dart';
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/rin_home/data/rin_prefs.dart';
import 'package:rinde_mobile/features/shell/presentation/sync_banner.dart';
import 'package:rinde_mobile/features/welcome/presentation/welcome_screen.dart';

import '../../support/fake_http.dart';

const _qa = AppConfig(apiBaseUrl: 'https://api-qa.ejemplo.test', environment: 'qa');
const _ana = Session(
  user: AuthUser(id: 'u1', email: 'ana@rinde.co', name: 'Ana'),
  accessToken: 'a',
  refreshToken: 'r',
);

MovementInput _gasto(int n) => MovementInput(
  type: MovementType.expense,
  amount: 1000 + n,
  description: 'Gasto $n',
  date: '2026-12-27',
  category: 'alimentacion',
);

class _Auth implements AuthRepository {
  final logouts = <String>[];

  @override
  Future<Session> login({required String email, required String password}) => SynchronousFuture(_ana);

  @override
  Future<void> logout(String refreshToken) async => logouts.add(refreshToken);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// Lo que hay en el celular y un servidor que anota todo lo que le llega.
class _Phone {
  _Phone({Session? session}) : sessions = MemorySessionStorage(session);

  final MemorySessionStorage sessions;
  final drafts = MemoryDraftStore();
  final queue = MemoryJsonListStore();
  final auth = _Auth();
  final server = FakeHttpAdapter((_) => jsonBody(200, {}));

  List<Object?> get saved => queue.data['anon'] == null ? [] : jsonDecode(queue.data['anon']!) as List;

  List<Object> overrides({Region region = kDefaultRegion}) => [
    appConfigProvider.overrideWithValue(_qa),
    sessionStorageProvider.overrideWithValue(sessions),
    draftStoreProvider.overrideWithValue(drafts),
    pendingStoreProvider.overrideWithValue(queue),
    authRepositoryProvider.overrideWithValue(auth),
    tourSeenStoreProvider.overrideWithValue(MemoryTourSeenStore()),
    dismissedStoreProvider.overrideWithValue(MemoryJsonListStore()),
    recentCategoriesStoreProvider.overrideWithValue(MemoryJsonListStore()),
    rinPrefsProvider.overrideWithValue(MemoryRinPrefs()),
    dataConsentStoreProvider.overrideWithValue(MemoryDataConsentStore()),
    initialRegionProvider.overrideWithValue(region),
    regionStoreProvider.overrideWithValue(_Regions()),
    apiClientProvider.overrideWith(
      (ref) => ApiClient(config: _qa, session: ref.watch(sessionHolderProvider), adapter: server),
    ),
  ];
}

class _Regions extends RegionStore {
  final saved = <Region>[];
  @override
  Future<Region?> read() async => null;
  @override
  Future<void> write(Region region) async => saved.add(region);
}

void main() {
  group('sin pantalla', () {
    Future<ProviderContainer> open(_Phone phone, {Region region = kDefaultRegion}) async {
      final c = ProviderContainer.test(
        retry: (_, _) => null,
        overrides: phone.overrides(region: region).cast(),
      );
      c.listen(sessionControllerProvider, (_, _) {});
      await c.read(sessionControllerProvider.future);
      return c;
    }

    test('entra sin cuenta, y al reabrir la app sigue adentro', () async {
      final phone = _Phone();
      final c = await open(phone);
      await c.read(sessionControllerProvider.notifier).enterAsGuest();
      expect(c.read(sessionControllerProvider).value?.guest, isTrue);

      final again = await open(phone);
      expect(again.read(sessionControllerProvider).value?.guest, isTrue);
      expect(phone.server.requests, isEmpty);
    });

    test('al reabrir va en pesos aunque el celular guarde otra moneda, sin cambiarla', () async {
      final c = await open(
        _Phone(session: Session.guest()),
        region: regionForCountry('MX').copyLanguage('en'),
      );
      final profile = await c.read(profileProvider(c.read(accountProvider)).future);
      await Future<void>.delayed(Duration.zero);

      expect((profile.currency, profile.country, profile.language), ('COP', 'CO', 'en'));
      expect(c.read(appRegionProvider).currency, 'COP');
      expect(c.read(appRegionProvider).language, 'en');
      expect((c.read(regionStoreProvider) as _Regions).saved, isEmpty);
    });

    test('cerrar sesión no llama al servidor', () async {
      final phone = _Phone(session: Session.guest());
      final c = await open(phone);
      await c.read(sessionControllerProvider.notifier).signOut();
      expect(phone.auth.logouts, isEmpty);
      expect(await phone.sessions.read(), isNull);
      expect(c.read(sessionControllerProvider).value?.session, isNull);
    });

    test('guarda 200 gastos en el celular y el 201 avisa; ninguno sale a la red', () async {
      final phone = _Phone(session: Session.guest());
      final c = await open(phone);
      final saver = c.read(movementSaverProvider);
      for (var i = 0; i < kMaxGuestMovements; i++) {
        final saved = await saver.create(_gasto(i), localId: 'm-$i');
        expect(saved.pending, isTrue);
      }
      expect(kMaxGuestMovements, 200);
      expect(phone.saved, hasLength(200));
      await expectLater(saver.create(_gasto(200), localId: 'm-200'), throwsA(isA<Exception>()));
      expect(phone.saved, hasLength(200));

      // Ni el reintento de cada 30 segundos ni el que pide el Inicio los suben, ni los dan por rechazados.
      expect(await c.read(pendingMovementsProvider.notifier).retryPending(), 0);
      final state = await c.read(pendingMovementsProvider.future);
      expect((state.items.length, state.rejected.length), (200, 0));
      expect(phone.server.requests, isEmpty);
    });

    test('siguen ahí al cerrar y abrir la app, y salen en Movimientos', () async {
      final phone = _Phone(session: Session.guest());
      final first = await open(phone);
      await first.read(movementSaverProvider).create(_gasto(1), localId: 'm-1');
      first.dispose();

      final c = await open(phone);
      await c.read(pendingMovementsProvider.future);
      c.listen(movementsControllerProvider, (_, _) {});
      await pumpEventQueue();
      final list = c.read(movementsControllerProvider);
      expect(list.error, isNull);
      expect(list.loading, isFalse);
      expect(list.queue.movements.single.description, 'Gasto 1');
      expect(phone.server.requests, isEmpty);
    });

    test('si el llavero no deja escribir, anotar falla: no dice que quedó', () async {
      final phone = _Phone(session: Session.guest());
      final c = await open(phone);
      phone.queue.failWrites = true;
      await expectLater(c.read(movementSaverProvider).create(_gasto(1), localId: 'm-1'), throwsA(anything));
      expect((await c.read(pendingMovementsProvider.future)).items, isEmpty);

      phone.queue.failWrites = false;
      await c.read(movementSaverProvider).create(_gasto(1), localId: 'm-1');
      expect(phone.saved, hasLength(1));
    });
  });

  group('en la app', () {
    Future<void> pumpApp(WidgetTester tester, _Phone phone) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: phone.overrides().cast(),
          child: MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(disableAnimations: true),
            child: const RindeApp(),
          ),
        ),
      );
      await _settle(tester);
    }

    GoRouter router(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
    SessionController session(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
            .read(sessionControllerProvider.notifier);

    testWidgets('abre en el Inicio; Planear, Yo y Anotar llevan a «Guardar en mi cuenta»', (tester) async {
      final phone = _Phone(session: Session.guest());
      await pumpApp(tester, phone);
      expect(find.byType(HomeScreen), findsOneWidget);

      for (final route in [Routes.plan, Routes.account, Routes.record]) {
        router(tester).go(route);
        await _settle(tester);
        expect(find.byType(SaveAccountScreen), findsOneWidget, reason: route);
        expect(
          find.text(
            'Con una cuenta gratis puedes recuperar tu plan y tus movimientos si cambias de celular.',
          ),
          findsOneWidget,
        );
        router(tester).go(Routes.app);
        await _settle(tester);
      }
      expect(phone.server.requests, isEmpty, reason: 'el invitado no habla con el servidor');
    });

    testWidgets('«Crear cuenta gratis» y «Ya tengo cuenta» abren lo suyo; atrás vuelve al Inicio', (
      tester,
    ) async {
      await pumpApp(tester, _Phone(session: Session.guest()));
      for (final (label, screen) in [
        ('Crear cuenta gratis', RegisterScreen),
        ('Ya tengo cuenta', LoginScreen),
      ]) {
        router(tester).go(Routes.plan);
        await _settle(tester);
        await tester.tap(find.text(label));
        await _settle(tester);
        expect(find.byType(screen), findsOneWidget);
        await tester.binding.handlePopRoute();
        await _settle(tester);
        expect(find.byType(HomeScreen), findsOneWidget);
      }
    });

    testWidgets(
      'al entrar a su cuenta llega al Inicio, también si iba por Anotar; el borrador y la cola siguen',
      (tester) async {
        final phone = _Phone(session: Session.guest());
        await phone.drafts.write('anon', {'v': 2, 'position': 8, 'balance': '5000'});
        await phone.queue.write('anon', []);
        await pumpApp(tester, phone);
        // Como la barra: Anotar va encima del Inicio.
        unawaited(router(tester).push(Routes.record));
        await _settle(tester);
        expect(find.byType(SaveAccountScreen), findsOneWidget);
        await tester.tap(find.text('Ya tengo cuenta'));
        await _settle(tester);
        await session(tester).signIn(email: 'ana@rinde.co', password: 'rinde2026');
        await _settle(tester);
        expect(find.byType(LoginScreen), findsNothing);
        expect(find.byType(SaveAccountScreen), findsNothing);
        expect(router(tester).state.matchedLocation, startsWith(Routes.app));
        expect(phone.drafts.data.containsKey('anon'), isTrue);
        expect(phone.queue.data.containsKey('anon'), isTrue);
      },
    );

    testWidgets('la invitación a una vaca espera a que tenga cuenta', (tester) async {
      await pumpApp(tester, _Phone(session: Session.guest()));
      router(tester).go('${Routes.vacas}/unirse/ABC123');
      await _settle(tester);
      expect(find.byType(SaveAccountScreen), findsOneWidget);
      await tester.tap(find.text('Ya tengo cuenta'));
      await _settle(tester);
      await session(tester).signIn(email: 'ana@rinde.co', password: 'rinde2026');
      await _settle(tester);
      expect(router(tester).state.matchedLocation, '${Routes.vacas}/unirse/ABC123');
    });

    testWidgets('«Borrar mis datos» pide confirmar, borra todo y deja la app como nueva', (tester) async {
      final phone = _Phone(session: Session.guest());
      await phone.drafts.write('anon', {'v': 2, 'position': 8, 'improveFirst': 'deudas'});
      await phone.drafts.write('u1', {'v': 2});
      phone.drafts.data['anon.danado'] = '{cortado';
      await phone.queue.write('anon', ['gasto']);
      await pumpApp(tester, phone);
      router(tester).go(Routes.account);
      await _settle(tester);

      await tester.tap(find.text('Borrar mis datos'));
      await _settle(tester);
      expect(find.text('¿Borrar tus datos?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await _settle(tester);
      expect(phone.drafts.data.containsKey('anon'), isTrue, reason: 'cancelar no borra');
      expect(phone.queue.data.containsKey('anon'), isTrue);

      // El llavero no deja: lo dice y sigue adentro.
      phone.queue.failWrites = true;
      await tester.tap(find.text('Borrar mis datos'));
      await _settle(tester);
      await tester.tap(find.text('Borrar mis datos').last);
      await _settle(tester);
      expect(find.text('No pudimos borrar todo. Inténtalo de nuevo.'), findsOneWidget);
      expect((await phone.sessions.read())?.guest, isTrue);

      phone.queue.failWrites = false;
      await tester.tap(find.text('Borrar mis datos').last);
      await _settle(tester);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(phone.drafts.data.keys, ['u1'], reason: 'lo de una cuenta no se toca');
      expect(phone.queue.data, isEmpty);
      expect(await phone.sessions.read(), isNull);
      expect(phone.server.requests, isEmpty);
    });

    testWidgets('no promete sincronizar lo que anotó', (tester) async {
      final phone = _Phone(session: Session.guest());
      final gasto = PendingMovement(localId: 'm-1', input: _gasto(1), queuedAt: DateTime(2026, 12, 27, 10));
      await phone.queue.write('anon', [gasto.toJson()]);
      await pumpApp(tester, phone);
      router(tester).go(Routes.movements);
      await _settle(tester);
      expect(find.byType(SyncBanner), findsOneWidget);
      expect(find.textContaining('Se reintentará automáticamente'), findsNothing);
      expect(find.text('Gasto 1'), findsOneWidget);
    });
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}
