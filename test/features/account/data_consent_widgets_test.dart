import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_typography.dart';
import 'package:rinde_mobile/design/widgets/rinde_checkbox.dart';
import 'package:rinde_mobile/design/widgets/rinde_row_group.dart';
import 'package:rinde_mobile/features/account/data/account_repository.dart';
import 'package:rinde_mobile/features/account/data/data_consent_store.dart';
import 'package:rinde_mobile/features/account/domain/data_consent_text.dart';
import 'package:rinde_mobile/features/account/presentation/widgets/data_consent_sheet.dart';
import 'package:rinde_mobile/features/account/presentation/widgets/data_consent_tile.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_repository.dart';
import 'package:rinde_mobile/features/auth/presentation/register_screen.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart' show clockProvider;

import '../../support/fake_consent.dart';

/// Con la variable, además guarda las capturas para el informe:
///   CONSENT_CAPTURAS=carpeta flutter test test/features/account/data_consent_widgets_test.dart
final String? _shots = Platform.environment['CONSENT_CAPTURAS'];
final _image = GlobalKey();
final _now = DateTime.utc(2026, 12, 30, 12);

void main() {
  late FakeConsentServer server;
  late FakeConsentAuth auth;
  late MemoryDataConsentStore store;

  setUpAll(() async {
    final bytes = File('assets/fonts/InterTight-Variable.ttf').readAsBytesSync();
    await (FontLoader(RindeType.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  setUp(() {
    server = FakeConsentServer();
    auth = FakeConsentAuth(server);
    store = MemoryDataConsentStore();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> shot(WidgetTester tester, String name) async {
    final folder = _shots;
    if (folder == null) return;
    final box = _image.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await box.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$folder/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      image.dispose();
    });
  }

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    ConsentText? text,
    bool hidden = false,
    bool dark = false,
    double textScale = 1,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: Routes.register,
      routes: [GoRoute(path: Routes.register, builder: (_, _) => screen)],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _image,
        child: ProviderScope(
          retry: (_, _) => null,
          overrides: [
            sessionStorageProvider.overrideWithValue(MemorySessionStorage(consentAna)),
            authRepositoryProvider.overrideWithValue(auth),
            accountRepositoryProvider.overrideWithValue(FakeConsentAccount(server)),
            dataConsentStoreProvider.overrideWithValue(store),
            clockProvider.overrideWithValue(() => _now),
            consentTextProvider.overrideWithValue(hidden ? null : text ?? testConsentText),
          ],
          child: MaterialApp.router(
            debugShowCheckedModeBanner: false,
            routerConfig: router,
            theme: dark ? RindeTheme.dark : RindeTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    // Como en la app: la sesión ya está cargada cuando se ve algo de esto.
    await ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
        .read(sessionControllerProvider.future);
    await settle(tester);
  }

  Future<void> check(WidgetTester tester, Finder field) async {
    await tester.ensureVisible(field);
    await tester.pump();
    await tester.tapAt(tester.getTopLeft(field) + const Offset(12, 24));
    await tester.pump();
  }

  group('registro', () {
    Future<void> register(WidgetTester tester, {required bool consent}) async {
      await pump(tester, const RegisterScreen(), size: const Size(390, 1300));
      expect(find.byType(RindeCheckboxField), findsNWidgets(2));
      await shot(tester, 'registro-casilla');
      await tester.enterText(find.byType(TextFormField).at(0), 'Ana');
      await tester.enterText(find.byType(TextFormField).at(1), 'Ana@Rinde.co');
      await tester.enterText(find.byType(TextFormField).at(2), 'clave1234');
      await check(tester, find.byType(RindeCheckboxField).first);
      if (consent) await check(tester, find.byType(RindeCheckboxField).last);
      await tester.tap(find.text('Crear cuenta').last);
      await tester.pump();
      await tester.pump();
      expect(find.text('Confirma tu correo'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }

    testWidgets('sin marcarla se registra igual y no queda nada guardado', (tester) async {
      await register(tester, consent: false);
      expect(auth.registered, hasLength(1));
      expect(store.registered, isNull);
    });

    testWidgets('marcada: no viaja en el registro; queda 24 horas en el celular', (tester) async {
      await register(tester, consent: true);
      expect(auth.registered.single.keys, ['name', 'email', 'password']);
      expect(server.writes, isEmpty);
      expect(store.registered!.toJson(), {
        'email': 'ana@rinde.co',
        'granted': true,
        'version': 'v1',
        'locale': 'es',
        'expira': '2026-12-31T12:00:00.000Z',
      });
    });

    testWidgets('sin texto aprobado solo está la de los términos', (tester) async {
      await pump(tester, const RegisterScreen(), hidden: true, size: const Size(390, 1300));
      expect(find.byType(RindeCheckboxField), findsOneWidget);
      expect(find.textContaining('Ayúdanos a mejorar Rinde'), findsNothing);
    });
  });

  group('hoja de confirmación', () {
    Future<void> open(WidgetTester tester, {String version = 'v1', double textScale = 1}) async {
      final saved = RegisteredConsent(
        email: 'ana@rinde.co',
        version: version,
        locale: 'es',
        expires: _now.add(RegisteredConsent.life),
      );
      await pump(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDataConsentConfirm(context, saved),
              child: const Text('abrir'),
            ),
          ),
        ),
        textScale: textScale,
      );
      await tester.tap(find.text('abrir'));
      await settle(tester);
    }

    testWidgets('sale marcada con lo elegido; desmarcarla y continuar no sube nada', (tester) async {
      await open(tester);
      await shot(tester, 'hoja-confirmacion');
      await check(tester, find.byType(RindeCheckboxField));
      await tester.tap(find.text('Continuar'));
      await settle(tester);
      expect(server.writes, isEmpty);
      expect(find.text('Continuar'), findsNothing);
    });

    testWidgets('con otra versión del texto sale sin marcar (N09)', (tester) async {
      await open(tester, version: 'v0');
      await tester.tap(find.text('Continuar'));
      await settle(tester);
      expect(server.writes, isEmpty);
    });

    testWidgets('sin red lo dice y deja reintentar', (tester) async {
      await open(tester);
      server.failWrite = const ApiException(code: ApiCodes.network);
      await tester.tap(find.text('Continuar'));
      await settle(tester);
      expect(find.text('Continuar'), findsOneWidget);
      await shot(tester, 'hoja-sin-red');
      server.failWrite = null;
      await tester.tap(find.text('Continuar'));
      await settle(tester);
      expect(server.granted, isTrue);
      expect(find.text('Continuar'), findsNothing);
    });

    testWidgets('con la letra al doble cabe', (tester) async {
      await open(tester, textScale: 2);
      await shot(tester, 'hoja-letra-doble');
      expect(tester.takeException(), isNull);
    });
  });

  group('Cuenta', () {
    Future<void> open(WidgetTester tester, {bool dark = false, bool hidden = false, double textScale = 1}) =>
        pump(
          tester,
          const Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: RindeRowGroup(label: 'Preferencias', children: [DataConsentTile()]),
              ),
            ),
          ),
          dark: dark,
          hidden: hidden,
          textScale: textScale,
        );
    bool on(WidgetTester tester) => tester.widget<Switch>(find.byType(Switch)).value;

    testWidgets('encender, y apagar solo después de confirmarlo', (tester) async {
      await open(tester);
      expect(on(tester), isFalse);
      await shot(tester, 'cuenta-apagado');
      await tester.tap(find.byType(Switch));
      await settle(tester);
      expect(on(tester), isTrue);
      await shot(tester, 'cuenta-encendido');

      await tester.tap(find.byType(Switch));
      await settle(tester);
      expect(find.text('¿Apagar «Ayúdanos a mejorar Rinde»?'), findsOneWidget);
      await shot(tester, 'cuenta-confirmar-apagar');
      await tester.tap(find.text('Cancelar'));
      await settle(tester);
      expect(on(tester), isTrue);
      expect(server.granted, isTrue);

      await tester.tap(find.byType(Switch));
      await settle(tester);
      await tester.tap(find.text('Apagar'));
      await settle(tester);
      expect(on(tester), isFalse);
      expect(server.granted, isFalse);
    });

    testWidgets('«Ver qué incluye» abre el texto completo', (tester) async {
      await open(tester);
      await tester.tap(find.text('Ver qué incluye'));
      await settle(tester);
      for (final paragraph in testConsentText.details) {
        expect(find.text(paragraph), findsOneWidget);
      }
      await shot(tester, 'ver-que-incluye');
    });

    testWidgets('sin red al apagar: se ve apagado, lo dice y «Reintentar» lo confirma', (tester) async {
      server.elsewhere(true);
      await open(tester);
      server.failWrite = const ApiException(code: ApiCodes.network);
      await tester.tap(find.byType(Switch));
      await settle(tester);
      await tester.tap(find.text('Apagar'));
      await settle(tester);
      expect(on(tester), isFalse);
      expect(find.text('Desactivado en este teléfono; falta confirmarlo con Rinde'), findsOneWidget);
      await shot(tester, 'cuenta-retiro-pendiente');
      server.failWrite = null;
      await tester.tap(find.text('Reintentar'));
      await settle(tester);
      expect(server.granted, isFalse);
      expect(find.text('Desactivado en este teléfono; falta confirmarlo con Rinde'), findsNothing);
    });

    testWidgets('sin red al encender: sigue apagado y lo dice', (tester) async {
      await open(tester);
      server.failWrite = const ApiException(code: ApiCodes.network);
      await tester.tap(find.byType(Switch));
      await settle(tester);
      expect(on(tester), isFalse);
      await shot(tester, 'cuenta-sin-red');
    });

    testWidgets('sin haberlo leído no se ve ni encendido ni apagado; «Reintentar» lo muestra', (
      tester,
    ) async {
      const message = 'No pudimos conectar con el servidor. Revisa tu conexión.';
      server
        ..elsewhere(true)
        ..failRead = const ApiException(code: ApiCodes.network);
      await open(tester);
      expect(find.byType(Switch), findsNothing);
      expect(find.text(message), findsOneWidget);
      await shot(tester, 'cuenta-sin-leer');

      server
        ..failRead = null
        ..holdRead = Completer();
      await tester.tap(find.text('Reintentar'));
      await settle(tester);
      expect(find.byType(Switch), findsNothing, reason: 'todavía no responde');
      expect(find.text(message), findsNothing);

      server.holdRead!.complete();
      await settle(tester);
      expect(on(tester), isTrue);
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNotNull);
    });

    testWidgets('se encendió en otro teléfono: pregunta', (tester) async {
      store.withdrawals['ana'] = '1';
      server
        ..revision = 2
        ..elsewhere(true);
      await open(tester);
      expect(find.text('En otro teléfono se encendió después. ¿Lo apagamos también?'), findsOneWidget);
      await shot(tester, 'cuenta-otro-telefono');
      await tester.tap(find.text('Apagarlo también'));
      await settle(tester);
      expect(server.granted, isFalse);
    });

    testWidgets('sin texto que ofrecer, quien lo dio lo puede apagar y no volver a encender', (tester) async {
      server.elsewhere(true);
      await open(tester, hidden: true);
      await tester.tap(find.byType(Switch));
      await settle(tester);
      await tester.tap(find.text('Apagar'));
      await settle(tester);
      expect(server.granted, isFalse);
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    });

    testWidgets('en oscuro y con la letra al doble cabe', (tester) async {
      await open(tester, dark: true, textScale: 2);
      await shot(tester, 'cuenta-oscuro-letra-doble');
      expect(tester.takeException(), isNull);
    });
  });
}
