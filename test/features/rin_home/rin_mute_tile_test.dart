import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/rin_home/application/rin_home_providers.dart';
import 'package:rinde_mobile/features/rin_home/data/rin_prefs.dart';
import 'package:rinde_mobile/features/rin_home/presentation/rin_mute_tile.dart';

Session _account(String id) => Session(
  user: AuthUser(id: id, email: '$id@correo.test'),
  accessToken: 'a',
  refreshToken: 'r',
);

/// Una apertura de la app con lo que quedó guardado en [prefs]. Otra llamada es reabrirla.
Future<ProviderContainer> _open(WidgetTester tester, RinPrefs prefs, Session session) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        appConfigProvider.overrideWithValue(
          AppConfig(apiBaseUrl: '', environment: 'local', demoMode: session.demo),
        ),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage(session)),
        rinPrefsProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(
        theme: RindeTheme.light,
        home: const Scaffold(body: RinMuteTile()),
      ),
    ),
  );
  final container = ProviderScope.containerOf(tester.element(find.byType(RinMuteTile)));
  await container.read(sessionControllerProvider.future);
  await tester.pumpAndSettle();
  expect(container.read(accountProvider)?.user.id, session.user.id);
  return container;
}

bool _on(WidgetTester tester) => tester.widget<Switch>(find.byType(Switch)).value;

Future<void> _toggle(WidgetTester tester) async {
  await tester.tap(find.byType(Switch));
  await tester.pumpAndSettle();
}

/// Lee cuando la prueba lo diga.
class _SlowPrefs extends MemoryRinPrefs {
  final reads = <String, Completer<bool>>{};

  @override
  Future<bool> muted(String userId) => (reads[userId] ??= Completer()).future;
}

/// El llavero del teléfono; con [broken], falla siempre.
class _Keychain implements FlutterSecureStorage {
  final data = <String, String>{};
  bool broken = false;

  @override
  dynamic noSuchMethod(Invocation call) {
    final key = call.namedArguments[#key] as String;
    if (broken) return Future<String?>.error(StateError('llavero'));
    switch (call.memberName) {
      case #read:
        return Future<String?>.value(data[key]);
      case #write:
        data[key] = call.namedArguments[#value] as String;
        return Future<void>.value();
      case #delete:
        data.remove(key);
        return Future<void>.value();
    }
    throw UnimplementedError('${call.memberName}');
  }
}

void main() {
  testWidgets('viene encendido; al apagarlo se guarda y al encenderlo se olvida', (tester) async {
    final prefs = MemoryRinPrefs();
    await _open(tester, prefs, _account('ana'));
    expect(find.text('Rin en el Inicio'), findsOneWidget);
    expect(_on(tester), isTrue);

    await _toggle(tester);
    expect(_on(tester), isFalse);
    expect(prefs.silenced, {'ana'});

    await _toggle(tester);
    expect(_on(tester), isTrue);
    expect(prefs.silenced, isEmpty);
  });

  testWidgets('sigue apagado al reabrir la app, y otra cuenta arranca encendida', (tester) async {
    final prefs = MemoryRinPrefs();
    await _open(tester, prefs, _account('ana'));
    await _toggle(tester);

    await _open(tester, prefs, _account('ana'));
    expect(_on(tester), isFalse);

    await _open(tester, prefs, _account('beto'));
    expect(_on(tester), isTrue);
    expect(prefs.silenced, {'ana'});
  });

  testWidgets('la demostración cambia en pantalla, pero no guarda', (tester) async {
    final prefs = MemoryRinPrefs();
    await _open(tester, prefs, Session.demo('nuevo'));
    await _toggle(tester);
    expect(_on(tester), isFalse);
    expect(prefs.silenced, isEmpty);

    await _open(tester, prefs, Session.demo('nuevo'));
    expect(_on(tester), isTrue);
  });

  testWidgets('no se puede tocar hasta saber qué estaba guardado', (tester) async {
    final prefs = _SlowPrefs();
    final container = await _open(tester, prefs, _account('ana'));
    expect(container.read(rinMutedProvider), isNull);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);

    prefs.reads['ana']!.complete(true);
    await tester.pumpAndSettle();
    expect(_on(tester), isFalse);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNotNull);
  });

  testWidgets('una lectura tardía no pisa lo que ya se eligió', (tester) async {
    final prefs = _SlowPrefs();
    final container = await _open(tester, prefs, _account('ana'));
    await container.read(rinMutedProvider.notifier).set(true);
    prefs.reads['ana']!.complete(false);
    await tester.pumpAndSettle();
    expect(container.read(rinMutedProvider), isTrue);
  });

  testWidgets('letra a 2,0 en 320 de ancho: no se corta, y el lector lee un solo interruptor', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, MemoryRinPrefs(), _account('ana'));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(RinMuteTile)).height, greaterThanOrEqualTo(52));
    expect(
      tester.getSemantics(find.byType(RinMuteTile)),
      isSemantics(label: 'Rin en el Inicio', hasToggledState: true, isToggled: true, hasTapAction: true),
    );
    handle.dispose();
  });

  group('en el llavero del teléfono', () {
    test('una llave por cuenta, y encenderlo la quita', () async {
      final keychain = _Keychain();
      final prefs = SecureRinPrefs(keychain);
      expect(await prefs.muted('ana'), isFalse);
      await prefs.setMuted('ana', true);
      expect(keychain.data, {'rinde.rinSilenciado.ana': '1'});
      expect(await prefs.muted('ana'), isTrue);
      expect(await prefs.muted('beto'), isFalse);
      await prefs.setMuted('ana', false);
      expect(keychain.data, isEmpty);
    });

    test('si el llavero falla, Rin queda encendido y la app sigue', () async {
      final prefs = SecureRinPrefs(_Keychain()..broken = true);
      await prefs.setMuted('ana', true);
      expect(await prefs.muted('ana'), isFalse);
    });
  });
}
