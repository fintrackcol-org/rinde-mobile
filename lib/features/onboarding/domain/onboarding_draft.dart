import 'dart:convert';

import '../../../core/region/money_text.dart';
import '../../../core/region/region.dart';
import 'commitments.dart';
import 'income_sources.dart';
import 'onboarding_flow.dart';

/// Qué quiere resolver primero (P01A, contrato B04-1 §2.5).
const improveFirstOptions = {'llegar', 'deudas', 'ahorro', 'gastos'};

/// «¿Te suele alcanzar…?» (P01B): la opción exacta y el valor que viaja como `usuallyEnough`.
const usuallyEnoughValues = {
  'sobra': 'si',
  'justo': 'a_veces',
  'falta': 'a_veces',
  'no_se': null,
  'prefiero_no': null,
};

/// BORRADOR LOCAL de la bienvenida: lo respondido que todavía no confirmó el servidor.
/// Va por usuario (nunca se mezcla entre cuentas) y se guarda cifrado, porque tiene plata.
class OnboardingDraft {
  const OnboardingDraft({
    required this.position,
    required this.country,
    required this.language,
    this.languagePicked = false,
    this.sources = const {},
    this.balance = '',
    this.items = const [],
    this.sentWelcome,
    this.welcomeConfirmed = false,
    this.sourcesSent = false,
    this.confirmedBalance,
    this.welcomeKey,
    this.improveFirst,
    this.usuallyEnoughChoice,
    this.otherSource = false,
    this.nextIncomeOn,
    this.noFixedIncomeDate = false,
    this.balanceSaidAt,
    this.paymentsReviewed,
    this.guestPlan,
  });

  /// Borrador nuevo: país sugerido y su idioma (el controlador lo cambia por el idioma que ya se ve).
  factory OnboardingDraft.fresh(String suggestedCountry) {
    final region = regionForCountry(suggestedCountry);
    return OnboardingDraft(
      position: OnboardingSteps.hello,
      country: region.country,
      language: region.language,
    );
  }

  /// Lee sin confiar: lo dañado vuelve al valor inicial en vez de romper la pantalla.
  /// Lee v1 y v2 (a un v1 solo le faltan los campos nuevos); otra versión se descarta entera.
  factory OnboardingDraft.fromJson(Object? json, {required String suggestedCountry}) {
    final fresh = OnboardingDraft.fresh(suggestedCountry);
    if (json is! Map || (json['v'] != 1 && json['v'] != version)) return fresh;
    final country = json['country'] is String && findCountry(json['country'] as String) != null
        ? json['country'] as String
        : fresh.country;
    final language = json['language'] is String && isAppLanguage(json['language'] as String)
        ? json['language'] as String
        : regionForCountry(country).language;
    final sources = <IncomeKind, IncomeSourceForm>{};
    if (json['sources'] is List) {
      for (final raw in json['sources'] as List) {
        final form = IncomeSourceForm.fromJson(raw);
        if (form != null) sources.putIfAbsent(form.kind, () => form);
      }
    }
    final items = json['items'] is List
        ? (json['items'] as List)
              .map(CommitmentItem.fromJson)
              .whereType<CommitmentItem>()
              .take(maxCommitments)
              .toList()
        : <CommitmentItem>[];
    final rawBalance = json['balance'] is String ? json['balance'] as String : '';
    // Solo un monto crudo como lo escribe el campo (sin signo, NaN ni exponentes); si no, se descarta.
    final balance = RegExp(r'^\d{1,10}(\.\d{0,2})?$').hasMatch(rawBalance) ? rawBalance : '';
    final saidAt = json['balanceSaidAt'];
    return OnboardingDraft(
      position: OnboardingSteps.read(json['position']),
      country: country,
      language: language,
      languagePicked: json['languagePicked'] == true,
      sources: sources,
      balance: balance,
      items: items,
      sentWelcome: json['sentWelcome'] is String ? json['sentWelcome'] as String : null,
      welcomeConfirmed: json['sentWelcome'] is String && json['welcomeConfirmed'] == true,
      sourcesSent: json['sourcesSent'] == true,
      confirmedBalance: json['confirmedBalance'] is num ? json['confirmedBalance'] as num : null,
      welcomeKey: json['welcomeKey'] is String ? json['welcomeKey'] as String : null,
      improveFirst: improveFirstOptions.contains(json['improveFirst'])
          ? json['improveFirst'] as String
          : null,
      usuallyEnoughChoice: usuallyEnoughValues.containsKey(json['usuallyEnoughChoice'])
          ? json['usuallyEnoughChoice'] as String
          : null,
      otherSource: json['otherSource'] == true,
      nextIncomeOn: readIsoDay(json['nextIncomeOn']),
      noFixedIncomeDate: json['noFixedIncomeDate'] == true,
      balanceSaidAt: balance.isNotEmpty && saidAt is String ? DateTime.tryParse(saidAt) : null,
      paymentsReviewed: json['paymentsReviewed'] is bool ? json['paymentsReviewed'] as bool : null,
      guestPlan: json['guestPlan'] is Map<String, dynamic> ? json['guestPlan'] as Map<String, dynamic> : null,
    );
  }

