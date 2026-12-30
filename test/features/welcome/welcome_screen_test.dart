import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/welcome/presentation/welcome_screen.dart';

/// Bienvenida dentro de un GoRouter propio con destinos falsos. Con [language] en o pt usa las
/// traducciones generadas (assets/l10n).
Widget _app({double textScale = 1, bool still = false, String language = 'es'}) {
  final router = GoRouter(
    initialLocation: Routes.welcome,
    routes: [
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(
        path: Routes.welcomeQuestions,
        builder: (_, state) => Text('preguntas falsas ${state.uri.queryParameters['objetivo']}'),
      ),
      GoRoute(path: Routes.login, builder: (_, _) => const Text('login falso')),
    ],
  );
  return ProviderScope(
    overrides: [
      if (language != 'es')
        trProvider.overrideWithValue(
          Tr(
            language,
            (jsonDecode(File('assets/l10n/$language.json').readAsStringSync()) as Map).cast<String, String>(),
          ),
        ),
    ],
    child: MaterialApp.router(
      theme: RindeTheme.public,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: still),
        child: child!,
      ),
    ),
  );
}

void _phone(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const _goals = ['Llegar al próximo pago', 'Organizar mis cuotas', 'Empezar a ahorrar', 'Entender mis gastos'];

Future<void> _open(WidgetTester tester, {Size size = const Size(390, 844), double textScale = 1}) async {
  _phone(tester, size);
  await tester.pumpWidget(_app(textScale: textScale));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.pump();
  await tester.tap(find.text(text));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('P01A: Rin, saludo, pregunta, los 4 objetivos, «Continuar» y «Ya tengo cuenta»', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(find.text('¡Hola! Soy Rin.'), findsOneWidget);
    expect(find.text('Elige por dónde quieres empezar.'), findsOneWidget);
    expect(find.bySemanticsLabel('Rin, la mascota de Rinde, te saluda'), findsOneWidget);
    expect(find.bySemanticsLabel('Tu objetivo. 1 de 3'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('¿Qué quieres resolver con tu plata hoy?')),
      isSemantics(isHeader: true, label: '¿Qué quieres resolver con tu plata hoy?'),
    );
    for (final goal in _goals) {
      expect(find.text(goal), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel(goal)),
        isSemantics(
          label: goal,
          isButton: true,
          isInMutuallyExclusiveGroup: true,
          hasCheckedState: true,
          isChecked: false,
          hasTapAction: true,
        ),
      );
      expect(tester.getSize(find.widgetWithText(InkWell, goal)).height, greaterThanOrEqualTo(48));
    }
    expect(find.text('Continuar'), findsOneWidget);
    expect(find.text('Ya tengo cuenta'), findsOneWidget);
    // Construido, pero oculto hasta que exista la ruta de invitado (B04-10, B04-11).
    expect(find.text('Ir a Inicio como invitado'), findsNothing);
    // No se pregunta el país.
    expect(find.textContaining('país'), findsNothing);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('se elige un solo objetivo: tocar otro cambia la elección', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    await _tap(tester, 'Organizar mis cuotas');
    expect(tester.getSemantics(find.bySemanticsLabel('Organizar mis cuotas')), isSemantics(isChecked: true));
    await _tap(tester, 'Empezar a ahorrar');
    expect(tester.getSemantics(find.bySemanticsLabel('Organizar mis cuotas')), isSemantics(isChecked: false));
    expect(tester.getSemantics(find.bySemanticsLabel('Empezar a ahorrar')), isSemantics(isChecked: true));
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('«Continuar» está apagado sin elección, el lector lo dice y no navega', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Continuar')),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: false, hasTapAction: false),
    );
    await _tap(tester, 'Continuar');
    expect(find.text('¿Qué quieres resolver con tu plata hoy?'), findsOneWidget);
    expect(find.textContaining('preguntas falsas'), findsNothing);
    await _tap(tester, 'Entender mis gastos');
    expect(
      tester.getSemantics(find.bySemanticsLabel('Continuar')),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('un doble toque en «Continuar» abre las preguntas una sola vez', (tester) async {
    await _open(tester);
    await _tap(tester, 'Llegar al próximo pago');
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.tap(find.text('Continuar'), warnIfMissed: false);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    final router = GoRouter.of(tester.element(find.text('preguntas falsas llegar')));
    expect(
      router.routerDelegate.currentConfiguration.matches,
      hasLength(2),
      reason: 'bienvenida + preguntas',
    );
    // Al volver, «Continuar» sirve de nuevo.
    router.pop();
    await tester.pump(const Duration(seconds: 1));
    await _tap(tester, 'Continuar');
    expect(find.text('preguntas falsas llegar'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cumple las pautas de toque y contraste, sin elegir y con un objetivo elegido', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    // pump y no pumpAndSettle: Rin se mueve sin parar.
    await tester.pump(const Duration(seconds: 2));
    for (final picked in [false, true]) {
      if (picked) await _tap(tester, 'Organizar mis cuotas');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  for (final (goal, value) in [
    ('Llegar al próximo pago', 'llegar'),
    ('Organizar mis cuotas', 'deudas'),
    ('Empezar a ahorrar', 'ahorro'),
    ('Entender mis gastos', 'gastos'),
  ]) {
    testWidgets('«$goal» y «Continuar» abren las preguntas con objetivo=$value', (tester) async {
      await _open(tester);
      await _tap(tester, goal);
      await _tap(tester, 'Continuar');
      expect(find.text('preguntas falsas $value'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('«Ya tengo cuenta» abre el login', (tester) async {
    await _open(tester);
    await _tap(tester, 'Ya tengo cuenta');
    expect(find.text('login falso'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a 320x568 con texto 1,3x no se desborda y deja llegar a «Continuar»', (tester) async {
    await _open(tester, size: const Size(320, 568), textScale: 1.3);
    expect(tester.takeException(), isNull);
    await _tap(tester, 'Entender mis gastos');
    await tester.ensureVisible(find.text('Continuar'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Continuar')).bottom, lessThanOrEqualTo(568));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('con movimiento reducido no deja animaciones pendientes', (tester) async {
    _phone(tester, const Size(390, 844));
    await tester.pumpWidget(_app(still: true));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('¿Qué quieres resolver con tu plata hoy?'), findsOneWidget);
  });

  for (final (language, title, goal, login) in [
    (
      'en',
      'What do you want to sort out with your money today?',
      'Organize my installments',
      'I already have an account',
    ),
    ('pt', 'O que você quer resolver com seu dinheiro hoje?', 'Organizar minhas parcelas', 'Já tenho conta'),
  ]) {
    testWidgets('en $language no queda texto en español ni se desborda a 320 con texto 1,3x', (tester) async {
      _phone(tester, const Size(320, 568));
      await tester.pumpWidget(_app(textScale: 1.3, language: language));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      expect(find.text(title), findsOneWidget);
      expect(find.text(goal), findsOneWidget);
      expect(find.text(login), findsOneWidget);
      for (final spanish in [
        '¿Qué quieres resolver con tu plata hoy?',
        '¡Hola! Soy Rin.',
        'Continuar',
        ..._goals,
      ]) {
        if (language == 'pt' && spanish == 'Continuar') continue; // igual en portugués
        expect(find.text(spanish), findsNothing, reason: spanish);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
