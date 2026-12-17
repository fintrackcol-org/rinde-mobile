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
      GoRoute(path: Routes.welcomeQuestions, builder: (_, _) => const Text('preguntas falsas')),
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

void main() {
  testWidgets('muestra a Rin, el título, las dos promesas, «Empezar» y el enlace de login', (tester) async {
    _phone(tester, const Size(390, 844));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('¿Cuánto puedes gastar hasta que te vuelva a entrar plata?'), findsOneWidget);
    expect(find.text('Contamos también tus cuotas.'), findsOneWidget);
    expect(find.text('Gratis para empezar'), findsOneWidget);
    expect(find.text('Sin conectar tu banco'), findsOneWidget);
    // B01-2: ya no se pide crear la cuenta en esta pantalla.
    expect(find.text('Empezar sin cuenta'), findsNothing);
    expect(find.textContaining('Crea tu cuenta'), findsNothing);
    expect(find.bySemanticsLabel('Rin, la mascota de Rinde, te saluda'), findsOneWidget);
    expect(find.bySemanticsLabel('Rinde'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('¿Cuánto puedes gastar hasta que te vuelva a entrar plata?')),
      isSemantics(isHeader: true, label: '¿Cuánto puedes gastar hasta que te vuelva a entrar plata?'),
    );
    expect(
      tester.getSemantics(find.text('Empezar')),
      isSemantics(
        label: 'Empezar',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    // «Ya tengo cuenta» es un enlace discreto, no un segundo botón, pero se toca igual de fácil.
    expect(
      tester.getSemantics(find.text('Ya tengo cuenta')),
      isSemantics(
        label: 'Ya tengo cuenta',
        isLink: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    for (final label in ['Empezar', 'Ya tengo cuenta']) {
      expect(tester.getSize(find.widgetWithText(InkWell, label)).height, greaterThanOrEqualTo(48));
    }
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  for (final (label, destination) in [('Empezar', 'preguntas falsas'), ('Ya tengo cuenta', 'login falso')]) {
    testWidgets('«$label» abre su pantalla', (tester) async {
      _phone(tester, const Size(390, 844));
      await tester.pumpWidget(_app());
      await tester.pump(const Duration(milliseconds: 600));

      await tester.ensureVisible(find.text(label));
      await tester.pump();
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(destination), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a 320x568 con texto 1,3x no se desborda y deja llegar a los botones', (tester) async {
    _phone(tester, const Size(320, 568));
    await tester.pumpWidget(_app(textScale: 1.3));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('Gratis para empezar'), findsOneWidget);
    expect(find.text('Sin conectar tu banco'), findsOneWidget);

    await tester.ensureVisible(find.text('Ya tengo cuenta'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('Ya tengo cuenta')).bottom, lessThanOrEqualTo(568));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('con movimiento reducido no deja animaciones pendientes', (tester) async {
    _phone(tester, const Size(390, 844));
    await tester.pumpWidget(_app(still: true));
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
    expect(find.text('¿Cuánto puedes gastar hasta que te vuelva a entrar plata?'), findsOneWidget);
    expect(find.text('Gratis para empezar'), findsOneWidget);
    expect(find.text('Sin conectar tu banco'), findsOneWidget);
  });

  testWidgets('con movimiento reducido, a 320 y letra 1,3x tampoco se desborda', (tester) async {
    _phone(tester, const Size(320, 568));
    await tester.pumpWidget(_app(textScale: 1.3, still: true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.ensureVisible(find.text('Ya tengo cuenta'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final (language, title, start, promises, login) in [
    (
      'en',
      'How much can you spend until money comes in again?',
      'Start',
      ['Free to start', 'No bank connection'],
      'I already have an account',
    ),
    (
      'pt',
      'Quanto você pode gastar até entrar dinheiro de novo?',
      'Começar',
      ['Grátis para começar', 'Sem conectar seu banco'],
      'Já tenho conta',
    ),
  ]) {
    testWidgets('en $language no queda texto en español ni se desborda a 320 con texto 1,3x', (tester) async {
      _phone(tester, const Size(320, 568));
      await tester.pumpWidget(_app(textScale: 1.3, language: language));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      expect(find.text(title), findsOneWidget);
      expect(find.text(start), findsOneWidget);
      for (final promise in promises) {
        expect(find.text(promise), findsOneWidget);
      }
      expect(find.text(login), findsOneWidget);
      for (final spanish in [
        '¿Cuánto puedes gastar hasta que te vuelva a entrar plata?',
        'Gratis para empezar',
        'Sin conectar tu banco',
        'Empezar',
        'Ya tengo cuenta',
      ]) {
        expect(find.text(spanish), findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
