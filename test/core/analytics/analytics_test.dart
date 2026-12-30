import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/analytics/analytics.dart';

import '../../support/fake_analytics.dart';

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
        // Se rechaza por ser prohibida, no solo por no estar en la lista del evento.
        expect(problemaDelEvento('kakeibo_classified', {llave: 'x'}), contains('prohibida'));
        expect(
          problemaDelEvento('kakeibo_classified', {'mi_${llave.toUpperCase()}_total': 1}),
          contains('prohibida'),
        );
        // En depuración lanza error.
        expect(
          () => layer(FakeSink(), strict: true).track('kakeibo_classified', {llave: 'x'}),
          throwsA(isA<ArgumentError>().having((e) => '${e.message}', 'mensaje', contains('prohibida'))),
        );
      });
    }
    test('con tildes, tildes sueltas u otros alfabetos', () {
      for (final llave in [
        'Emoción',
        'MONTÓ',
        'mo\u0301nto',
        'm\u043Ento',
        '\uFF4D\uFF4F\uFF4E\uFF54\uFF4F',
      ]) {
        expect(problemaDelEvento('kakeibo_classified', {llave: 'x'}), contains('prohibida'), reason: llave);
      }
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

  test('B25-1: cada evento acepta solo los métodos de su grupo y nada privado', () {
    for (final (evento, metodo) in [
      ('budget_method_recommended', 'envelopes'),
      ('budget_method_changed', 'cash_flow'),
      ('savings_method_selected', 'pay_yourself_first'),
      ('debt_method_recommended', 'snowball'),
      ('debt_method_selected', 'current'),
      ('debt_plan_activated', 'avalanche'),
      ('agent_action_failed', 'preparar_presupuesto'),
    ]) {
      expect(problemaDelEvento(evento, {'metodo': metodo}), isNull, reason: evento);
    }
    expect(problemaDelEvento('budget_reviewed', {'pantalla': 'presupuestos'}), isNull);
    expect(problemaDelEvento('premium_offer_selected', {'pantalla': 'cuenta'}), isNull);
    expect(problemaDelEvento('debt_reviewed', {}), isNull);
    expect(problemaDelEvento('trial_activated', {}), isNull);

    // Métodos de otro grupo: «seguir como va» se elige, no se recomienda.
    expect(problemaDelEvento('debt_method_recommended', {'metodo': 'current'}), isNotNull);
    expect(problemaDelEvento('budget_method_selected', {'metodo': 'zero_based'}), isNotNull);
    expect(problemaDelEvento('agent_action_confirmed', {'metodo': 'voz'}), isNotNull);
    // Ni el diagnóstico, ni el código del error, ni el motivo de no seguir (decisiones 2 y 3).
    expect(problemaDelEvento('debt_reviewed', {'paymentLevel': 'high'}), isNotNull);
    expect(problemaDelEvento('agent_action_failed', {'codigo': 'ACTION_EXPIRED'}), isNotNull);
    expect(problemaDelEvento('subscription_feedback_submitted', {'motivo': 'caro'}), isNotNull);
    expect(problemaDelEvento('premium_demo_completed', {}), isNotNull);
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

  test('si Firebase falla, la app sigue: nada lanza', () async {
    final a = AnalyticsLayer(sink: _Broken(), sends: true, ambiente: 'qa', plataforma: 'ios');
    await a.setEnabled(true);
    a.track('weekly_review_completed');
    a.pause();
    a.shutdown();
    await pumpEventQueue();
  });

  test('un permiso que llega tarde de la sesión anterior no la enciende', () async {
    final sink = FakeSink();
    final a = layer(sink);
    final antes = a.session; // se leyó antes de pedir /users/me
    a.shutdown(); // la persona salió mientras tanto
    await a.setEnabled(true, session: antes);
    expect(a.enabled, isFalse);
    expect(sink.persisted, isFalse);
    await a.setEnabled(true, session: a.session);
    expect(a.enabled, isTrue);
  });

  test('en segundo plano no se enciende; al volver, sí cuando se lee el permiso', () async {
    final sink = FakeSink();
    final a = layer(sink);
    a.pause();
    await a.setEnabled(true);
    expect(a.enabled, isFalse);
    expect(sink.persisted, isFalse);
    a.resumed();
    expect(a.enabled, isFalse); // volver no la enciende sola
    await a.setEnabled(true);
    expect(a.enabled, isTrue);
  });

  test('las llamadas a Firebase llegan en orden: un apagado no se adelanta a un encendido lento', () async {
    final sink = FakeSink(slowOn: true);
    final a = layer(sink);
    unawaited(a.setEnabled(true));
    a.pause();
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(sink.persisted, isFalse);
  });

  testWidgets('el ciclo de vida de la app: a segundo plano o cerrada se apaga', (tester) async {
    final sink = FakeSink();
    final a = layer(sink);
    final listener = watchLifecycle(a);
    addTearDown(listener.dispose);
    await a.setEnabled(true);
    final binding = tester.binding;
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      binding.handleAppLifecycleStateChanged(state);
    }
    expect(a.enabled, isFalse);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(a.enabled, isFalse); // sigue apagada hasta leer el permiso
    await a.setEnabled(true);
    expect(a.enabled, isTrue);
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
