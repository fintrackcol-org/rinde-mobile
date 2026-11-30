import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/tr.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/application/session_controller.dart';
import '../../home/application/home_providers.dart' show clockProvider;
import '../../home/data/home_models.dart' show readList, readMap, readMoney;
import 'month_analytics.dart';

/// Un consejo de la IA (insightService.js de la web, FT-0007).
class Insight {
  const Insight({required this.type, required this.title, required this.detail});

  static Insight? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'], title = raw['title'], detail = raw['detail'];
    if (type is! String || title is! String || detail is! String) return null;
    return Insight(type: type, title: title, detail: detail);
  }

  final String type;
  final String title;
  final String detail;
}

/// GET /insights: consejos de la semana (con menos de un mes de historial) o del mes.
class InsightsResult {
  const InsightsResult({required this.period, required this.month, required this.insights});

  factory InsightsResult.fromJson(Object? raw) {
    final json = readMap(raw);
    return InsightsResult(
      period: json['period'] == 'week' ? 'week' : 'month',
      month: json['month'] is String ? json['month'] as String : '',
      insights: [for (final item in readList(json['insights'])) ?Insight.tryParse(item)],
    );
  }

  /// `week` o `month`.
  final String period;

  /// AAAA-MM.
  final String month;
  final List<Insight> insights;
}

/// Cuántos y cuánto.
typedef CountTotal = ({int count, num total});

CountTotal _countTotal(Object? raw) {
  final json = readMap(raw);
  return (count: json['count'] is int ? json['count'] as int : 0, total: readMoney(json['total']) ?? 0);
}

/// Un gasto que no convenció.
typedef Regret = ({String id, String description, num amount, String? emotion});

/// GET /transactions/reflection (FT-0070): los gastos de la semana por emoción y grupo Kakeibo, con
/// preguntas para pensar. Todo lo cuenta el servidor.
class WeekReflection {
  const WeekReflection({
    required this.from,
    required this.to,
    required this.expenses,
    required this.withEmotion,
    required this.emotions,
    required this.kakeibo,
    required this.withoutKakeibo,
    required this.regrets,
    required this.questions,
  });

  factory WeekReflection.fromJson(Object? raw) {
    final json = readMap(raw);
    Map<String, CountTotal> byKey(Object? list) => {
      for (final item in readList(list))
        if (item is Map && item['key'] is String) item['key'] as String: _countTotal(item),
    };
    return WeekReflection(
      from: json['from'] is String ? json['from'] as String : '',
      to: json['to'] is String ? json['to'] as String : '',
      expenses: _countTotal(json['expenses']),
      withEmotion: json['withEmotion'] is int ? json['withEmotion'] as int : 0,
      emotions: byKey(json['emotions']),
      kakeibo: byKey(json['kakeibo']),
      withoutKakeibo: _countTotal(json['withoutKakeibo']),
      regrets: [
        for (final r in readList(json['regrets']))
          if (r is Map && r['id'] is String && readMoney(r['amount']) != null)
            (
              id: r['id'] as String,
              description: r['description'] is String ? r['description'] as String : '',
              amount: readMoney(r['amount'])!,
              emotion: r['emotion'] is String ? r['emotion'] as String : null,
            ),
      ],
      questions: [for (final q in readList(json['questions'])) ?(q is String ? q : null)],
    );
  }

  /// Lunes y domingo, AAAA-MM-DD.
  final String from;
  final String to;
  final CountTotal expenses;
  final int withEmotion;
  final Map<String, CountTotal> emotions;
  final Map<String, CountTotal> kakeibo;
  final CountTotal withoutKakeibo;
  final List<Regret> regrets;
  final List<String> questions;
}

/// Un mensaje del chat con el asistente. La conversación vive en la pantalla: no se guarda.
typedef ChatMessage = ({bool fromUser, String text});

/// Mensajes que acepta la API: los últimos de la conversación (assistantService.js).
const maxChatMessages = 10;

/// Largo máximo de una pregunta, igual que en la API.
const maxQuestionChars = 500;

/// toConversation de la web: los últimos [maxChatMessages], empezando por una pregunta (la IA no
/// entiende una conversación que arranca con su respuesta).
List<ChatMessage> toConversation(List<ChatMessage> messages) {
  final recent = messages.length > maxChatMessages
      ? messages.sublist(messages.length - maxChatMessages)
      : messages;
  final first = recent.indexWhere((m) => m.fromUser);
  return first == -1 ? const [] : recent.sublist(first);
}

/// La API rechaza (422) cualquier mensaje de más de [maxQuestionChars], también las respuestas de la
/// IA, que pueden llegar a 1500: se reenvía solo su comienzo. shortcut: quitar cuando parseChat aplique
/// el tope solo a role 'user'.
String _clip(String text) {
  final clean = text.trim();
  return clean.length > maxQuestionChars ? clean.substring(0, maxQuestionChars) : clean;
}

