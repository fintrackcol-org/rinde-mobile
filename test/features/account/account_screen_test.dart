import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/app.dart' show themeModeProvider;
import 'package:rinde_mobile/features/shell/presentation/rinde_tab_scaffold.dart' show RindeTabBar;
import 'package:rinde_mobile/features/onboarding/presentation/steps/country_step.dart' show CountryField;
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/region/region_provider.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/account/application/account_providers.dart';
import 'package:rinde_mobile/features/account/data/account_models.dart';
import 'package:rinde_mobile/features/account/data/data_consent_store.dart';
import 'package:rinde_mobile/features/account/domain/data_consent_text.dart';
import 'package:rinde_mobile/features/account/presentation/widgets/data_consent_tile.dart';
import 'package:rinde_mobile/features/account/presentation/account_screen.dart';
import 'package:rinde_mobile/features/account/presentation/widgets/whatsapp_sheet.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/auth/data/auth_repository.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/features/account/presentation/widgets/account_sheet.dart';

import 'dart:async';

import 'package:rinde_mobile/features/auth/presentation/widgets/google_section.dart'
    show googleCredentialProvider;
import 'package:rinde_mobile/features/cards/data/demo_cards_store.dart';
import 'package:rinde_mobile/features/debts/data/demo_debts_store.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/application/tour_controller.dart';
import 'package:rinde_mobile/features/movements/application/movement_saver.dart' show pendingStoreProvider;
import 'package:rinde_mobile/features/movements/data/demo_movements_repository.dart'
    show demoMovementsStoreProvider;
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/notifications/data/push_messaging.dart';
import 'package:rinde_mobile/features/onboarding/data/demo_onboarding_repository.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/plan/data/demo_budgets_repository.dart' show demoBudgetsStoreProvider;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:rinde_mobile/design/widgets/rinde_icon.dart';
import 'package:rinde_mobile/design/widgets/rinde_row_group.dart';

