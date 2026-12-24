/// Pagos fijos de la bienvenida (lib/moneyProfile.js y Welcome.jsx de Rinde Web).
///
/// Son para PLANEAR: se apartan antes de decir cuánto se puede gastar. No crean movimientos.
library;

import 'dart:math';

import '../../../core/region/money_text.dart';
import '../../home/domain/home_dates.dart' show isoDay;
import '../../money/data/money_models.dart' show CommitmentFrequency;

/// Sugerencias, en este orden. Son claves de traducción: el nombre se guarda en el idioma de la
/// interfaz (en inglés, «Rent»), igual que en la web.
const suggestedCommitments = ['Arriendo', 'Internet', 'Celular', 'Transporte', 'Universidad', 'Cuota'];

const commitmentNameMax = 60;

/// Corta al tope sin partir un emoji por la mitad (dejaría un carácter inválido).
String clipCommitmentName(String name) {
  if (name.length <= commitmentNameMax) return name;
  final cut = name.substring(0, commitmentNameMax);
  final last = cut.codeUnitAt(cut.length - 1);
  return last >= 0xD800 && last <= 0xDBFF ? cut.substring(0, cut.length - 1) : cut;
}

/// Tope del servidor por bienvenida (MAX_COMMITMENTS). La web no lo avisa y responde 422.
const maxCommitments = 30;

/// Qué clase de pago es (P02A, P06A). Con [debt], lo que agrega a `debts` (contrato B04-1 §2.5).
enum PaymentType {
  cuota('cuotas'),
  tarjeta('tarjeta'),
  fijo(null);

  const PaymentType(this.debt);
  final String? debt;
}

/// AAAA-MM-DD en hora de Bogotá (sin horario de verano: siempre UTC-5).
String bogotaDay(DateTime now) => isoDay(now.toUtc().subtract(const Duration(hours: 5)));

/// Una fecha AAAA-MM-DD que existe (el 31 de febrero, no), o null.
String? readIsoDay(Object? value) {
  final date = value is String ? DateTime.tryParse(value) : null;
  return date != null && isoDay(date) == value ? value as String : null;
}

class CommitmentItem {
  const CommitmentItem({
    required this.key,
    required this.name,
    this.amount = '',
    this.dayOfMonth = '',
    this.custom = false,
    this.kind = 'fixed',
    this.frequency = 'monthly',
    this.month,
    this.startDate,
    this.secondDay = '',
    this.type = PaymentType.fijo,
    this.createdOn,
  });

  factory CommitmentItem.create(String name, {bool custom = false, PaymentType type = PaymentType.fijo}) =>
      CommitmentItem(key: _newKey(), name: name, custom: custom, type: type);

  static CommitmentItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final key = json['key'];
    if (key is! String || key.isEmpty) return null;
    String text(Object? v) => v is String ? v : '';
    String digits(Object? v) => text(v).replaceAll(RegExp(r'\D'), '');
    final name = text(json['name']);
    final frequency = json['frequency'];
    final start = json['startDate'];
    return CommitmentItem(
      key: key,
      name: clipCommitmentName(name),
      amount: text(json['amount']),
      dayOfMonth: digits(json['dayOfMonth']),
      custom: json['custom'] == true,
      // Un borrador de antes no la trae: es de cada mes.
      frequency: welcomeFrequencies.any((f) => f.wire == frequency) ? frequency as String : 'monthly',
      startDate: start is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(start) ? start : null,
      secondDay: digits(json['secondDay']),
      type: PaymentType.values.asNameMap()[json['type']] ?? PaymentType.fijo,
      createdOn: readIsoDay(json['createdOn']),
    );
  }

  final String key;
  final String name;

  /// Monto crudo ("250000" o "12.5").
  final String amount;

  /// Día del mes como texto (solo dígitos). En los de fecha lo pone [readCommitment] desde [startDate].
  final String dayOfMonth;

  /// Lo agregó con «Otro»: el nombre se puede editar.
  final bool custom;

  /// `fixed` o `subscription`. La bienvenida solo crea pagos fijos: este y [month] no van al borrador
  /// (toJson); los usa el formulario de Mi plata.
  final String kind;

  /// El `wire` de [CommitmentFrequency] (o uno desconocido que llegó del servidor, que se manda igual).
  final String frequency;

  /// 1 a 12; solo cuenta en los anuales.
  final int? month;

  /// AAAA-MM-DD: el próximo pago de los semanales y de cada 15 días, o el día del de una sola vez.
  final String? startDate;

  /// El otro día de los de dos veces al mes, como texto (solo dígitos).
  final String secondDay;

  /// Este y [createdOn] viven en el borrador: ninguno viaja en el pago.
  final PaymentType type;

  /// AAAA-MM-DD en que se anotó. Editar el pago no lo cambia. null en un borrador de antes.
  final String? createdOn;

  CommitmentFrequency? get cadence => CommitmentFrequency.fromWire(frequency);

  CommitmentItem copyWith({
    String? name,
    String? amount,
    String? dayOfMonth,
    String? frequency,
    String? startDate,
    String? secondDay,
    String? createdOn,
  }) => CommitmentItem(
    key: key,
    name: name ?? this.name,
    amount: amount ?? this.amount,
    dayOfMonth: dayOfMonth ?? this.dayOfMonth,
    custom: custom,
    kind: kind,
    frequency: frequency ?? this.frequency,
    month: month,
    startDate: startDate ?? this.startDate,
    secondDay: secondDay ?? this.secondDay,
    type: type,
    createdOn: createdOn ?? this.createdOn,
  );

  Map<String, dynamic> toJson() => {
    'key': key,
    'name': name,
    'amount': amount,
    'dayOfMonth': dayOfMonth,
    'custom': custom,
    'frequency': frequency,
    'startDate': startDate,
    'secondDay': secondDay,
    'type': type.name,
    'createdOn': ?createdOn,
  };
}

