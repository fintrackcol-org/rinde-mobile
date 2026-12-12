import 'movement.dart';

/// Lo que se entendió de «almuerzo 15 mil», «ayer taxi 9.000» o «me pagaron 300 mil».
class SpokenEntry {
  const SpokenEntry({
    required this.type,
    required this.amount,
    required this.options,
    required this.description,
    required this.date,
    required this.dateSaid,
    required this.ambiguous,
    this.incomeCue,
  });

  final MovementType type;

  /// El número mayor que se dijo; null si no hubo un monto válido.
  final double? amount;

  /// Con una cantidad («2 almuerzos de 12 mil»): el precio y el total, para elegir.
  final List<double> options;
  final String description;

  /// AAAA-MM-DD: la que se dijo, u hoy si no se dijo ninguna.
  final String date;

  /// Si se dijo una fecha («ayer», «el 12 de octubre»). La web siempre manda la fecha; la app solo la
  /// cambia si se dijo, para no pisar «Ayer» elegido a mano.
  final bool dateSaid;

  /// Se dijo más de un número: hay que revisar el monto.
  final bool ambiguous;

  /// La frase que lo volvió ingreso («me pagaron»), para decirle a la persona por qué.
  final String? incomeCue;
}

/// El tope de la API (MAX_AMOUNT de lib/money.js).
const _maxAmount = 9999999999.99;

RegExp _re(String source, {bool ignoreCase = false}) =>
    RegExp(source, unicode: true, caseSensitive: !ignoreCase);

/// Verbos que indican que entró plata; todo lo demás se toma como gasto.
const _incomeVerbs =
    r'me pagaron|pagaron|recib[ií]|me consignaron|me dieron|me entr[oó]|me entraron|me transfirieron|me depositaron|me giraron|me abonaron|me devolvieron|gan[eé]|cobr[eé]|vend[ií]|got paid|paid me|received|earned|me pagaram|pagaram|recebi|ganhei';

/// Sustantivos que suelen ser ingreso pero también nombran gastos («prima del seguro», «sueldo de la
/// empleada»): cuentan al dictar y en WhatsApp, no al escribir en Anotar.
const _incomeNouns = r'salario|sueldo|prima|ingreso|salary|paycheck|income|refund|sal[aá]rio|renda';

final _incomeWords = _re('(?<!\\p{L})($_incomeVerbs|$_incomeNouns)(?!\\p{L})');
final _incomeVerbsOnly = _re('(?<!\\p{L})($_incomeVerbs)(?!\\p{L})');

/// «Hice 38 mil»: lo que ganó quien trabaja por días (FT-0038), solo si el monto va justo después.
final _workIncome = _re(r'(?<!\p{L})(?:(?:me\s+)?hice|i\s+made|made|fiz)(?=\s+\$?\s?\d)', ignoreCase: true);

/// Montos dichos solo con palabras, como se habla en Colombia.
final _spokenAmounts = [
  (_re(r'(?<!\p{L})(?<!\d\s*)medio palo(?!\p{L})'), 500000.0),
  (_re(r'(?<!\p{L})(?<!\d\s*)(un palo|un mill[oó]n)(?!\p{L})'), 1000000.0),
  (_re(r'(?<!\p{L})(?<!\d\s*)una luca(?!\p{L})'), 1000.0),
  (_re(r'(?<!\p{L})(?<!\d\s*)mil pesos(?!\p{L})'), 1000.0),
];

const _units = {
  'mil': 1e3,
  'k': 1e3,
  'luca': 1e3,
  'lucas': 1e3,
  'palo': 1e6,
  'palos': 1e6,
  'millon': 1e6,
  'millón': 1e6,
  'millones': 1e6,
  'thousand': 1e3,
  'million': 1e6,
  'millions': 1e6,
  'milhao': 1e6,
  'milhão': 1e6,
  'milhoes': 1e6,
  'milhões': 1e6,
};

/// Un número (con puntos o comas) y su unidad opcional. Pegado a letras por delante no es un monto.
final _number = _re(
  r'(?<![\p{L}\d.,])\$?\s?(\d+(?:[.,]\d+)*)\s*(mil|k|lucas?|palos?|mill[oó]n|millones|thousand|millions?|milh[aã]o|milh[oõ]es)?(?!\p{L})',
);

const _quantityWords = ['dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez'];
final _quantityWord = _re('(?<!\\p{L})(${_quantityWords.join('|')})(?!\\p{L})(?!\\s+(mil|mill))');

