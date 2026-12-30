/// Capa de analítica (E0-9). Toda la app manda eventos por aquí y nada más llama a Firebase.
///
/// Reglas (catálogo de eventos E0-8, fintrack/ml/docs/catalogo_eventos.md; eventos de B25-1,
/// fintrack/docs/contratos/eventos.md, y contrato E0-15 V1.1):
/// - Arranca apagada y sin cola: lo que pasa con la capa apagada no se envía nunca.
/// - Solo eventos, parámetros y valores de la lista cerrada del catálogo. Nunca montos, textos,
///   emociones, Kakeibo, perfil ni respuestas.
/// - Sin Firebase, en modo demostración o en una versión de depuración no envía nada.
library;

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';

abstract class Analytics {
  /// Enciende o apaga el envío. Solo la enciende el permiso leído de GET /users/me en esta sesión
  /// (DataConsentController, E0-17). Quien la llame pasa el [session]
  /// que leyó antes de pedir /users/me: una respuesta tardía de la sesión anterior no la enciende.
  /// Nunca lanza: si Firebase falla, la app sigue.
  Future<void> setEnabled(bool enabled, {int? session});

  /// Apaga y borra lo que quedó en el teléfono, sin esperar. Va en la primera línea de cada salida
  /// de la cuenta, antes de cualquier `await` (catálogo §4.2).
  void shutdown();

  /// Sube con cada [shutdown]. Quien manda un evento después de esperar al servidor lo lee antes y lo
  /// pasa en [track], para que no salga un evento de la sesión anterior.
  int get session;

  /// Solo eventos, parámetros y valores del catálogo (§2, §3 y §5). Si algo no está permitido, en
  /// depuración lanza [ArgumentError] y en la versión publicada descarta el evento completo.
  void track(String nombre, [Map<String, Object> parametros = const {}, int? session]);

  /// Envía `screen_view` con el parámetro `pantalla` (catálogo §5.5).
  void screen(String pantalla);
}

/// Apagada del todo: la que se usa sin `main.dart` (pruebas de pantallas).
class OffAnalytics implements Analytics {
  const OffAnalytics();
  @override
  Future<void> setEnabled(bool enabled, {int? session}) async {}
  @override
  void shutdown() {}
  @override
  int get session => 0;
  @override
  void track(String nombre, [Map<String, Object> parametros = const {}, int? session]) {}
  @override
  void screen(String pantalla) {}
}

final analyticsProvider = Provider<Analytics>((ref) => const OffAnalytics());

/// Lo que la capa usa de Firebase. Separado para probarla con uno falso.
abstract class AnalyticsSink {
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> reset();
  Future<void> log(String nombre, Map<String, Object> parametros);
  Future<void> logScreen(String pantalla, Map<String, Object> parametros);
}

class _FirebaseSink implements AnalyticsSink {
  FirebaseAnalytics get _fa => FirebaseAnalytics.instance;
  @override
  Future<void> setCollectionEnabled(bool enabled) => _fa.setAnalyticsCollectionEnabled(enabled);
  @override
  Future<void> reset() => _fa.resetAnalyticsData();
  @override
  Future<void> log(String nombre, Map<String, Object> parametros) =>
      _fa.logEvent(name: nombre, parameters: parametros);
  @override
  Future<void> logScreen(String pantalla, Map<String, Object> parametros) =>
      _fa.logScreenView(screenName: pantalla, parameters: parametros);
}

/// main.dart, después de arrancar Firebase. Apaga la recolección de entrada: Firebase recuerda el
/// último valor y en el siguiente arranque ese gana sobre el manifiesto (catálogo §4.2).
Analytics startAnalytics(AppConfig config) {
  final layer = AnalyticsLayer(
    sink: Firebase.apps.isEmpty ? null : _FirebaseSink(),
    sends: !kDebugMode && !config.demoMode,
    ambiente: config.environment == 'production' ? 'prod' : 'qa',
    plataforma: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
    versionApp: config.appVersion,
  );
  watchLifecycle(layer);
  return layer;
}

/// Al pasar a segundo plano se apaga: así el próximo arranque en frío empieza apagado (§4.2.1).
/// Al volver sigue apagada hasta que el permiso se lea otra vez (§4.2.2).
@visibleForTesting
AppLifecycleListener watchLifecycle(AnalyticsLayer layer) =>
    AppLifecycleListener(onPause: layer.pause, onDetach: layer.pause, onResume: layer.resumed);

class AnalyticsLayer implements Analytics {
  /// [sends] false (depuración o demostración): valida igual, pero nunca enciende ni envía.
  /// [strict]: lanza error ante algo prohibido en vez de descartarlo en silencio.
  AnalyticsLayer({
    required this._sink,
    required this.sends,
    required String ambiente,
    required String plataforma,
    String versionApp = '',
    bool? strict,
  }) : _strict = strict ?? kDebugMode,
       _base = {
         'ambiente': ambiente,
         'plataforma': plataforma,
         // atajo: sin package_info en la app, la versión llega por APP_VERSION (config/*.json); Firebase
         // igual registra app_version solo. Si hace falta siempre, agregar package_info_plus.
         if (versionApp.isNotEmpty) 'version_app': versionApp,
       } {
    _call(() => _sink?.setCollectionEnabled(false));
  }

