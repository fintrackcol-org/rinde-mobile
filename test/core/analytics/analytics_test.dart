import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/analytics/analytics.dart';

/// Firebase falso: guarda lo que le llega. [persisted] imita el valor que Firebase recuerda entre
/// arranques (el que gana sobre el manifiesto).
class FakeSink implements AnalyticsSink {
  FakeSink({this.persisted = false});
  bool persisted;
  final events = <(String, Map<String, Object>)>[];
  int resets = 0;

  @override
  Future<void> setCollectionEnabled(bool enabled) async => persisted = enabled;
  @override
  Future<void> reset() async => resets++;
  @override
  Future<void> log(String nombre, Map<String, Object> parametros) async => events.add((nombre, parametros));
  @override
  Future<void> logScreen(String pantalla, Map<String, Object> parametros) async =>
      events.add(('screen_view', parametros));
}

AnalyticsLayer layer(FakeSink sink, {bool sends = true, bool strict = false}) => AnalyticsLayer(
  sink: sink,
  sends: sends,
  ambiente: 'qa',
  plataforma: 'android',
  versionApp: '1.0.0+1',
  strict: strict,
);

void main() {
  test('arranca apagada: aunque Firebase recordara «encendida», la apaga y no manda nada', () async {
    final sink = FakeSink(persisted: true);
    final a = layer(sink);
    await pumpEventQueue();

    expect(sink.persisted, isFalse);
    a.track('rin_lesson_opened', {'leccion_id': 'L01'});
    a.screen('inicio');
    await pumpEventQueue();
    expect(sink.events, isEmpty);
  });

  test('encendida manda solo lo permitido, con ambiente, plataforma y versión', () async {
    final sink = FakeSink();
    final a = layer(sink);
    await a.setEnabled(true);
    expect(sink.persisted, isTrue);

    a.track('transaction_created', {'metodo': 'voz'});
    a.track('transaction_created', {'metodo': 'whatsapp'}); // valor fuera de la lista
    a.track('lesson_answer_submitted', {'leccion_id': 'L05', 'resultado': 'si'});
    a.screen('mi_plata');
    await pumpEventQueue();

    const base = {'ambiente': 'qa', 'plataforma': 'android', 'version_app': '1.0.0+1'};
    expect(sink.events.map((e) => e.$1), ['transaction_created', 'lesson_answer_submitted', 'screen_view']);
    expect(sink.events.map((e) => e.$2), [
      {...base, 'metodo': 'voz'},
      {...base, 'leccion_id': 'L05', 'resultado': 'si'},
      {...base, 'pantalla': 'mi_plata'},
    ]);
  });

  group('las 6 llaves prohibidas se rechazan, también con mayúsculas, tildes o dentro de otra palabra', () {
    for (final llave in ['monto', 'texto', 'emocion', 'kakeibo', 'perfil', 'respuesta']) {
      test(llave, () async {
        final sink = FakeSink();
        final a = layer(sink);
        await a.setEnabled(true);
        // En la versión publicada se descarta el evento completo.
        a.track('kakeibo_classified', {'pantalla': 'anotar', llave: 'x'});
        a.track('kakeibo_classified', {'pantalla': 'anotar', 'mi_${llave.toUpperCase()}_total': 1});
        await pumpEventQueue();
        expect(sink.events, isEmpty);
        // En depuración lanza error.
        expect(
          () => layer(FakeSink(), strict: true).track('kakeibo_classified', {llave: 'x'}),
          throwsArgumentError,
        );
      });
    }
    test('con tilde: emoción', () {
      expect(problemaDelEvento('kakeibo_classified', {'Emoción': 'feliz'}), contains('prohibida'));
    });
  });

  test('fuera del catálogo: evento, parámetro o valor desconocido no pasan', () {
    expect(problemaDelEvento('onboarding_completed', {}), isNotNull); // se mide en el servidor
    expect(problemaDelEvento('rin_lesson_opened', {'leccion_id': 'L36'}), isNotNull);
    expect(problemaDelEvento('rin_lesson_opened', {'leccion_id': 'l01'}), isNotNull);
    expect(problemaDelEvento('rin_lesson_opened', {'pantalla': 'inicio'}), isNotNull); // no es de ese evento
    expect(problemaDelEvento('balance_reviewed', {'pantalla': '45000'}), isNotNull); // un monto escondido
    expect(problemaDelEvento('spending_reflection_skipped', {'paso': 21}), isNotNull);
    expect(problemaDelEvento('spending_reflection_skipped', {'paso': '3'}), isNotNull);
    expect(problemaDelEvento('balance_confidence_rated', {'resultado': 'sí'}), isNotNull);
    expect(problemaDelEvento('account_created', {'metodo': 'voz'}), isNotNull);
    expect(problemaDelEvento('account_created', {'metodo': 'google'}), isNull);
    expect(problemaDelEvento('weekly_review_completed', {}), isNull);
    expect(() => layer(FakeSink(), strict: true).screen('login'), throwsArgumentError);
  });

  test('el catálogo cumple los límites de Firebase', () {
    final nombre = RegExp(r'^[a-z][a-z0-9_]{0,39}$');
    for (final e in eventos.keys) {
      expect(nombre.hasMatch(e), isTrue, reason: e);
      expect(e.startsWith(RegExp('firebase_|google_|ga_')), isFalse, reason: e);
    }
    for (final p in pantallas) {
      expect(p.length <= 100, isTrue, reason: p);
    }
  });

  test('sin envío (depuración o demostración): valida pero nunca enciende ni manda', () async {
    final sink = FakeSink();
    final a = layer(sink, sends: false);
    await a.setEnabled(true);
    a.track('weekly_review_completed');
    await pumpEventQueue();
    expect(sink.persisted, isFalse);
    expect(sink.events, isEmpty);
  });

  test('sin Firebase no hace nada ni falla', () async {
    final a = AnalyticsLayer(sink: null, sends: true, ambiente: 'qa', plataforma: 'android');
    await a.setEnabled(true);
    a.track('weekly_review_completed');
    a.shutdown();
  });

  test('segundo plano: se apaga y Firebase queda apagado para el próximo arranque', () async {
    final sink = FakeSink();
    final a = layer(sink);
    await a.setEnabled(true);
    a.pause();
    await pumpEventQueue();
    expect(a.enabled, isFalse);
    expect(sink.persisted, isFalse);
    a.track('weekly_review_completed');
    await pumpEventQueue();
    expect(sink.events, isEmpty);
  });

  test('shutdown apaga, borra lo del teléfono y descarta lo que venía de la sesión anterior', () async {
    final sink = FakeSink();
    final a = layer(sink);
    await a.setEnabled(true);
    final antes = a.session;
    a.shutdown();
    await pumpEventQueue();
    expect(sink.persisted, isFalse);
    expect(sink.resets, 1);

    // La cuenta nueva da permiso; un evento que esperaba al servidor desde la sesión anterior no sale.
    await a.setEnabled(true);
    a.track('first_transaction_created', {'metodo': 'texto'}, antes);
    a.track('first_transaction_created', {'metodo': 'texto'}, a.session);
    await pumpEventQueue();
    expect(sink.events.length, 1);
  });

  test('si Firebase falla, la app sigue', () async {
    final a = AnalyticsLayer(sink: _Broken(), sends: true, ambiente: 'qa', plataforma: 'ios');
    await expectLater(a.setEnabled(false), throwsA(isA<StateError>()));
    a.pause();
    a.shutdown();
    await pumpEventQueue();
  });
}

class _Broken implements AnalyticsSink {
  @override
  Future<void> setCollectionEnabled(bool enabled) => Future.error(StateError('sin Firebase'));
  @override
  Future<void> reset() => Future.error(StateError('sin Firebase'));
  @override
  Future<void> log(String nombre, Map<String, Object> parametros) => Future.error(StateError('x'));
  @override
  Future<void> logScreen(String pantalla, Map<String, Object> parametros) => Future.error(StateError('x'));
}