  static const version = 2;

  /// Lo escribió una app más nueva: no se entiende entero, así que no se pisa ni se borra.
  static bool isNewer(Object? json) =>
      json is Map &&
      switch (json['v']) {
        final int v => v > version,
        _ => false,
      };

  final int position;
  final String country;
  final String language;

  /// La persona eligió el idioma a mano: cambiar de país ya no lo cambia.
  final bool languagePicked;

  /// En el orden en que se marcaron.
  final Map<IncomeKind, IncomeSourceForm> sources;

  /// Saldo crudo; '' = no lo dijo (se envía null, no 0).
  final String balance;
  final List<CommitmentItem> items;

  /// Cuerpo de POST /money-profile/welcome que se empezó a enviar. Se anota ANTES de enviarlo: si la
  /// respuesta no llega (espera vencida, app cerrada), la etapa 1 pudo quedar en el servidor y al
  /// reabrir se retoma para guardar las fuentes en vez de perderlas.
  final String? sentWelcome;

  /// El servidor confirmó [sentWelcome]: si el siguiente intento manda lo mismo no se repite, y los
  /// pagos ya no se editan aquí.
  final bool welcomeConfirmed;

  /// PUT /money-profile/sources salió alguna vez: si después quita todas las fuentes, hay que mandar
  /// la lista vacía para borrarlas en el servidor.
  final bool sourcesSent;

  /// El saldo que el servidor respondió que guardó. No se vuelve a enviar: pisaría el que la persona
  /// corrija después en Mi plata.
  final num? confirmedBalance;

  /// Llave de idempotencia del último envío de la etapa 1 y lo que se envió con ella
  /// (`<llave> <huella>`): un reintento idéntico la repite; uno distinto saca otra.
  final String? welcomeKey;

  /// Uno de [improveFirstOptions]; null = no lo ha dicho.
  final String? improveFirst;

  /// Una clave de [usuallyEnoughValues]; null = no ha respondido. Nunca viaja: viaja [usuallyEnough].
  final String? usuallyEnoughChoice;

  /// Marcó «Otra fuente». Va aparte de [sources] porque es del mismo tipo que «Trabajo por mi cuenta».
  final bool otherSource;

  /// Cuándo vuelve a recibir plata (AAAA-MM-DD). null con [noFixedIncomeDate] = no tiene fecha fija; null
  /// sin él = no ha respondido.
  final String? nextIncomeOn;
  final bool noFixedIncomeDate;

  /// Cuándo dijo el [balance]; cambia cada vez que lo edita. null = no lo ha dicho.
  final DateTime? balanceSaidAt;

  /// true = confirmó sus pagos o dijo que no tiene; false = «Lo reviso después»; null = no ha llegado.
  /// Nunca viaja.
  final bool? paymentsReviewed;

  /// La última cifra del invitado, con las respuestas de las que salió (ver `savedPlan`). Nunca viaja.
  final Map<String, dynamic>? guestPlan;

  /// El saldo se dijo hace más de 150 días: para calcular o guardar hace falta el de hoy (B04-1, DB23).
  bool balanceExpired(DateTime now) =>
      balance.isNotEmpty &&
      balanceSaidAt != null &&
      now.difference(balanceSaidAt!) > const Duration(days: 150);

  String? get usuallyEnough => usuallyEnoughValues[usuallyEnoughChoice];

  /// Lo que viaja en la bienvenida de P01A y P01B. Sin responder, la clave no va (el servidor conserva lo
  /// que tenga); «No estoy seguro» y «Prefiero no responder» van como null.
  Map<String, dynamic> get answers => {
    'improveFirst': ?improveFirst,
    if (usuallyEnoughChoice != null) 'usuallyEnough': usuallyEnough,
  };

  bool get hasSources => sources.isNotEmpty || otherSource;

  /// Las deudas que salen de los tipos de pago, sin repetir. null = ninguna que reportar: no tener
  /// pagos de cuotas no es no tener deudas (contrato B04-1 §2.5), así que nunca es `[]` ni `ninguna`.
  List<String>? get debts {
    final out = {for (final i in items) ?i.type.debt};
    return out.isEmpty ? null : out.toList();
  }

  /// Cuerpo de PUT /money-profile/sources. El día del próximo ingreso va en todas las fuentes; sin
  /// respuesta, cada una conserva los días que traía un borrador de antes.
  List<Map<String, dynamic>> apiSources() {
    final date = nextIncomeOn;
    final days = date != null
        ? [int.parse(date.substring(8))]
        : noFixedIncomeDate
        ? <int>[]
        : null;
    return [
      for (final f in sources.values) (days == null ? f : f.copyWith(payDays: days)).toApi(),
      if (otherSource)
        // El nombre va sin traducir: es el valor del contrato.
        IncomeSourceForm(kind: IncomeKind.proyectos, name: 'Otra fuente', payDays: days ?? const []).toApi(),
    ];
  }

