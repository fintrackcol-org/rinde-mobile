/// Modelos de Mi plata, leídos del contrato de `/api/v1/money-profile` (los mismos endpoints de Rinde
/// Web). Como en el Inicio: no calculan nada y un dato que no llegó queda null, nunca se vuelve 0.
library;

import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/data/home_models.dart' show readList, readMap, readMoney;
import '../../onboarding/domain/income_sources.dart';

List<int> _ints(Object? raw) => [
  if (raw is List)
    for (final item in raw)
      if (item is int) item,
];

String? _text(Object? raw) => raw is String ? raw : null;

/// Un pago fijo o una suscripción (`commitments[]` de GET /money-profile). Solo lectura.
/// El aviso de un pago (FT-0063): con cuántos días de anticipación (0 = el mismo día), a qué hora
/// (`HH:MM`; null = la hora de avisos de la cuenta) y por dónde (`push`, `whatsapp` o `both`).
typedef Reminder = ({List<int> daysBefore, String? time, String channel});

/// El aviso como lo manda el servidor (o el cuerpo que se envió); null si no hay o no se entiende.
Reminder? readReminder(Object? raw) {
  if (raw is! Map || raw['daysBefore'] is! List) return null;
  final days = [
    for (final d in raw['daysBefore'] as List)
      if (d is int && const [0, 1, 3, 7].contains(d)) d,
  ]..sort();
  if (days.isEmpty) return null;
  final time = raw['time'];
  final channel = raw['channel'];
  return (
    daysBefore: days,
    time: time is String && RegExp(r'^\d{2}:\d{2}$').hasMatch(time) ? time : null,
    channel: channel == 'whatsapp' || channel == 'both' ? channel as String : 'push',
  );
}

/// El `reminder` del cuerpo de POST y PUT; null quita el aviso.
Map<String, dynamic>? reminderJson(Reminder r) =>
    r.daysBefore.isEmpty ? null : {'daysBefore': r.daysBefore, 'time': r.time, 'channel': r.channel};

/// Cada cuánto se cobra un pago fijo (`frequency` de la API), en el orden en que se ofrece.
enum CommitmentFrequency {
  monthly('monthly'),
  twiceMonthly('twice_monthly'),
  biweekly('biweekly'),
  weekly('weekly'),
  yearly('yearly'),
  once('once');

  const CommitmentFrequency(this.wire);
  final String wire;

  static CommitmentFrequency? fromWire(Object? value) => values.where((f) => f.wire == value).firstOrNull;

  /// Van atadas a una fecha (`startDate`) y no a un día del mes.
  bool get anchored => this == weekly || this == biweekly || this == once;
}

final _isoDay = RegExp(r'^\d{4}-\d{2}-\d{2}$');

class Commitment {
  const Commitment({
    required this.id,
    required this.name,
    required this.amount,
    required this.dayOfMonth,
    this.kind = 'fixed',
    this.frequency = 'monthly',
    this.month,
    this.startDate,
    this.secondDay,
    this.reminder,
  });

  final String id;
  final String name;
  final num amount;

  /// Siempre llega; en los de fecha (semanal, cada 15 días, una sola vez) es el día de [startDate].
  final int dayOfMonth;

  /// `fixed` o `subscription`.
  final String kind;

  /// Tal como llegó (ver [CommitmentFrequency]): una que esta versión no conoce se conserva para no
  /// pisarla al guardar.
  final String frequency;

  /// 1 a 12, solo los anuales.
  final int? month;

  /// AAAA-MM-DD: el primer o próximo pago de los semanales y de cada 15 días, o el único.
  final String? startDate;

  /// El otro día de los de dos veces al mes.
  final int? secondDay;

  /// null: sin aviso.
  final Reminder? reminder;

  /// null: una frecuencia que esta versión de la app no conoce.
  CommitmentFrequency? get cadence => CommitmentFrequency.fromWire(frequency);

  static Commitment? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'];
    final amount = readMoney(raw['amount']);
    final day = raw['dayOfMonth'];
    if (raw['id'] == null || name is! String || amount == null || day is! int) return null;
    final start = raw['startDate'];
    return Commitment(
      id: '${raw['id']}',
      name: name,
      amount: amount,
      dayOfMonth: day,
      kind: raw['kind'] == 'subscription' ? 'subscription' : 'fixed',
      // Sin frecuencia (un servidor de antes) es de cada mes; una desconocida se guarda tal cual.
      frequency: raw['frequency'] is String ? raw['frequency'] as String : 'monthly',
      month: raw['month'] is int ? raw['month'] as int : null,
      startDate: start is String && _isoDay.hasMatch(start) ? start : null,
      secondDay: raw['secondDay'] is int ? raw['secondDay'] as int : null,
      reminder: readReminder(raw['reminder']),
    );
  }
}