/// Las frecuencias que se ofrecen en la bienvenida (la anual, solo en Mi plata).
const welcomeFrequencies = [
  CommitmentFrequency.monthly,
  CommitmentFrequency.twiceMonthly,
  CommitmentFrequency.biweekly,
  CommitmentFrequency.weekly,
  CommitmentFrequency.once,
];

/// Mensaje de error de un pago, como clave en español + variables (se traduce al mostrarlo).
class CommitmentProblem {
  const CommitmentProblem(this.key, this.message, [this.vars = const {}]);
  final String key;
  final String message;
  final Map<String, Object> vars;
}

/// Revisa un pago antes de enviar (readCommitmentForm de la web, mismos textos y orden; los de las
/// frecuencias nuevas son TEXTO NUEVO). Devuelve el cuerpo para el servidor o el problema. Cada campo
/// va solo con su frecuencia: `month` con la anual, `startDate` con las de fecha y `secondDay` con dos
/// veces al mes; en las de fecha, `dayOfMonth` es el día de `startDate` (el servidor lo deriva igual).
/// Una frecuencia desconocida (llegó de un servidor más nuevo) se manda tal cual, sin revisarla.
({Map<String, dynamic>? data, CommitmentProblem? problem}) readCommitment(CommitmentItem item) {
  final name = item.name.trim();
  ({Map<String, dynamic>? data, CommitmentProblem? problem}) fail(String message) =>
      (data: null, problem: CommitmentProblem(item.key, message, {'cleanName': name}));
  if (name.isEmpty) return (data: null, problem: CommitmentProblem(item.key, 'Escribe el nombre del pago.'));
  final amount = moneyValue(item.amount) ?? 0;
  if (!(amount > 0)) return fail('Escribe cuánto pagas por {cleanName}.');
  final frequency = item.cadence;
  bool isDay(int? d) => d != null && d >= 1 && d <= 31;
  final start = item.startDate;
  int? day = int.tryParse(item.dayOfMonth);
  int? second;
  if (frequency != null && frequency.anchored) {
    final date = start == null ? null : DateTime.tryParse(start);
    // Una fecha que no existe (31 de febrero) se corre de mes al leerla: no es la misma.
    if (date == null || isoDay(date) != start) {
      return fail(
        frequency == CommitmentFrequency.once
            ? 'Elige qué día pagas {cleanName}.'
            : 'Elige cuándo es el próximo pago de {cleanName}.',
      );
    }
    day = date.day;
  } else if (frequency != null) {
    if (!isDay(day)) return fail('Escribe un día entre 1 y 31 para {cleanName}.');
    if (frequency == CommitmentFrequency.twiceMonthly) {
      second = int.tryParse(item.secondDay);
      if (!isDay(second)) return fail('Escribe el segundo día (entre 1 y 31) de {cleanName}.');
      if (second == day) return fail('Los dos días de {cleanName} tienen que ser distintos.');
    }
  }
  final yearly = frequency == CommitmentFrequency.yearly;
  final month = item.month;
  if (yearly && (month == null || month < 1 || month > 12)) {
    return fail('Elige en qué mes se cobra {cleanName}.');
  }
  if (frequency == null) {
    // Desconocida: lo que llegó, sin tocar.
    return (
      data: {
        'name': name,
        'amount': amount,
        'dayOfMonth': day,
        'kind': item.kind,
        'frequency': item.frequency,
        'month': month,
        'startDate': start,
        'secondDay': int.tryParse(item.secondDay),
      },
      problem: null,
    );
  }
  return (
    data: {
      'name': name,
      'amount': amount,
      'dayOfMonth': day,
      'kind': item.kind,
      'frequency': item.frequency,
      'month': yearly ? month : null,
      'startDate': frequency.anchored ? start : null,
      'secondDay': second,
    },
    problem: null,
  );
}

/// Revisa todos. Además del orden de la web, avisa los nombres repetidos: el servidor guarda solo el
/// primero sin decir nada (ON CONFLICT por nombre, sin importar mayúsculas).
({List<Map<String, dynamic>> commitments, CommitmentProblem? problem}) readCommitments(
  List<CommitmentItem> items,
) {
  final out = <Map<String, dynamic>>[];
  final seen = <String>{};
  for (final item in items) {
    final read = readCommitment(item);
    if (read.problem != null) return (commitments: const [], problem: read.problem);
    final lower = (read.data!['name'] as String).toLowerCase();
    if (!seen.add(lower)) {
      // TEXTO NUEVO: la web no lo avisa (el servidor descarta el repetido en silencio).
      return (
        commitments: const [],
        problem: CommitmentProblem(item.key, 'Ya agregaste {name}. Cambia el nombre o quítalo.', {
          'name': read.data!['name'] as Object,
        }),
      );
    }
    out.add(read.data!);
  }
  return (commitments: out, problem: null);
}

String _newKey() {
  final r = Random.secure();
  return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
}