const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];
const _weekdays = ['domingo', 'lunes', 'martes', 'miercoles', 'jueves', 'viernes', 'sabado']; // como getDay
const _daysAgo = {
  'un': 1,
  'una': 1,
  'dos': 2,
  'tres': 3,
  'cuatro': 4,
  'cinco': 5,
  'seis': 6,
  'siete': 7,
  'ocho': 8,
  'nueve': 9,
  'diez': 10,
};

/// Fecha local, o null si el día no existe en ese mes («31 de febrero»). [month] va de 0 a 11.
DateTime? _valid(int year, int month, int day) {
  final date = DateTime(year, month + 1, day);
  return date.day == day ? date : null;
}

DateTime _addDays(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

bool _afterToday(DateTime d, DateTime today) => d.isAfter(today);

/// Formas de decir cuándo fue, de la más precisa a la más general. Nunca dan una fecha futura.
final _datePatterns = <(RegExp, DateTime? Function(RegExpMatch, DateTime))>[
  (
    _re(
      r'(?<!\p{L})(?:el\s+)?(\d{1,2})\s+de\s+(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre)(?:\s+(?:de|del)\s+(\d{4}))?(?!\p{L})',
      ignoreCase: true,
    ),
    (m, today) {
      final name = m[2]!.toLowerCase();
      final month = name == 'setiembre' ? 8 : _months.indexOf(name);
      final year = m[3] != null ? int.parse(m[3]!) : today.year;
      final date = _valid(year, month, int.parse(m[1]!));
      if (date == null || m[3] != null || !_afterToday(date, today)) return date;
      return _valid(year - 1, month, int.parse(m[1]!));
    },
  ),
  (
    _re(r'(?<!\p{L})(antier|anteayer|antes de ayer)(?!\p{L})', ignoreCase: true),
    (m, today) => _addDays(today, -2),
  ),
  (_re(r'(?<!\p{L})(ayer|yesterday|ontem)(?!\p{L})', ignoreCase: true), (m, today) => _addDays(today, -1)),
  (_re(r'(?<!\p{L})(hoy|today|hoje)(?!\p{L})', ignoreCase: true), (m, today) => today),
  (
    _re(
      r'(?<!\p{L})hace\s+(\d{1,2}|una?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez)\s+d[ií]as?(?!\p{L})',
      ignoreCase: true,
    ),
    (m, today) => _addDays(today, -(_daysAgo[m[1]!.toLowerCase()] ?? int.parse(m[1]!))),
  ),
  (
    _re(
      r'(?<!\p{L})hace\s+(\d{1,2}|una?|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez)\s+semanas?(?!\p{L})',
      ignoreCase: true,
    ),
    (m, today) => _addDays(today, -7 * (_daysAgo[m[1]!.toLowerCase()] ?? int.parse(m[1]!))),
  ),
  (
    // «el lunes de la semana pasada»: ese día de la semana anterior, no hoy menos 7.
    _re(
      r'(?<!\p{L})(?:el\s+)?(domingo|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado)\s+de\s+la\s+semana\s+pasada(?!\p{L})',
      ignoreCase: true,
    ),
    (m, today) {
      final plain = m[1]!.toLowerCase().replaceAll('é', 'e').replaceAll('á', 'a');
      // Semanas de lunes a domingo, como se dice en Colombia.
      final monday = _addDays(today, -((today.weekday + 6) % 7) - 7);
      return _addDays(monday, (_weekdays.indexOf(plain) + 6) % 7);
    },
  ),
  (_re(r'(?<!\p{L})(?:la\s+)?semana\s+pasada(?!\p{L})', ignoreCase: true), (m, today) => _addDays(today, -7)),
  (
    _re(
      r'(?<!\p{L})(?:el\s+)?(pasado\s+)?(domingo|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado)(\s+pasado)?(?!\p{L})',
      ignoreCase: true,
    ),
    (m, today) {
      final plain = m[2]!.toLowerCase().replaceAll('é', 'e').replaceAll('á', 'a');
      final back = (today.weekday % 7 - _weekdays.indexOf(plain) + 7) % 7;
      // «El lunes pasado» dicho un lunes es el de hace una semana; «el lunes», hoy.
      return _addDays(today, -(back == 0 && (m[1] != null || m[3] != null) ? 7 : back));
    },
  ),
  (
    // «el 12 gasté…»: día de este mes. No si sigue una unidad («el 15 mil» es un monto).
    _re(r'(?<!\p{L})el\s+(\d{1,2})(?![\d.,])(?!\s*(?:mil|k|lucas?|palos?|mill))(?!\p{L})', ignoreCase: true),
    (m, today) {
      final day = int.parse(m[1]!);
      final date = _valid(today.year, today.month - 1, day);
      return date != null && !_afterToday(date, today) ? date : _valid(today.year, today.month - 2, day);
    },
  ),
];

/// «un millón 200 mil» o «1 millón 200 mil».
final _millionsAndThousands = _re(
  r'(?<!\p{L})(un|\d+)\s+mill[oó]n(?:es)?\s+(?:y\s+)?(\d{1,3})\s+mil(?!\p{L})',
  ignoreCase: true,
);

/// Puntuación y comillas que el dictado deja al principio o al final («Almuerzo.»).
final _edgePunctuation = _re('^[\\s.,;:!?¡¿"“”\']+|[\\s.,;:!?¡¿"“”\']+\$');

const _fillerSource =
    r'(?<!\p{L})(me pagaron|me consignaron|me dieron|me entr[oó]|me entraron|me transfirieron|me depositaron|me giraron|me abonaron|me devolvieron|gan[eé]|cobr[eé]|recib[ií]|gast[eé]|pagu[eé]|compr[eé]|y cada un[oa]|cada un[oa]|me cost[oó]|cost[oó]|me sali[oó]|de|en|por|a|el|la|los|las|pesos?|got paid|paid me|received|earned|me pagaram|recebi|ganhei|i spent|spent|i paid|paid|i bought|bought|for|on|at|the|dollars?|bucks|gastei|paguei|comprei|em|no|na|o|os|as|reais)(?!\p{L})';
final _fillerAtStart = _re('^(?:$_fillerSource)\\s*', ignoreCase: true);
final _fillerAtEnd = _re('\\s*(?:$_fillerSource)\$', ignoreCase: true);

/// Quita las palabras de relleno solo de los bordes: «pagué el arriendo» → «arriendo».
String _trimFiller(String text) {
  var out = text.trim();
  for (var prev = ''; prev != out;) {
    prev = out;
    out = out
        .replaceFirst(_fillerAtStart, '')
        .replaceFirst(_fillerAtEnd, '')
        .replaceAll(_edgePunctuation, '')
        .trim();
  }
  return out;
}

final _grouped = RegExp(r'^\d{1,3}([.,]\d{3})+$');

/// Los grupos de 3 dígitos son miles; 1 o 2 tras el separador son decimales. Otra cosa no es monto.
double _toNumber(String digits) {
  if (_grouped.hasMatch(digits)) return double.parse(digits.replaceAll(RegExp('[.,]'), ''));
  if (RegExp(r'^\d+[.,]\d{1,2}$').hasMatch(digits)) return double.parse(digits.replaceFirst(',', '.'));
  if (RegExp(r'^\d+$').hasMatch(digits)) return double.parse(digits);
  return double.infinity;
}

/// Si la cifra ya trae puntos de miles («30.000mil»), el «mil» se dijo de más.
double _unitValue(String digits, String? unit) {
  final factor = _units[unit] ?? 1;
  return factor == 1e3 && _grouped.hasMatch(digits) ? 1 : factor;
}

class _Found {
  _Found({
    required this.text,
    required this.value,
    required this.plain,
    required this.index,
    this.beforeWord = false,
    this.atEnd = false,
  });
  final String text;
  double value;
  final bool plain;
  final int index;
  final bool beforeWord;
  final bool atEnd;
}

bool _isQuantity(_Found f) => f.plain && f.value == f.value.roundToDouble() && f.value >= 2 && f.value <= 20;

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// parseSpokenTransaction de la web (lib/voiceEntry.js), el mismo intérprete del dictado, de Anotar y
/// de WhatsApp. Corre en el teléfono, sin red ni IA: la categoría la elige el servidor al guardar.
/// [smallMeansThousands]: «almuerzo 15» son 15 mil (en pesos sí; en dólares no). [receivedLabel]: la
/// descripción de un ingreso que solo dice el monto. [nounsMeanIncome]: false en el formulario escrito,
/// donde solo un verbo («me pagaron») vuelve ingreso lo escrito.
SpokenEntry parseSpokenEntry(
  String text, {
  required DateTime now,
  bool smallMeansThousands = true,
  String receivedLabel = 'Pago recibido',
  bool nounsMeanIncome = true,
}) {
  final today = DateTime(now.year, now.month, now.day);
  // La fecha se quita primero para que su número («el 12 de octubre») no se tome como monto.
  var rest = text.trim();
  DateTime? said;
  for (final (pattern, toDate) in _datePatterns) {
    final match = pattern.firstMatch(rest);
    final date = match == null ? null : toDate(match, today);
    if (match != null && date != null) {
      said = date;
      rest = '${rest.substring(0, match.start)} ${rest.substring(match.end)}'
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      break;
    }
  }
  final spoken = rest.replaceFirstMapped(
    _millionsAndThousands,
    (m) => '${(m[1]!.toLowerCase() == 'un' ? 1 : int.parse(m[1]!)) * 1000000 + int.parse(m[2]!) * 1000}',
  );
  final lower = spoken.toLowerCase();
  final work = _workIncome.firstMatch(lower);
  final workIncome = work != null;
  final cue = (work ?? (nounsMeanIncome ? _incomeWords : _incomeVerbsOnly).firstMatch(lower))?[0];
  final type = cue != null ? MovementType.income : MovementType.expense;

  final found = <_Found>[
    for (final m in _number.allMatches(lower))
      _Found(
        text: m[0]!.trim(),
        value: _toNumber(m[1]!) * _unitValue(m[1]!, m[2]),
        plain: m[2] == null,
        index: m.start,
        beforeWord: RegExp(r'^\s*\p{L}', unicode: true).hasMatch(lower.substring(m.end)),
        atEnd: lower.substring(m.end).trim().isEmpty,
      ),
  ];
  for (final (pattern, value) in _spokenAmounts) {
    final m = pattern.firstMatch(lower);
    if (m != null) found.add(_Found(text: m[0]!, value: value, plain: false, index: m.start));
  }
  // «tres almuerzos de 15 mil»: la cantidad en palabras cuenta como un número más, si va antes.
  if (found.length == 1) {
    final word = _quantityWord.firstMatch(lower);
    if (word != null && word.start < found.first.index) {
      found.add(
        _Found(text: word[0]!, value: _quantityWords.indexOf(word[1]!) + 2.0, plain: true, index: -1),
      );
    }
  }

  _Found? biggest;
  for (final f in found) {
    if (f.value > (biggest?.value ?? 0)) biggest = f;
  }
  // El dictado a veces se come el «mil»: un número sin unidad, menor que 100 y al final es en miles.
  if (smallMeansThousands && biggest != null && biggest.plain && biggest.atEnd && biggest.value < 100) {
    biggest.value *= 1000;
  }
  final amount = biggest != null && biggest.value > 0 && biggest.value <= _maxAmount ? biggest.value : null;

  // Las cantidades que van después del monto, o varias a la vez, describen lo comprado.
  final counts = [
    for (final f in found)
      if (f != biggest && _isQuantity(f)) f,
  ];
  final described = [
    for (final f in counts)
      if (counts.length > 1 || (f.index > biggest!.index && f.beforeWord)) f,
  ];
  final amounts = [
    for (final f in found)
      if (!described.contains(f)) f,
  ];

  // «2 almuerzos de 12 mil»: el precio dicho y el total; la persona elige.
  final quantity = amounts.length == 2
      ? amounts.where((f) => f != biggest && _isQuantity(f)).firstOrNull
      : null;
  final total = quantity != null && amount != null && amount * quantity.value <= _maxAmount
      ? amount * quantity.value
      : null;
  final options = amount == null ? <double>[] : [amount, ?total];

  // Solo se quita el número usado como monto: «2 almuerzos de 12 mil» → «2 almuerzos».
  var description = workIncome ? spoken.replaceFirst(_workIncome, ' ') : spoken;
  if (biggest != null) {
    description = description.replaceFirst(RegExp(RegExp.escape(biggest.text), caseSensitive: false), ' ');
  }
  description = _trimFiller(description.replaceAll(RegExp(r'\s+'), ' ').replaceAll(_edgePunctuation, ''));
  if (description.length > 200) description = description.substring(0, 200);
  if (description.isNotEmpty) {
    description = description[0].toUpperCase() + description.substring(1);
  } else if (type == MovementType.income) {
    description = receivedLabel;
  }

  return SpokenEntry(
    type: type,
    amount: amount,
    options: options,
    description: description,
    date: _iso(said ?? today),
    dateSaid: said != null,
    ambiguous: amounts.length > 1,
    incomeCue: cue,
  );
}