/// Un pago fijo en el calendario del mes (`events[]` de GET /money-profile/calendar con
/// `kind == 'compromiso'`; tarjetas, vacas, cuentas e ingresos no se leen). Si está pagado o atrasado
/// lo decide el servidor.
class CalendarPayment {
  const CalendarPayment({
    required this.id,
    required this.name,
    required this.amount,
    required this.date,
    required this.status,
    this.subscription = false,
  });

  final String id;
  final String name;
  final num amount;

  /// AAAA-MM-DD.
  final String date;

  /// `pendiente`, `atrasado`, `pagado` o `sin_registro` (meses pasados).
  final String status;
  final bool subscription;

  bool get paid => status == 'pagado';

  static final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static CalendarPayment? tryParse(Object? raw) {
    if (raw is! Map || raw['kind'] != 'compromiso') return null;
    final name = raw['name'];
    final amount = readMoney(raw['amount']);
    final date = raw['date'];
    final status = raw['status'];
    if (raw['id'] == null || name is! String || amount == null || status is! String) return null;
    if (date is! String || !_isoDate.hasMatch(date)) return null;
    return CalendarPayment(
      id: '${raw['id']}',
      name: name,
      amount: amount,
      date: date,
      status: status,
      subscription: raw['subscription'] == true,
    );
  }

  /// `{ events: [...] }`: solo los pagos fijos, en el orden del servidor (por fecha).
  static List<CalendarPayment> listFromJson(Object? data) => [
    for (final item in readList(readMap(data)['events'])) ?tryParse(item),
  ];
}

/// GET /money-profile.
class MoneyProfile {
  const MoneyProfile({
    required this.welcomeDone,
    this.tutorialDone = false,
    this.incomeType,
    this.payDays = const [],
    this.balance,
    this.balanceAt,
    this.money,
    this.income,
    this.expense,
    this.commitments = const [],
    this.subscriptionCount,
    this.subscriptionsMonthly,
    this.version,
  });

  factory MoneyProfile.fromJson(Object? data) {
    final json = readMap(data);
    if (json['welcomeDone'] is! bool) throw const ContractException('Falta "welcomeDone"');
    final totals = json['totals'] is Map ? json['totals'] as Map : const {};
    final subscriptions = json['subscriptions'] is Map ? json['subscriptions'] as Map : const {};
    return MoneyProfile(
      welcomeDone: json['welcomeDone'] as bool,
      tutorialDone: json['tutorialDone'] == true,
      incomeType: _text(json['incomeType']),
      payDays: _ints(json['payDays']),
      balance: readMoney(json['balance']),
      balanceAt: _text(json['balanceAt']),
      money: readMoney(json['money']),
      income: readMoney(totals['income']),
      expense: readMoney(totals['expense']),
      commitments: [
        if (json['commitments'] is List)
          for (final item in json['commitments'] as List) ?Commitment.tryParse(item),
      ],
      subscriptionCount: subscriptions['count'] is int ? subscriptions['count'] as int : null,
      subscriptionsMonthly: readMoney(subscriptions['monthly']),
      version: json['version'] is int ? json['version'] as int : null,
    );
  }

  final bool welcomeDone;
  final bool tutorialDone;

  /// `fecha_fija`, `sin_fecha` o null.
  final String? incomeType;
  final List<int> payDays;

  /// El saldo que la persona dijo (null = no lo ha dicho) y cuándo.
  final num? balance;
  final String? balanceAt;

  /// La plata actual según el servidor. null = no la sabe.
  final num? money;

  /// Todo el historial (`totals`).
  final num? income;
  final num? expense;
  final List<Commitment> commitments;
  final int? subscriptionCount;
  final num? subscriptionsMonthly;

  /// Versión del perfil para escribir el saldo sin pisar uno más nuevo. El backend de hoy no la manda
  /// (propuesta §5 del plan de la etapa 4): mientras sea null, el saldo no se escribe desde la app.
  final int? version;
}

/// Una corrección de saldo (`data[]` de GET /money-profile/adjustments). No es ingreso ni gasto y no
/// se edita ni se borra.
class BalanceAdjustment {
  const BalanceAdjustment({required this.id, required this.before, required this.after, required this.date});

  final String id;
  final num before;
  final num after;

  /// AAAA-MM-DD, en la zona del usuario.
  final String date;

  /// En centavos enteros: sin residuos de coma flotante.
  num get difference => readMoney(((after * 100).round() - (before * 100).round()) / 100)!;

  static final _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  static BalanceAdjustment? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final before = readMoney(raw['before']);
    final after = readMoney(raw['after']);
    final date = raw['date'];
    if (raw['id'] == null || before == null || after == null || date is! String || !_isoDate.hasMatch(date)) {
      return null;
    }
    return BalanceAdjustment(id: '${raw['id']}', before: before, after: after, date: date);
  }

  /// `{ data: [...] }`, de la más reciente a la más antigua (así lo ordena el servidor).
  static List<BalanceAdjustment> listFromJson(Object? data) => [
    for (final item in readList(readMap(data)['data'])) ?tryParse(item),
  ];
}