  final AnalyticsSink? _sink;
  final bool sends;
  final bool _strict;
  final Map<String, Object> _base;
  bool _enabled = false;
  bool _background = false;
  int _session = 0;
  // Una sola fila de llamadas a Firebase: en Android el plugin las corre en hilos distintos y un
  // «apagar» podría llegar antes que un «encender» anterior.
  Future<void> _queue = Future.value();

  bool get enabled => _enabled;

  @override
  int get session => _session;

  @override
  Future<void> setEnabled(bool enabled, {int? session}) {
    if (session != null && session != _session) return _queue;
    // En segundo plano no se enciende: se guardaría «encendida» para el próximo arranque.
    final on = enabled && sends && !_background;
    _enabled = on;
    return _call(() => _sink?.setCollectionEnabled(on));
  }

  /// Segundo plano o cierre: apaga sin esperar (catálogo §4.2.1).
  void pause() {
    _background = true;
    _enabled = false;
    _call(() => _sink?.setCollectionEnabled(false));
  }

  /// Volvió al frente: sigue apagada hasta que el permiso se lea de nuevo.
  void resumed() => _background = false;

  @override
  void shutdown() {
    _enabled = false;
    _session++;
    _call(() => _sink?.setCollectionEnabled(false));
    _call(() => _sink?.reset());
  }

  @override
  void track(String nombre, [Map<String, Object> parametros = const {}, int? session]) {
    final problema = problemaDelEvento(nombre, parametros);
    if (problema != null) {
      if (_strict) throw ArgumentError('Analítica: $problema');
      return;
    }
    if (!_enabled || (session != null && session != _session)) return;
    _call(() => _sink?.log(nombre, {..._base, ...parametros}));
  }

  @override
  void screen(String pantalla) {
    if (!pantallas.contains(pantalla)) {
      if (_strict) throw ArgumentError('Analítica: pantalla «$pantalla» fuera del catálogo');
      return;
    }
    if (!_enabled) return;
    _call(() => _sink?.logScreen(pantalla, {..._base, 'pantalla': pantalla}));
  }

  /// En orden, sin bloquear a quien llama y sin romper la app si Firebase falla.
  Future<void> _call(Future<void>? Function() f) =>
      _queue = _queue.then((_) => f()).catchError((Object _) {});
}

// ---------------------------------------------------------------------------------------------
// Lista cerrada del catálogo E0-8 y del contrato B25-1. Agregar un evento, parámetro o pantalla es
// cambiar ese documento (repo fintrack) y esto el mismo día.

/// Llaves que se rechazan si el nombre del parámetro las contiene (§3.1), sin mayúsculas ni tildes.
const llavesProhibidas = ['monto', 'texto', 'emocion', 'kakeibo', 'perfil', 'respuesta'];

/// Pantallas de §2.1.
const pantallas = {
  'inicio', 'bienvenida', 'bienvenida_preguntas', 'movimientos', 'anotar', 'planear', 'cuenta', //
  'invitar', 'planes', 'lo_que_viene', 'notificaciones', 'mi_plata', 'mi_plata_pagos',
  'mi_plata_corregir', 'ingresos', 'gastos', 'por_confirmar', 'presupuestos', 'presupuestos_detalle',
  'metas', 'metas_detalle', 'vacas', 'vacas_detalle', 'vacas_unirse', 'tarjetas', 'tarjetas_detalle',
  'calendario', 'cuentas', 'cuentas_detalle', 'cuentas_abonos', 'insights', 'transacciones_detalle',
  'transacciones_editar', 'transacciones_exportar', 'renta', 'liquidez', 'lecciones_detalle',
};

const _metodoCuenta = {'google', 'correo'};
const _metodoMovimiento = {'texto', 'voz', 'rapido'};
const _metodoPresupuesto = {'cash_flow', 'envelopes', 'priority_obligations'};
const _metodoAhorro = {'goals', 'emergency_fund', 'pay_yourself_first'};
const _metodoDeudaRecomendado = {'avalanche', 'snowball'};
const _metodoDeuda = {..._metodoDeudaRecomendado, 'current'};
const _metodoAgente = {'preparar_movimiento', 'preparar_presupuesto'};

