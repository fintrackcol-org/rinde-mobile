import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/features/account/presentation/invite_screen.dart';
import 'package:rinde_mobile/features/account/presentation/plans_screen.dart';
import 'package:rinde_mobile/features/account/presentation/roadmap_screen.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/onboarding/data/demo_onboarding_repository.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';

/// Una pantalla de Ayuda con una cuenta de demostración (no sale a la red).
Future<void> _pump(
  WidgetTester tester,
  String location, {
  String scenario = 'nuevo',
  Size size = const Size(390, 844),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: Routes.account,
        builder: (_, _) => const Scaffold(body: Text('YO')),
      ),
      GoRoute(path: Routes.invite, builder: (_, _) => const InviteScreen()),
      GoRoute(path: Routes.plans, builder: (_, _) => const PlansScreen()),
      GoRoute(path: Routes.roadmap, builder: (_, _) => const RoadmapScreen()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(apiBaseUrl: '', environment: 'local', demoMode: true),
        ),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage(Session.demo(scenario))),
        demoStateStoreProvider.overrideWithValue(MemoryDemoStateStore()),
        draftStoreProvider.overrideWithValue(MemoryDraftStore()),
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
  container.read(demoControlsProvider.notifier).setLatency(Duration.zero);
  await tester.pumpAndSettle();
}

void main() {
  group('Invitar amigos', () {
    testWidgets('muestra el enlace público; copiarlo avisa y vuelve al ícono a los 2 s', (tester) async {
      String? clipboard;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _pump(tester, Routes.invite);
      for (final text in [
        'Invitar amigos',
        'Compárteles Rinde y armen una vaca juntos.',
        'Ordenen sus cuentas juntos',
        'Mándales el enlace por WhatsApp o por donde prefieras.',
        'https://www.rindecol.online',
        'Compartir Rinde',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }

      await tester.tap(find.byTooltip('Copiar enlace'));
      await tester.pump();
      expect(clipboard, 'https://www.rindecol.online');
      expect(find.text('Enlace copiado.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Enlace copiado.'), findsNothing);
    });
  });

  group('Planes', () {
    testWidgets('los dos planes de ejemplo y nada para pagar', (tester) async {
      await _pump(tester, Routes.plans);
      for (final text in [
        'Así podrían verse cuando Rinde salga de la beta.',
        'Beta: aún no se cobra nada. Los precios y lo que incluye cada plan son ejemplos y pueden cambiar.',
        'Gratis',
        r'$ 0',
        'Lo que ya usas hoy.',
        'Vacas y negocios',
        'Pro',
        r'O $ 79.000 al año: ahorras 27 %.',
        'Alertas de gastos inusuales',
        'Lo nuevo de este plan aún no existe: son ideas.',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.textContaining(r'$ 9.000'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });

    test('precio y ahorro como la web', () {
      expect(formatPrice(9000), r'$ 9.000');
      expect(formatPrice(1234567), r'$ 1.234.567');
      expect(yearlySavings(proMonthly, proYearly), 27);
    });

    test('con otra moneda el precio dice COP y no un «\$» que parezca de ese país', () {
      expect(formatPrice(9000), r'$ 9.000');
      expect(formatPrice(9000, currency: 'USD'), 'COP 9.000');
    });
  });

  group('Lo que viene', () {
    testWidgets('lista las ideas, cambia de pestaña y votar suma y resta', (tester) async {
      await _pump(tester, Routes.roadmap);
      expect(find.text('Recordarme pagar el arriendo'), findsOneWidget);
      expect(find.text('En progreso'), findsOneWidget);
      expect(find.text('Registro por voz y sin conexión'), findsNothing);
      expect(find.text('42'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Votar por Recordarme pagar el arriendo. 42 votos'));
      await tester.pumpAndSettle();
      expect(find.text('43'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Votar por Recordarme pagar el arriendo. 43 votos'));
      await tester.pumpAndSettle();
      expect(find.text('42'), findsOneWidget);

      await tester.tap(find.text('Ya disponible'));
      await tester.pumpAndSettle();
      expect(find.text('Registro por voz y sin conexión'), findsOneWidget);
      expect(find.text('Disponible'), findsOneWidget);
      // Lo que ya está no se vota.
      expect(find.textContaining('Votar por'), findsNothing);
    });

    testWidgets('pedir una función: hasta 5 letras no se envía; luego da las gracias', (tester) async {
      await _pump(tester, Routes.roadmap);
      await tester.tap(find.text('Pedir una función'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué le falta a Rinde?'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.pump();
      expect(find.text('3 de 120'), findsOneWidget);
      expect(tester.widget<RindeButton>(find.widgetWithText(RindeButton, 'Enviar idea')).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'Leer el extracto del banco');
      await tester.pump();
      await tester.tap(find.text('Enviar idea'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Gracias por tu idea. La revisamos y, si entra al plan, aparecerá aquí para que todos la voten.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gracias por tu idea'), findsNothing);
    });

    testWidgets('en un escenario fijo de la demo votar no llega a ningún servidor', (tester) async {
      await _pump(tester, Routes.roadmap, scenario: 'planListo');
      await tester.tap(find.bySemanticsLabel('Votar por Recordarme pagar el arriendo. 42 votos'));
      await tester.pumpAndSettle();
      expect(find.text('Modo demostración: esta acción no llega a ningún servidor.'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
    });
  });

  for (final (name, theme) in [('claro', RindeTheme.light), ('oscuro', RindeTheme.dark)]) {
    testWidgets(
      '320 de ancho, con letra al 100 % y al 130 %, tema $name: las tres pantallas no se desbordan',
      (tester) async {
        for (final scale in [1.0, 1.3]) {
          for (final route in [Routes.invite, Routes.plans, Routes.roadmap]) {
            await _pump(tester, route, size: const Size(320, 568), textScale: scale, theme: theme);
            expect(tester.takeException(), isNull, reason: '$route ×$scale');
          }
        }
      },
    );
  }
}