/// Una fuente de ingreso guardada (`sources[]` de GET /money-profile/income).
class IncomeSource {
  const IncomeSource({
    required this.id,
    required this.kind,
    this.name,
    this.frequency = 'mensual',
    this.payDays = const [],
    this.amount,
    this.low,
    this.high,
    this.lastMonths = const [],
    this.workDays,
  });

  /// Cambia en cada PUT /sources: no sirve de clave.
  final String id;
  final IncomeKind kind;

  /// Lo que distingue «Otra fuente» de «Trabajo por mi cuenta»: las dos son `proyectos`.
  final String? name;
  final String frequency;
  final List<int> payDays;
  final num? amount;
  final num? low;
  final num? high;
  final List<num> lastMonths;
  final int? workDays;

  /// Sin un tipo conocido no se puede mostrar ni editar: se descarta.
  static IncomeSource? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final kind = IncomeKind.parse(raw['kind']);
    if (kind == null) return null;
    return IncomeSource(
      id: '${raw['id']}',
      kind: kind,
      name: _text(raw['name']),
      frequency: _text(raw['frequency']) ?? 'mensual',
      payDays: _ints(raw['payDays'])..sort(),
      amount: readMoney(raw['amount']),
      low: readMoney(raw['low']),
      high: readMoney(raw['high']),
      lastMonths: [
        if (raw['lastMonths'] is List)
          for (final m in raw['lastMonths'] as List) ?readMoney(m),
      ],
      workDays: raw['workDays'] is int ? raw['workDays'] as int : null,
    );
  }
}

/// Colchón para meses flacos (`cushion`).
class Cushion {
  const Cushion({this.goal, this.suggestedGoal, this.saved, this.metaId});

  final num? goal;
  final num? suggestedGoal;
  final num? saved;

  /// La meta personal del colchón; null si todavía no existe.
  final String? metaId;

  static Cushion? tryParse(Object? raw) => raw is Map
      ? Cushion(
          goal: readMoney(raw['goal']),
          suggestedGoal: readMoney(raw['suggestedGoal']),
          saved: readMoney(raw['saved']),
          metaId: raw['metaId'] == null ? null : '${raw['metaId']}',
        )
      : null;
}

/// Salud y pensión de un independiente (`socialSecurity`). Valor aproximado del servidor.
class SocialSecurity {
  const SocialSecurity({required this.health, required this.pension, required this.total});

  final num health;
  final num pension;
  final num total;

  static SocialSecurity? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final health = readMoney(raw['health']);
    final pension = readMoney(raw['pension']);
    final total = readMoney(raw['total']);
    if (health == null || pension == null || total == null) return null;
    return SocialSecurity(health: health, pension: pension, total: total);
  }
}

/// Meta por día de trabajo de quien trabaja por días (`workDay`).
class WorkDay {
  const WorkDay({
    required this.target,
    required this.earned,
    required this.daysLeft,
    required this.perDay,
    required this.extraToday,
  });

  final num target;
  final num earned;
  final int daysLeft;
  final num perDay;
  final num extraToday;

  static WorkDay? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final target = readMoney(raw['target']);
    final earned = readMoney(raw['earned']);
    final perDay = readMoney(raw['perDay']);
    final extra = readMoney(raw['extraToday']);
    final days = raw['daysLeft'];
    if (target == null || earned == null || perDay == null || extra == null || days is! num) return null;
    return WorkDay(target: target, earned: earned, daysLeft: days.toInt(), perDay: perDay, extraToday: extra);
  }
}

/// GET /money-profile/income: cómo le entra la plata a la persona. El mes normal y el flaco, el
/// sueldo propio, el colchón y la seguridad social los calcula SOLO el servidor.
class IncomeOverview {
  const IncomeOverview({
    this.sources = const [],
    this.normal,
    this.lean,
    this.basis = 'none',
    this.estimated = false,
    this.ownSalary,
    this.cushion,
    this.socialSecurity,
    this.workDay,
  });

  factory IncomeOverview.fromJson(Object? data) {
    final json = readMap(data);
    return IncomeOverview(
      sources: [for (final item in readList(json['sources'])) ?IncomeSource.tryParse(item)],
      normal: readMoney(json['normal']),
      lean: readMoney(json['lean']),
      basis: _text(json['basis']) ?? 'none',
      estimated: json['estimated'] == true,
      ownSalary: readMoney(json['ownSalary']),
      cushion: Cushion.tryParse(json['cushion']),
      socialSecurity: SocialSecurity.tryParse(json['socialSecurity']),
      workDay: WorkDay.tryParse(json['workDay']),
    );
  }

  final List<IncomeSource> sources;
  final num? normal;
  final num? lean;

  /// `history`, `declared` o `none`.
  final String basis;

  /// Algo se estimó a partir de lo que contó la persona.
  final bool estimated;
  final num? ownSalary;
  final Cushion? cushion;

  /// Solo para independientes con ingreso.
  final SocialSecurity? socialSecurity;
  final WorkDay? workDay;
}
