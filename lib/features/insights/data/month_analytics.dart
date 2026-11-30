import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/data/home_models.dart' show readList, readMap, readMoney;

/// La proyección de fin de mes. [available] desde el día 3; [balance] = ingresos − proyectado.
typedef AnalyticsProjection = ({
  bool available,
  num spent,
  num projected,
  num pendingFixed,
  num oneOff,
  num saved,
  num income,
  num possibleIncome,
  num balance,
});

/// Gastos hormiga: los de [threshold] o menos. [share] es el % del gasto del mes; [top], las
/// descripciones que más se repiten.
typedef SmallExpenses = ({
  num threshold,
  int count,
  num total,
  num share,
  num yearly,
  bool flagged,
  List<({String description, int count, num total})> top,
});

/// Una de las 4 partes del puntaje (de 25 puntos). [value] null: no hay con qué calcularla.
typedef HealthPart = ({String key, num points, num? value});

enum HealthLevel { excellent, good, attention, risk }

/// GET /analytics (FT-0019): el mes actual con fórmulas fijas del servidor, sin IA.
class MonthAnalytics {
  const MonthAnalytics({
    required this.month,
    required this.day,
    required this.daysInMonth,
    required this.empty,
    required this.daily,
    required this.previousScore,
    required this.projection,
    required this.smallExpenses,
    required this.score,
    required this.level,
    required this.parts,
  });

  factory MonthAnalytics.fromJson(Object? raw) {
    final json = readMap(raw);
    num money(Map<String, dynamic> map, String key) =>
        readMoney(map[key]) ?? (throw ContractException('Falta "$key"'));
    num number(Map<String, dynamic> map, String key) =>
        map[key] is num ? map[key] as num : throw ContractException('Falta "$key"');
    int whole(Map<String, dynamic> map, String key) => number(map, key).round();

    final p = readMap(json['projection']);
    final s = readMap(json['smallExpenses']);
    final h = readMap(json['health']);
    final month = json['month'];
    if (month is! String || !RegExp(r'^\d{4}-\d{2}$').hasMatch(month)) {
      throw const ContractException('Falta "month"');
    }
    return MonthAnalytics(
      month: month,
      day: whole(json, 'day'),
      daysInMonth: whole(json, 'daysInMonth'),
      empty: json['empty'] == true,
      daily: [
        for (final d in readList(json['daily']))
          if (d is Map) readMoney(d['total']) ?? 0,
      ],
      previousScore: json['previousScore'] is num ? (json['previousScore'] as num).round() : null,
      projection: (
        available: p['available'] == true,
        spent: money(p, 'spent'),
        projected: money(p, 'projected'),
        pendingFixed: readMoney(p['pendingFixed']) ?? 0,
        oneOff: readMoney(p['oneOff']) ?? 0,
        saved: readMoney(p['saved']) ?? 0,
        income: money(p, 'income'),
        possibleIncome: readMoney(p['possibleIncome']) ?? 0,
        balance: money(p, 'balance'),
      ),
      smallExpenses: (
        threshold: money(s, 'threshold'),
        count: whole(s, 'count'),
        total: money(s, 'total'),
        share: number(s, 'share'),
        yearly: readMoney(s['yearly']) ?? 0,
        flagged: s['flagged'] == true,
        top: [
          for (final item in s['top'] is List ? s['top'] as List : const [])
            if (item is Map && item['description'] is String && readMoney(item['total']) != null)
              (
                description: item['description'] as String,
                count: item['count'] is num ? (item['count'] as num).round() : 0,
                total: readMoney(item['total'])!,
              ),
        ],
      ),
      score: whole(h, 'score'),
      level: HealthLevel.values.asNameMap()[h['level']] ?? HealthLevel.risk,
      parts: [
        for (final part in readList(h['parts']))
          if (part is Map && part['key'] is String && part['points'] is num)
            (
              key: part['key'] as String,
              points: part['points'] as num,
              value: part['value'] is num ? part['value'] as num : null,
            ),
      ],
    );
  }

  /// AAAA-MM.
  final String month;
  final int day;
  final int daysInMonth;

  /// El mes aún no tiene movimientos.
  final bool empty;

  /// Gasto acumulado de cada día, del 1 a hoy.
  final List<num> daily;

  /// El puntaje del mes pasado ya cerrado; null si no hubo movimientos.
  final int? previousScore;
  final AnalyticsProjection projection;
  final SmallExpenses smallExpenses;

  /// Salud financiera: de 0 a 100, suma de [parts].
  final int score;
  final HealthLevel level;
  final List<HealthPart> parts;
}