  /// Los pagos que salieron en la etapa 1, o null si no salió ninguno. Desde entonces no se editan y
  /// un reenvío los repite desde aquí, no desde la pantalla: el servidor no pisa ni borra pagos, así
  /// que otra lista los duplicaría. Si se omitieron, no hay nada que bloquear.
  List<Map<String, dynamic>>? get sentCommitments {
    final sent = sentWelcome;
    if (sent == null) return null;
    try {
      if (jsonDecode(sent) case {'commitments': final List<dynamic> list} when list.isNotEmpty) {
        return [
          for (final c in list)
            if (c is Map<String, dynamic>) c,
        ];
      }
    } on FormatException {
      // Una marca ilegible no bloquea nada.
    }
    return null;
  }

  OnboardingDraft copyWith({
    int? position,
    String? country,
    String? language,
    bool? languagePicked,
    Map<IncomeKind, IncomeSourceForm>? sources,
    String? balance,
    List<CommitmentItem>? items,
    String? Function()? sentWelcome,
    bool? welcomeConfirmed,
    bool? sourcesSent,
    num? Function()? confirmedBalance,
    String? welcomeKey,
    String? improveFirst,
    String? usuallyEnoughChoice,
    bool? otherSource,
    String? Function()? nextIncomeOn,
    bool? noFixedIncomeDate,
    DateTime? Function()? balanceSaidAt,
    bool? Function()? paymentsReviewed,
    Map<String, dynamic>? guestPlan,
  }) => OnboardingDraft(
    position: position ?? this.position,
    country: country ?? this.country,
    language: language ?? this.language,
    languagePicked: languagePicked ?? this.languagePicked,
    sources: sources ?? this.sources,
    balance: balance ?? this.balance,
    items: items ?? this.items,
    sentWelcome: sentWelcome != null ? sentWelcome() : this.sentWelcome,
    welcomeConfirmed: welcomeConfirmed ?? this.welcomeConfirmed,
    sourcesSent: sourcesSent ?? this.sourcesSent,
    confirmedBalance: confirmedBalance != null ? confirmedBalance() : this.confirmedBalance,
    welcomeKey: welcomeKey ?? this.welcomeKey,
    improveFirst: improveFirst ?? this.improveFirst,
    usuallyEnoughChoice: usuallyEnoughChoice ?? this.usuallyEnoughChoice,
    otherSource: otherSource ?? this.otherSource,
    nextIncomeOn: nextIncomeOn != null ? nextIncomeOn() : this.nextIncomeOn,
    noFixedIncomeDate: noFixedIncomeDate ?? this.noFixedIncomeDate,
    balanceSaidAt: balanceSaidAt != null ? balanceSaidAt() : this.balanceSaidAt,
    paymentsReviewed: paymentsReviewed != null ? paymentsReviewed() : this.paymentsReviewed,
    guestPlan: guestPlan ?? this.guestPlan,
  );

  Map<String, dynamic> toJson() => {
    'v': version,
    'position': OnboardingSteps.names[position],
    'country': country,
    'language': language,
    'languagePicked': languagePicked,
    'sources': [for (final f in sources.values) f.toJson()],
    'balance': balance,
    'items': [for (final i in items) i.toJson()],
    'sentWelcome': ?sentWelcome,
    if (welcomeConfirmed) 'welcomeConfirmed': true,
    if (sourcesSent) 'sourcesSent': true,
    'confirmedBalance': ?confirmedBalance,
    'welcomeKey': ?welcomeKey,
    'improveFirst': ?improveFirst,
    'usuallyEnoughChoice': ?usuallyEnoughChoice,
    if (otherSource) 'otherSource': true,
    'nextIncomeOn': ?nextIncomeOn,
    if (noFixedIncomeDate) 'noFixedIncomeDate': true,
    'balanceSaidAt': ?balanceSaidAt?.toUtc().toIso8601String(),
    'paymentsReviewed': ?paymentsReviewed,
    'guestPlan': ?guestPlan,
  };
}

/// Cuerpo de POST /money-profile/welcome.
///
/// La bienvenida siempre manda `incomeType: null` y `payDays: []`: los fija PUT /money-profile/sources
/// después (por eso el orden importa: si la bienvenida fuera después, borraría el tipo de ingreso).
/// `{}` = «Ahora no» (se marca la bienvenida sin respuestas).
///
/// Sin [debts] la clave no va: en una cuenta nueva es lo mismo que `null`, y así reintentar un envío de
/// una versión anterior sale idéntico, con su misma llave.
Map<String, dynamic> welcomeBody({
  required String balance,
  List<Map<String, dynamic>>? commitments,
  List<String>? debts,
  Map<String, dynamic> answers = const {},
}) => {
  'incomeType': null,
  'payDays': <int>[],
  'balance': moneyValue(balance),
  'commitments': ?commitments,
  'debts': ?debts,
  ...answers,
};

/// Huella estable del cuerpo, para saber si un intento anterior ya lo guardó.
String fingerprint(Map<String, dynamic> body) => jsonEncode(body);