/// Eventos que salen a Firebase y sus parámetros. Para `metodo`, los valores de ese evento.
const eventos = <String, Map<String, Set<String>?>>{
  // 5.1 Activación (los de la bienvenida se miden en el servidor y no están aquí).
  'account_created': {'metodo': _metodoCuenta},
  'financial_plan_created': {'pantalla': null},
  'first_transaction_created': {'metodo': _metodoMovimiento},
  'transaction_created': {'metodo': _metodoMovimiento},
  // 5.2 Kakeibo.
  'kakeibo_prompt_shown': {'pantalla': null},
  'kakeibo_classified': {'pantalla': null},
  'kakeibo_skipped': {'pantalla': null},
  'spending_reflection_completed': {'pantalla': null},
  'spending_reflection_skipped': {'paso': null},
  // 5.3 Educación.
  'rin_lesson_offered': {'leccion_id': null, 'pantalla': null},
  'rin_lesson_opened': {'leccion_id': null},
  'rin_lesson_started': {'leccion_id': null},
  'lesson_answer_submitted': {'leccion_id': null, 'resultado': null},
  'rin_lesson_completed': {'leccion_id': null},
  'rin_lesson_dismissed': {'leccion_id': null},
  'lesson_action_selected': {'leccion_id': null},
  'lesson_action_completed': {'leccion_id': null},
  'lesson_usefulness_rated': {'leccion_id': null, 'resultado': null},
  'lesson_followup_completed': {'leccion_id': null, 'resultado': null},
  // 5.4 Valor.
  'weekly_review_started': {'pantalla': null},
  'weekly_review_completed': {},
  'balance_reviewed': {'pantalla': null},
  'balance_confidence_rated': {'resultado': null},
  'movements_reviewed': {'pantalla': null},
  'monthly_review_completed': {},
  // B25-1 §2 Métodos.
  'budget_method_recommended': {'metodo': _metodoPresupuesto},
  'budget_method_explained': {'metodo': _metodoPresupuesto},
  'budget_method_selected': {'metodo': _metodoPresupuesto},
  'budget_method_changed': {'metodo': _metodoPresupuesto},
  'savings_method_selected': {'metodo': _metodoAhorro},
  'debt_method_recommended': {'metodo': _metodoDeudaRecomendado},
  'debt_method_selected': {'metodo': _metodoDeuda},
  'budget_created': {'pantalla': null},
  'budget_reviewed': {'pantalla': null},
  'financial_goal_created': {'pantalla': null},
  'debt_reviewed': {},
  'payment_reviewed': {'pantalla': null},
  // B25-1 §3 Deuda.
  'debt_scenario_compared': {},
  'debt_plan_created': {'metodo': _metodoDeuda},
  'debt_plan_activated': {'metodo': _metodoDeuda},
  'debt_payment_recorded': {'pantalla': null},
  'debt_plan_reviewed': {'metodo': _metodoDeuda},
  'debt_plan_recalculation_proposed': {},
  'debt_plan_updated': {'metodo': _metodoDeuda},
  'debt_completed': {},
  // B25-1 §4 Agente.
  'agent_opened': {'pantalla': null},
  'agent_request_completed': {},
  'agent_action_previewed': {'metodo': _metodoAgente},
  'agent_action_confirmed': {'metodo': _metodoAgente},
  'agent_action_cancelled': {'metodo': _metodoAgente},
  'agent_action_failed': {'metodo': _metodoAgente},
  // B25-1 §5 Premium. Compras, renovaciones y cancelaciones salen de RevenueCat, no de aquí.
  'paywall_viewed': {'pantalla': null},
  'paywall_dismissed': {'pantalla': null},
  'premium_offer_selected': {'pantalla': null},
  'trial_offer_viewed': {},
  'subscription_checkout_started': {},
  'trial_activated': {},
  'premium_value_summary_viewed': {},
  'subscription_feedback_submitted': {},
};

final _leccion = RegExp(r'^L(0[1-9]|[12][0-9]|3[0-5])$');

String _sinTildes(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[áàä]'), 'a')
    .replaceAll(RegExp('[éèë]'), 'e')
    .replaceAll(RegExp('[íìï]'), 'i')
    .replaceAll(RegExp('[óòö]'), 'o')
    .replaceAll(RegExp('[úùü]'), 'u');

/// Por qué un evento no se puede enviar, o null si está permitido.
@visibleForTesting
String? problemaDelEvento(String nombre, Map<String, Object> parametros) {
  for (final llave in parametros.keys) {
    final limpia = _sinTildes(llave);
    // Letras de otros alfabetos o tildes sueltas podrían esconder una llave prohibida.
    if (!RegExp(r'^[a-z0-9_]+$').hasMatch(limpia)) {
      return 'la llave «$llave» está prohibida (caracteres raros)';
    }
    for (final prohibida in llavesProhibidas) {
      if (limpia.contains(prohibida)) return 'la llave «$llave» está prohibida';
    }
  }
  final permitidos = eventos[nombre];
  if (permitidos == null) return 'el evento «$nombre» no está en el catálogo';
  for (final MapEntry(key: llave, :value) in parametros.entries) {
    if (!permitidos.containsKey(llave)) return '«$llave» no es un parámetro de «$nombre»';
    final ok = switch (llave) {
      'pantalla' => value is String && pantallas.contains(value),
      'leccion_id' => value is String && _leccion.hasMatch(value),
      'metodo' => value is String && permitidos[llave]!.contains(value),
      'paso' => value is int && value >= 1 && value <= 20,
      'resultado' => value == 'si' || value == 'no',
      _ => false,
    };
    if (!ok) return 'valor no permitido en «$llave» de «$nombre»';
  }
  return null;
}
