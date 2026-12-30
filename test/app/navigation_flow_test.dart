import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/app.dart';
import 'package:rinde_mobile/app/router.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/auth/presentation/login_screen.dart';
import 'package:rinde_mobile/features/auth/presentation/register_screen.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/onboarding/presentation/steps/payments_step.dart';
import 'package:rinde_mobile/features/onboarding/presentation/steps/enough_step.dart';
import 'package:rinde_mobile/features/welcome/presentation/welcome_screen.dart';

/// Recorrido real con el router de la app: bienvenida → login → registro (selector) → atrás.
void main() {
  Future<void> pumpApp(WidgetTester tester, {DraftStore? drafts}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionStorageProvider.overrideWithValue(MemorySessionStorage()),
          draftStoreProvider.overrideWithValue(drafts ?? MemoryDraftStore()),
        ],
        child: MediaQuery(
          // Del teléfono (la letra que se prueba), sin animaciones.
          data: MediaQueryData.fromView(tester.view).copyWith(disableAnimations: true),
          child: const RindeApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('con la letra del teléfono al 170 %, la app la deja en su tope de 130 %', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.7;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    final scaler = MediaQuery.textScalerOf(tester.element(find.byType(WelcomeScreen)));
    expect(kMaxTextScale, 1.3);
    expect(scaler.scale(16), 16 * kMaxTextScale);
  });

  testWidgets('sin sesión abre la bienvenida', (tester) async {
    await pumpApp(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('elegir objetivo y «Continuar» abre las preguntas sin pedir cuenta y atrás vuelve', (
    tester,
  ) async {
    final drafts = MemoryDraftStore();
    await pumpApp(tester, drafts: drafts);
    await tester.tap(find.text('Organizar mis cuotas'));
    await tester.pump();
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.byType(EnoughStep), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(
      (await drafts.read('anon') as Map)['improveFirst'],
      'deudas',
      reason: 'B02-1 guarda lo que eligió',
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(find.byType(RegisterScreen), findsNothing);

    expect(await tester.binding.handlePopRoute(), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });

  testWidgets('cerrar y abrir la app sigue en la misma pregunta; atrás muestra el objetivo marcado', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final drafts = MemoryDraftStore();
    await pumpApp(tester, drafts: drafts);
    await tester.tap(find.text('Organizar mis cuotas'));
    await tester.pump();
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Llego con lo justo'));
    await tester.pump();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.byType(PaymentsStep), findsOneWidget);

    // Cerrar la app: al volver no queda nada en memoria, solo el borrador.
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, drafts: drafts);
    expect(find.byType(PaymentsStep), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(EnoughStep), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Organizar mis cuotas')),
      isSemantics(hasCheckedState: true, isChecked: true),
    );
    // «Continuar» ya sirve, y elegir otro objetivo lo cambia.
    await tester.tap(find.text('Empezar a ahorrar'));
    await tester.pump();
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.byType(EnoughStep), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect((await drafts.read('anon') as Map)['improveFirst'], 'ahorro');
    semantics.dispose();
  });

  testWidgets('sin un objetivo que se entienda, abre la bienvenida y no pierde lo guardado', (tester) async {
    for (final draft in <Map<String, dynamic>>[
      {'v': 1, 'position': 8},
      {'v': 2, 'position': 8, 'improveFirst': 'otra cosa'},
      {'v': 99, 'position': 8, 'improveFirst': 'deudas'},
    ]) {
      final drafts = MemoryDraftStore();
      await drafts.write('anon', draft);
      await pumpApp(tester, drafts: drafts);
      expect(find.byType(WelcomeScreen), findsOneWidget, reason: '$draft');
      // El de una app más nueva queda aparte.
      expect(jsonDecode(drafts.data.values.single), draft);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('el objetivo que llega en la ruta queda guardado al pasar a segundo plano', (tester) async {
    final drafts = MemoryDraftStore();
    await pumpApp(tester, drafts: drafts);
    final router = ProviderScope.containerOf(tester.element(find.byType(WelcomeScreen))).read(routerProvider);
    unawaited(router.push('${Routes.welcomeQuestions}?objetivo=deudas'));
    await tester.pumpAndSettle();
    expect(find.byType(EnoughStep), findsOneWidget);
    // Antes de que venza la espera de escritura no se ha guardado nada: lo guarda el cambio de estado.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect((await drafts.read('anon') as Map)['improveFirst'], 'deudas');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('el selector cambia de login a registro y atrás vuelve a la bienvenida', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Ya tengo cuenta'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.byType(LoginScreen), findsNothing);

    await tester.tap(find.text('Iniciar sesión').first);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);

    // Atrás del sistema: vuelve a la bienvenida, no sale de la app.
    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue);
    expect(find.byType(WelcomeScreen), findsOneWidget);
  });
}