/// «Yo» con una cuenta de demostración (no sale a la red) y un router mínimo.
Future<ProviderContainer> _pump(
  WidgetTester tester, {
  String scenario = 'nuevo',
  Size size = const Size(390, 844),
  double textScale = 1,
  ThemeData? theme,
  List<Object> overrides = const [],
  String location = Routes.account,
  bool google = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: Routes.app,
        builder: (_, _) => const Scaffold(body: Text('INICIO')),
      ),
      GoRoute(
        path: Routes.account,
        builder: (_, state) => AccountScreen(openWhatsapp: state.uri.queryParameters['abrir'] == 'whatsapp'),
      ),
      for (final route in [Routes.invite, Routes.plans, Routes.roadmap])
        GoRoute(
          path: route,
          builder: (_, _) => Scaffold(body: Text('RUTA $route')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        appConfigProvider.overrideWithValue(
          AppConfig(
            apiBaseUrl: '',
            environment: 'local',
            demoMode: true,
            googleServerClientId: google ? 'cliente-web' : '',
          ),
        ),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage(Session.demo(scenario))),
        demoStateStoreProvider.overrideWithValue(MemoryDemoStateStore()),
        demoMovementsStoreProvider.overrideWithValue(MemoryJsonListStore()),
        demoCardsStoreProvider.overrideWithValue(MemoryJsonListStore()),
        demoDebtsStoreProvider.overrideWithValue(MemoryJsonListStore()),
        demoBudgetsStoreProvider.overrideWithValue(MemoryJsonListStore()),
        pendingStoreProvider.overrideWithValue(MemoryJsonListStore()),
        draftStoreProvider.overrideWithValue(MemoryDraftStore()),
        tourSeenStoreProvider.overrideWithValue(MemoryTourSeenStore()),
        ...overrides.cast(),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: theme ?? RindeTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  // Sin la espera sintética de la demo: las pruebas no son de la latencia.
  container.read(demoControlsProvider.notifier).setLatency(Duration.zero);
  await tester.pumpAndSettle();
  return container;
}

Future<void> _open(WidgetTester tester, String row) async {
  // Sin `.first`: una fila aún sin construir (más abajo) no la encuentra.
  await tester.scrollUntilVisible(find.text(row), 150, scrollable: find.byType(Scrollable).first);
  // Al centro: abajo la tapa la barra de pestañas.
  await Scrollable.ensureVisible(tester.element(find.text(row).first), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(find.text(row).first);
  await tester.pumpAndSettle();
}

/// Firebase en la compilación, pero la persona no permitió los avisos en este celular.
class _Denied implements PushMessaging {
  @override
  bool get available => true;

  @override
  Future<bool> hasPermission() async => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// Guarda a qué correo se pidió el enlace; con [error], falla así.
class _ForgotAuth implements AuthRepository {
  final sent = <String>[];
  Object? error;
  Completer<void>? wait;

  @override
  Future<void> forgotPassword(String email) async {
    sent.add(email);
    await wait?.future;
    if (error case final e?) throw e;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// La hoja «Cambiar contraseña» de una cuenta de verdad (no demo), con [auth] en vez del servidor.
Future<void> _pumpPassword(WidgetTester tester, _ForgotAuth auth) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(auth)],
      child: MaterialApp(
        theme: RindeTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAccountSheet<void>(
                context,
                title: 'Cambiar contraseña',
                child: const PasswordSheet(email: 'ana@correo.co'),
              ),
              child: const Text('ABRIR'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('ABRIR'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('«Ayúdanos a mejorar Rinde» está oculto hasta que haya un texto aprobado (E0-17)', (
    tester,
  ) async {
    await _pump(tester, size: const Size(390, 3000));
    expect(find.byType(DataConsentTile, skipOffstage: false), findsNothing);

    await _pump(
      tester,
      size: const Size(390, 3000),
      overrides: [
        consentTextProvider.overrideWithValue(consentTexts['es']!.withVersion('v1')),
        dataConsentStoreProvider.overrideWithValue(MemoryDataConsentStore()),
      ],
    );
    expect(find.byType(DataConsentTile), findsOneWidget);
    // En la demostración también se puede probar.
    final toggle = find.descendant(of: find.byType(DataConsentTile), matching: find.byType(Switch));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isTrue);
  });

  testWidgets('muestra quién eres y los ajustes; nada de PWA, Apple Pay ni push', (tester) async {
    // Alta: así se construye hasta la versión.
    await _pump(tester, size: const Size(390, 1400));
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('demo@rinde.test'), findsOneWidget);
    for (final row in [
      'Anotar por WhatsApp',
      'Apariencia',
      'Avisos y recordatorios',
      'Mis categorías',
      'País',
      'Idioma',
      'Cambiar contraseña',
      'Ver el tutorial otra vez',
      'Invitar amigos',
      'Planes',
      'Lo que viene',
      'Cerrar sesión',
      'Eliminar cuenta',
      'Rinde · USCO · INNOVASOFT IX',
    ]) {
      expect(find.text(row), findsWidgets, reason: row);
    }
    expect(find.text('Conectar'), findsOneWidget);
    expect(find.text('En desarrollo'), findsNothing);
    // Por para qué sirve (YO-1): cómo anotas, preferencias, tu cuenta y ayuda, en ese orden.
    double top(String text) => tester.getTopLeft(find.text(text).first).dy;
    expect(find.text('Tu app'), findsNothing);
    // Ocultar montos vive solo en el ojo del Inicio: Yo no lo repite.
    expect(find.text('Ocultar montos'), findsNothing);
    for (final (above, below) in [
      ('Cómo anotas y te avisamos', 'Anotar por WhatsApp'),
      ('Mis categorías', 'Preferencias'),
      ('Preferencias', 'Apariencia'),
      ('Idioma', 'Seguridad'),
      ('Seguridad', 'Cambiar contraseña'),
      ('Cambiar contraseña', 'Ayuda'),
    ]) {
      expect(top(above), lessThan(top(below)), reason: '$above antes de $below');
    }
    // Exportar vive en Movimientos (un solo camino); la versión inventada «v2.0» ya no sale.
    for (final hidden in [
      'Pagos con Apple Pay',
      'Instalar Rinde',
      'Notificaciones en este dispositivo',
      'Exportar reportes',
      'Rinde v2.0 · USCO · INNOVASOFT IX',
    ]) {
      expect(find.text(hidden), findsNothing, reason: hidden);
    }
  });

  testWidgets('TalkBack: el encabezado del perfil se lee entero y se puede tocar', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, size: const Size(390, 1400));
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^Ana, demo@rinde\.test\. Editar$')));
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    handle.dispose();
  });

  testWidgets('TalkBack: «Tu cuenta» existe como encabezado de la pantalla', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, size: const Size(390, 1400));
    // Antes era un SizedBox.shrink y el nodo se caía del árbol del lector.
    final node = tester.getSemantics(find.bySemanticsLabel('Tu cuenta'));
    expect(node.getSemanticsData().flagsCollection.isHeader, isTrue);
    handle.dispose();
  });

  testWidgets('«Cerrar sesión» pide confirmación: «Cancelar» se queda, confirmar sale', (tester) async {
    final container = await _pump(tester);
    await _open(tester, 'Cerrar sesión');
    expect(find.text('¿Cerrar sesión?'), findsOneWidget);
    expect(
      find.text('Lo que anotaste sin conexión se queda en este celular y se sube cuando vuelvas a entrar.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(container.read(sessionControllerProvider).value?.signedIn, isTrue);

    await _open(tester, 'Cerrar sesión');
    await tester.tap(find.text('Cerrar sesión').last);
    // Sin pumpAndSettle: aquí no hay router que lleve al login y el botón se queda cargando.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(container.read(sessionControllerProvider).value?.signedIn, isFalse);
  });

  testWidgets(
    '«¿Cerrar sesión?» a 320, letra al 130 % y barra del sistema de 48: apilados y encima de la barra',
    (tester) async {
      tester.view.padding = const FakeViewPadding(bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      await _pump(tester, size: const Size(320, 568), textScale: 1.3);
      await _open(tester, 'Cerrar sesión');
      Rect button(String label) => tester.getRect(
        find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(RindeButton, label)),
      );
      // El principal arriba y los dos a todo el ancho: lado a lado «Cerrar sesión» se partía.
      expect(button('Cerrar sesión').bottom, lessThanOrEqualTo(button('Cancelar').top));
      expect(button('Cerrar sesión').width, button('Cancelar').width);
      expect(button('Cancelar').bottom, lessThanOrEqualTo(568 - 48));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('categoría nueva a 320 y letra al 130 %: «Crear» arriba de «Cancelar», encima de la barra', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    await _pump(tester, size: const Size(320, 568), textScale: 1.3);
    await _open(tester, 'Mis categorías');
    await tester.tap(find.text('Nueva categoría'));
    await tester.pumpAndSettle();
    final create = find.widgetWithText(RindeButton, 'Crear');
    final cancel = find.widgetWithText(RindeButton, 'Cancelar');
    await tester.ensureVisible(cancel);
    await tester.pumpAndSettle();
    expect(tester.getRect(create).bottom, lessThanOrEqualTo(tester.getRect(cancel).top));
    expect(tester.getRect(cancel).bottom, lessThanOrEqualTo(568 - 48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('«¿Cerrar sesión?» a 320 con letra normal: apilados, «Cerrar sesión» en una sola línea', (
    tester,
  ) async {
    await _pump(tester, size: const Size(320, 568));
    await _open(tester, 'Cerrar sesión');
    final leave = find.descendant(of: find.byType(BottomSheet), matching: find.text('Cerrar sesión'));
    // Lado a lado se partía en dos líneas (la web nunca la parte).
    expect(tester.getSize(leave).height, 24);
    expect(
      tester.getRect(leave).bottom,
      lessThan(
        tester.getRect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Cancelar'))).top,
      ),
    );
  });

  testWidgets(
    'letra normal y espacio de sobra: «Cancelar» a la izquierda, el principal a la derecha, mitad y '
    'mitad (como la web)',
    (tester) async {
      // Con la letra de pruebas (18 por letra) «Cerrar sesión» pide 282 por mitad: hace falta este ancho.
      await _pump(tester, size: const Size(800, 844));
      await _open(tester, 'Cerrar sesión');
      Rect button(String label) => tester.getRect(
        find.descendant(of: find.byType(BottomSheet), matching: find.widgetWithText(RindeButton, label)),
      );
      expect(button('Cancelar').right, lessThan(button('Cerrar sesión').left));
      expect(button('Cancelar').width, button('Cerrar sesión').width);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      // «Mis categorías» quedó arriba (primer grupo): se vuelve al principio de la lista.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await _open(tester, 'Mis categorías');
      await tester.tap(find.text('Nueva categoría'));
      await tester.pumpAndSettle();
      expect(button('Cancelar').right, lessThan(button('Crear').left));
      expect(button('Cancelar').width, button('Crear').width);
    },
  );

  testWidgets('Ayuda abre Invitar amigos, Planes y Lo que viene', (tester) async {
    for (final (row, route) in [
      ('Invitar amigos', Routes.invite),
      ('Planes', Routes.plans),
      ('Lo que viene', Routes.roadmap),
    ]) {
      await _pump(tester);
      await _open(tester, row);
      expect(find.text('RUTA $route'), findsOneWidget, reason: row);
    }
  });

  testWidgets('«Cerrar sesión» es el botón oscuro de la web', (tester) async {
    await _pump(tester, size: const Size(390, 1400));
    final button = tester.widget<RindeButton>(find.widgetWithText(RindeButton, 'Cerrar sesión'));
    expect(button.variant, RindeButtonVariant.dark);
    expect(button.pill, isTrue);
  });

  testWidgets('«Anotar por WhatsApp» sale aunque el bot no esté para la cuenta, como en la web', (
    tester,
  ) async {
    await _pump(
      tester,
      overrides: [
        whatsappLinkProvider.overrideWith(
          (ref, _) async => const WhatsappLink(available: false, access: WhatsappAccess.none, linked: false),
        ),
      ],
    );
    expect(find.text('Anotar por WhatsApp'), findsOneWidget);
    expect(find.text('Conectar'), findsOneWidget);
  });

  testWidgets('desde «O conecta WhatsApp…» del Inicio llega con la hoja ya abierta, una sola vez', (
    tester,
  ) async {
    await _pump(tester, location: Routes.accountWhatsapp);
    expect(find.byType(WhatsappSheet), findsOneWidget);
    await _pump(tester);
    expect(find.byType(WhatsappSheet), findsNothing);
  });

  testWidgets('País nombra la moneda de las cuentas, no la del país donde se está', (tester) async {
    await _pump(
      tester,
      overrides: [
        initialRegionProvider.overrideWithValue(const Region(country: 'US', currency: 'COP', language: 'es')),
      ],
    );
    await _open(tester, 'País');
    expect(find.textContaining('Tus cuentas siguen en Peso colombiano (COP)'), findsOneWidget);
  });

  testWidgets('guardar el país cierra la hoja con el aviso breve «País guardado.»', (tester) async {
    await _pump(tester);
    await _open(tester, 'País');
    await tester.tap(find.byType(CountryField));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Méx');
    await tester.pumpAndSettle();
    await tester.tap(find.text('México').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar país'));
    await tester.pumpAndSettle();
    expect(find.text('Guardar país'), findsNothing);
    expect(find.text('País guardado.'), findsOneWidget);
    // Encima de la barra de pestañas: no tapa Anotar.
    expect(
      tester
          .getRect(find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first)
          .bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(RindeTabBar)).top),
    );
  });

  testWidgets('«Ver el tutorial otra vez» lo pide y va al Inicio', (tester) async {
    final container = await _pump(tester);
    await _open(tester, 'Ver el tutorial otra vez');
    expect(container.read(tourRequestedProvider), isTrue);
    expect(find.text('INICIO'), findsOneWidget);
  });

  testWidgets('Apariencia cambia el tema en el acto', (tester) async {
    final container = await _pump(tester);
    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
  });

  testWidgets('Avisos: recordatorios diarios se activan, se agregan y se apagan; tarjetas sigue', (
    tester,
  ) async {
    await _pump(tester, size: const Size(390, 1400));
    await _open(tester, 'Avisos y recordatorios');
    expect(find.text('Recordatorios diarios'), findsOneWidget);
    expect(find.text('Pago de tarjetas'), findsOneWidget);
    // El mismo interruptor apaga el aviso de vencimiento del plástico, y lo dice.
    expect(
      find.text('Te avisamos 3 días antes del pago y 2 meses antes de que venza cada tarjeta.'),
      findsOneWidget,
    );
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.byType(Switch)), findsOneWidget);
    // Sin horas guardadas propone las 8:45 de la noche.
    expect(find.bySemanticsLabel('Hora del recordatorio 1: 8:45 PM'), findsOneWidget);
    expect(find.text('Zona horaria: Colombia'), findsOneWidget);
    expect(find.text('Activar notificaciones'), findsNothing);

    await tester.tap(find.text('Agregar otro recordatorio'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Hora del recordatorio 2: 2:45 PM'), findsOneWidget);
    await tester.tap(find.text('Activar recordatorios'));
    await tester.pumpAndSettle();
    expect(find.text('Listo: te recordaremos todos los días a las 2:45 PM y 8:45 PM.'), findsOneWidget);
    // Ya guardado y sin cambios: no hay nada que guardar.
    final save = find.widgetWithText(RindeButton, 'Guardar cambios');
    expect(tester.widget<RindeButton>(save).onPressed, isNull);

    await tester.tap(find.byTooltip('Quitar el recordatorio 1'));
    await tester.pumpAndSettle();
    expect(tester.widget<RindeButton>(save).onPressed, isNotNull);

    await tester.tap(find.text('Desactivar recordatorios'));
    await tester.pumpAndSettle();
    expect(find.text('Recordatorio desactivado.'), findsOneWidget);
    expect(find.text('Activar recordatorios'), findsOneWidget);
  });

  testWidgets('Avisos: con recordatorio y los avisos del celular apagados, dice cómo activarlos', (
    tester,
  ) async {
    await _pump(
      tester,
      size: const Size(390, 1400),
      overrides: [pushMessagingProvider.overrideWithValue(_Denied())],
    );
    await _open(tester, 'Avisos y recordatorios');
    const note =
        'Tienes un recordatorio programado, pero los avisos de Rinde están apagados en este celular. '
        'Actívalos en los ajustes del teléfono para que te lleguen.';
    expect(find.text(note), findsNothing, reason: 'sin recordatorio no hay nada que advertir');

    await tester.tap(find.text('Activar recordatorios'));
    await tester.pumpAndSettle();
    expect(find.text(note), findsOneWidget);
    expect(find.textContaining('Listo: te recordaremos'), findsNothing, reason: 'no le va a llegar');
  });

  testWidgets('Avisos: una hora sin guardar no se pierde al cerrar; sin cambios cierra directo', (
    tester,
  ) async {
    await _pump(tester, size: const Size(390, 1400));
    await _open(tester, 'Avisos y recordatorios');
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(AccountSheet), findsNothing);

    await _open(tester, 'Avisos y recordatorios');
    await tester.tap(find.text('Activar recordatorios'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar otro recordatorio'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Listo: te recordaremos'), findsNothing, reason: 'ya no es lo que se ve');
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Hora del recordatorio 2: 2:45 PM'), findsOneWidget);

    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(AccountSheet), findsNothing);
  });

  testWidgets('las flechas de las filas quedan alineadas, con o sin valor al lado', (tester) async {
    await _pump(tester, size: const Size(390, 1400));
    double arrow(String row) => tester
        .getTopRight(
          find.descendant(
            of: find.widgetWithText(RindeLinkRow, row),
            matching: find.byWidgetPredicate((w) => w is RindeIcon && w.icon == RindeIcons.chevronRight),
          ),
        )
        .dx;
    for (final row in ['Anotar por WhatsApp', 'País', 'Idioma']) {
      expect(arrow(row), arrow('Mis categorías'), reason: row);
    }
  });

  testWidgets('Tu perfil a 320 y letra al 130 %: el nombre no se corta', (tester) async {
    await _pump(tester, size: const Size(320, 640), textScale: 1.3);
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    final name = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.descendant(of: find.byType(AccountSheet), matching: find.text('Ana')),
        matching: find.byType(RichText),
      ),
    );
    expect(name.didExceedMaxLines, isFalse);
  });

  testWidgets('eliminar cuenta: hasta marcar y escribir la contraseña no se puede; luego sale', (
    tester,
  ) async {
    final container = await _pump(tester);
    await _open(tester, 'Eliminar cuenta');
    expect(find.text('¿Eliminar tu cuenta?'), findsOneWidget);
    final button = find.widgetWithText(RindeButton, 'Eliminar mi cuenta para siempre');
    expect(tester.widget<RindeButton>(button).onPressed, isNull);

    await tester.enterText(find.byType(EditableText).last, 'clave');
    await tester.pump();
    expect(tester.widget<RindeButton>(button).onPressed, isNull);

    final check = find.text('Entiendo que mi cuenta y mis datos se borran y no se pueden recuperar.');
    await tester.ensureVisible(check);
    await tester.tap(check);
    await tester.pump();
    expect(tester.widget<RindeButton>(button).onPressed, isNotNull);

    await tester.ensureVisible(button);
    await tester.tap(button);
    // Sin pumpAndSettle: en este router mínimo la hoja sigue abierta con la rueda girando.
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(sessionControllerProvider).value?.signedIn, isFalse);
    // Que termine lo que la pantalla de este router mínimo pide sin sesión.
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('eliminar cuenta con Google: sin marcar no se puede; si se cancela lo dice; luego sale', (
    tester,
  ) async {
    String? token;
    var asked = 0;
    final container = await _pump(
      tester,
      google: true,
      overrides: [
        googleCredentialProvider.overrideWithValue(() async {
          asked++;
          return token;
        }),
      ],
    );
    await _open(tester, 'Eliminar cuenta');
    final google = find.widgetWithText(RindeButton, 'Confirmar con Google');
    expect(find.text('o'), findsOneWidget);
    expect(tester.widget<RindeButton>(google).onPressed, isNull);

    final check = find.text('Entiendo que mi cuenta y mis datos se borran y no se pueden recuperar.');
    await tester.ensureVisible(check);
    await tester.tap(check);
    await tester.pump();
    // Sin contraseña: Google basta.
    expect(tester.widget<RindeButton>(google).onPressed, isNotNull);

    await tester.ensureVisible(google);
    await tester.tap(google);
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('No elegiste una cuenta de Google. Tu cuenta sigue igual.'), findsOneWidget);
    expect(container.read(sessionControllerProvider).value?.signedIn, isTrue);

    token = 'id-token';
    await tester.ensureVisible(google);
    await tester.tap(google);
    // Sin pumpAndSettle: en este router mínimo la hoja sigue abierta con la rueda girando.
    await tester.pump(const Duration(seconds: 1));
    expect(container.read(sessionControllerProvider).value?.signedIn, isFalse);
    // Que termine lo que la pantalla de este router mínimo pide sin sesión.
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  });

  testWidgets('eliminar cuenta sin el cliente de Google configurado: solo la contraseña', (tester) async {
    await _pump(tester);
    await _open(tester, 'Eliminar cuenta');
    expect(find.text('Confirmar con Google'), findsNothing);
  });

  for (final (name, theme) in [('claro', RindeTheme.light), ('oscuro', RindeTheme.dark)]) {
    testWidgets('320 de ancho y letra al doble, tema $name: nada se desborda', (tester) async {
      await _pump(tester, size: const Size(320, 568), textScale: 2, theme: theme);
      expect(tester.takeException(), isNull);
      // Se llega hasta «Eliminar cuenta» desplazando, por encima de la barra.
      await tester.scrollUntilVisible(
        find.text('Eliminar cuenta'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.text('Eliminar cuenta')).bottom,
        lessThanOrEqualTo(tester.getRect(find.bySemanticsLabel('Secciones')).top),
      );
      await _open(tester, 'Eliminar cuenta');
      expect(tester.takeException(), isNull);
    });

    testWidgets('las hojas de Yo a 320 de ancho y letra al 130 %, tema $name: nada se desborda', (
      tester,
    ) async {
      await _pump(tester, size: const Size(320, 568), textScale: 1.3, theme: theme);
      expect(tester.takeException(), isNull);
      for (final row in [
        'Anotar por WhatsApp',
        'Avisos y recordatorios',
        'Mis categorías',
        'País',
        'Idioma',
        'Cambiar contraseña',
        'Eliminar cuenta',
      ]) {
        await _open(tester, row);
        expect(find.byType(BottomSheet), findsOneWidget, reason: row);
        expect(tester.takeException(), isNull, reason: row);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('Avisos a 320 de ancho y letra al doble, tema $name: nada se desborda', (tester) async {
      await _pump(tester, size: const Size(320, 568), textScale: 2, theme: theme);
      await _open(tester, 'Avisos y recordatorios');
      await tester.ensureVisible(find.text('Agregar otro recordatorio'));
      await tester.tap(find.text('Agregar otro recordatorio'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  group('Cambiar contraseña (YO-2)', () {
    testWidgets('envía el enlace al correo de la sesión, cierra y avisa', (tester) async {
      final auth = _ForgotAuth()..wait = Completer();
      await _pumpPassword(tester, auth);
      expect(
        find.text('Te enviaremos un enlace a ana@correo.co para crear una contraseña nueva.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Enviar enlace'));
      await tester.pump();
      expect(auth.sent, ['ana@correo.co']);
      // Mientras envía: dice «Enviando…» y no se cierra.
      expect(find.text('Enviando…'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.text('Enviando…'), findsOneWidget);
      auth.wait!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(PasswordSheet), findsNothing);
      expect(find.text('Te enviamos un enlace a ana@correo.co'), findsOneWidget);
    });

    for (final (code, message) in [
      (ApiCodes.rateLimited, 'Demasiados intentos. Espera un momento y vuelve a intentarlo.'),
      (ApiCodes.network, null),
    ]) {
      testWidgets('si falla ($code): dice por qué, sigue abierta y se puede reintentar', (tester) async {
        final auth = _ForgotAuth()..error = ApiException(code: code);
        await _pumpPassword(tester, auth);
        await tester.tap(find.text('Enviar enlace'));
        await tester.pumpAndSettle();
        expect(find.byType(PasswordSheet), findsOneWidget);
        expect(find.byType(RindeBanner), findsOneWidget);
        if (message != null) expect(find.text(message), findsOneWidget);
        expect(find.textContaining('Te enviamos'), findsNothing);
        auth.error = null;
        await tester.tap(find.text('Enviar enlace'));
        await tester.pumpAndSettle();
        expect(auth.sent, ['ana@correo.co', 'ana@correo.co']);
        expect(find.byType(PasswordSheet), findsNothing);
      });
    }

    testWidgets('en Yo: la demostración no llama al servidor y avisa con su correo', (tester) async {
      final auth = _ForgotAuth();
      await _pump(tester, overrides: [authRepositoryProvider.overrideWithValue(auth)]);
      await _open(tester, 'Cambiar contraseña');
      expect(find.byType(PasswordSheet), findsOneWidget);
      await tester.tap(find.text('Enviar enlace'));
      await tester.pumpAndSettle();
      expect(auth.sent, isEmpty);
      expect(find.text('Te enviamos un enlace a demo@rinde.test'), findsOneWidget);
    });

    testWidgets('320 de ancho y letra al doble: la hoja no se desborda', (tester) async {
      await _pump(tester, size: const Size(320, 568), textScale: 2);
      await _open(tester, 'Cambiar contraseña');
      expect(find.byType(PasswordSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