/// Consejos, reflexión de la semana y asistente (insightService, transactionService.getReflection y
/// assistantService de la web). Solo endpoints del servidor: la app no llama a ningún proveedor de IA.
///
/// MODO DEMOSTRACIÓN: ver [DemoInsightsRepository]. El chat y la reflexión los hace el servidor: una
/// sesión demo no saca peticiones del dispositivo (ApiClient responde demoNoBackend) y la pantalla
/// dice que es una demostración.
class InsightsRepository {
  InsightsRepository(this._api);
  final ApiClient _api;

  /// GET /insights. Errores con `code`: INSUFFICIENT_HISTORY, AI_UNAVAILABLE o RATE_LIMITED.
  Future<InsightsResult> insights() async => InsightsResult.fromJson(await _api.get('/insights'));

  /// GET /analytics (FT-0019): salud financiera, proyección y gastos hormiga del mes, sin IA.
  Future<MonthAnalytics> analytics() async => MonthAnalytics.fromJson(await _api.get('/analytics'));

  /// GET /transactions/reflection: la semana de hoy.
  Future<WeekReflection> reflection() async =>
      WeekReflection.fromJson(await _api.get('/transactions/reflection'));

  /// POST /assistant/chat `{messages}` → `{reply, toolsUsed}`. Límite por minuto y por día del servidor
  /// (RATE_LIMITED) y AI_UNAVAILABLE si la IA no respondió.
  Future<({String reply, List<String> toolsUsed})> ask(List<ChatMessage> messages) async {
    final json = readMap(
      await _api.post(
        '/assistant/chat',
        auth: true,
        body: {
          'messages': [
            for (final m in toConversation(messages))
              {'role': m.fromUser ? 'user' : 'assistant', 'text': m.fromUser ? m.text : _clip(m.text)},
          ],
        },
      ),
    );
    return (
      reply: json['reply'] is String ? json['reply'] as String : '',
      toolsUsed: [for (final name in readList(json['toolsUsed'])) ?(name is String ? name : null)],
    );
  }
}

/// MODO DEMOSTRACIÓN: los consejos son de la IA del servidor, así que la demo cuenta que aún falta
/// historial (se ve «tu mes hasta hoy» con sus datos); la analítica es la de ejemplo de la web
/// simulada (mocks/handlers.js), con el mes de hoy.
class DemoInsightsRepository extends InsightsRepository {
  DemoInsightsRepository(super.api, this._clock, this._t);
  final DateTime Function() _clock;
  final Tr _t;

  @override
  Future<InsightsResult> insights() async => throw ApiException(
    code: ApiCodes.insufficientHistory,
    status: 422,
    // TEXTO NUEVO: en la web lo manda el servidor.
    serverMessage: _t(
      'Aún no hay suficiente historial. Registra movimientos durante al menos una semana para recibir consejos.',
    ),
  );

  @override
  Future<MonthAnalytics> analytics() async {
    final now = _clock();
    final day = now.day, days = DateTime(now.year, now.month + 1, 0).day;
    return MonthAnalytics.fromJson({
      'month': '${now.year}-${'${now.month}'.padLeft(2, '0')}',
      'day': day,
      'daysInMonth': days,
      'empty': false,
      // Gasto acumulado que llega a $ 1.840.000 hoy, con un arriendo el día 1.
      'daily': [
        for (var i = 1; i <= day; i++) {'day': i, 'total': (900000 + 940000 * i / day).round()},
      ],
      'previousScore': 60,
      'projection': {
        'available': day >= 3,
        'spent': 1840000,
        'projected': 2310000,
        'pendingFixed': 0,
        'oneOff': 0,
        'saved': 0,
        'income': 2800000,
        'possibleIncome': 0,
        'balance': 490000,
      },
      'smallExpenses': {
        'threshold': 20000,
        'count': 14,
        'total': 142000,
        'share': 7.7,
        'yearly': 1704000,
        'flagged': true,
        'top': [
          {'description': 'Café', 'count': 6, 'total': 33000},
          {'description': 'Snacks', 'count': 4, 'total': 26000},
          {'description': 'Bus', 'count': 3, 'total': 9000},
        ],
      },
      'health': {
        'score': 68,
        'level': 'good',
        'parts': [
          {'key': 'savings', 'points': 21.9, 'value': 17.5},
          {'key': 'budgets', 'points': 16.7, 'value': 2},
          {'key': 'stability', 'points': 13.3, 'value': 14},
          {'key': 'small_expenses', 'points': 15.5, 'value': 7.7},
        ],
      },
    });
  }
}

final insightsRepositoryProvider = Provider<InsightsRepository>((ref) {
  final api = ref.watch(apiClientProvider);
  final session = ref.watch(accountProvider);
  if (session != null && session.demo) {
    return DemoInsightsRepository(api, ref.watch(clockProvider), ref.watch(trProvider));
  }
  return InsightsRepository(api);
});
