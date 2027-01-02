import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/data/home_models.dart' show readList, readMap;
import '../../rin/rin_motion.dart' show RinEmotion, RinGesture;

/// Una lección de Rin, como la entrega `GET /lessons/next` (contrato B11-1, `docs/contratos/lecciones.md`
/// de fintrack, §2 y §4). Los textos llegan listos y solo en español: la app los pinta como texto normal y
/// no calcula ninguna cifra. Un campo que no está aquí se ignora.
class Lesson {
  const Lesson({
    required this.id,
    required this.version,
    required this.pillar,
    required this.title,
    required this.seconds,
    required this.why,
    required this.emotion,
    required this.gesture,
    required this.concept,
    required this.explanation,
    required this.exercise,
    required this.feedback,
    required this.action,
    required this.check,
    required this.sources,
    required this.help,
  });

  /// `L01` a `L35`.
  final String id;
  final int version;

  /// `deuda`, `planificacion`, `ahorro` o `conciencia`.
  final String pillar;
  final String title;
  final int seconds;

  /// «¿Por qué veo esto?», con cifras de la persona.
  final String why;
  final RinEmotion emotion;

  /// null: Rin se queda quieto.
  final RinGesture? gesture;

  /// La idea clave, en una frase.
  final String concept;

  /// De 1 a 3 textos, uno por pantalla.
  final List<String> explanation;
  final LessonExercise exercise;
  final LessonFeedback feedback;
  final LessonAction action;

  /// La pregunta de comprensión.
  final LessonCheck check;
  final List<LessonSource> sources;

  /// Líneas de atención (la usa L05); casi siempre vacía.
  final List<LessonHelp> help;

  /// El cuerpo de `GET /lessons/next`. null si hoy no hay lección, o si su ejercicio es de un tipo que esta
  /// versión de la app no conoce (§4.1).
  static Lesson? fromResponse(Object? data) {
    final response = readMap(data);
    if (!response.containsKey('leccion')) throw const ContractException('Falta "leccion"');
    if (response['leccion'] == null) return null;
    final json = readMap(response['leccion']);
    final kind = _text(readMap(json['ejercicio']), 'tipo');
    return ExerciseKind.values.asNameMap().containsKey(kind) ? Lesson.fromJson(json) : null;
  }

  factory Lesson.fromJson(Map<String, dynamic> json) {
    final rin = readMap(json['rin']);
    final explanation = [
      for (final text in readList(json['explicacion']))
        text is String ? text : (throw const ContractException('"explicacion" trae algo que no es texto')),
    ];
    if (explanation.isEmpty) throw const ContractException('"explicacion" está vacía');
    return Lesson(
      id: _text(json, 'id'),
      version: _int(json, 'version'),
      pillar: _text(json, 'pilar'),
      title: _text(json, 'titulo'),
      seconds: _int(json, 'duracion_s'),
      why: _text(json, 'por_que'),
      // Todas las lecciones van con «pensativo» (§2).
      emotion: RinEmotion.values.asNameMap()[rin['emocion']] ?? RinEmotion.pensativo,
      gesture: RinGesture.values.asNameMap()[rin['gesto']],
      concept: _text(readMap(json['concepto']), 'texto'),
      explanation: explanation,
      exercise: LessonExercise._fromJson(readMap(json['ejercicio'])),
      feedback: LessonFeedback._fromJson(readMap(json['retroalimentacion'])),
      action: LessonAction._fromJson(readMap(json['accion'])),
      check: LessonCheck._fromJson(readMap(json['comprension'])),
      sources: [for (final s in readList(json['fuentes'])) LessonSource._fromJson(readMap(s))],
      help: [
        if (json['ayuda'] != null)
          for (final h in readList(json['ayuda'])) LessonHelp._fromJson(readMap(h)),
      ],
    );
  }
}

/// Los 6 tipos de ejercicio (§2.2), con el nombre que manda el servidor.
enum ExerciseKind { seleccion, prediccion, ordenar, comparacion, simulacion, reflexion }

/// El ejercicio, para pensar: lo que se responda no se guarda ni manda evento.
class LessonExercise {
  const LessonExercise({
    required this.kind,
    required this.question,
    required this.options,
    this.correct,
    this.correctOrder,
  });

  factory LessonExercise._fromJson(Map<String, dynamic> json) => LessonExercise(
    kind:
        ExerciseKind.values.asNameMap()[json['tipo']] ??
        (throw const ContractException('Tipo de ejercicio desconocido')),
    question: _text(json, 'pregunta'),
    options: _options(json),
    correct: _maybeText(json, 'correcta'),
    correctOrder: json['orden_correcto'] == null
        ? null
        : [for (final id in readList(json['orden_correcto'])) '$id'],
  );

  final ExerciseKind kind;
  final String question;
  final List<LessonOption> options;

  /// Id de la opción correcta. null en `ordenar`, `simulacion` y `reflexion`.
  final String? correct;

  /// Todos los ids en su orden. Solo en `ordenar`.
  final List<String>? correctOrder;
}

class LessonOption {
  const LessonOption({required this.id, required this.text, this.detail, this.result});

  factory LessonOption._fromJson(Map<String, dynamic> json) => LessonOption(
    id: _text(json, 'id'),
    text: _text(json, 'texto'),
    detail: _maybeText(json, 'detalle'),
    result: _maybeText(json, 'resultado'),
  );

  final String id;
  final String text;

  /// Solo en `comparacion`.
  final String? detail;

  /// Solo en `simulacion`.
  final String? result;
}

/// Lo que se dice después del ejercicio: [right] y [wrong], o solo [neutral] si no hay respuesta correcta.
class LessonFeedback {
  const LessonFeedback({this.right, this.wrong, this.neutral});

  factory LessonFeedback._fromJson(Map<String, dynamic> json) => LessonFeedback(
    right: _maybeText(json, 'acierto'),
    wrong: _maybeText(json, 'desacierto'),
    neutral: _maybeText(json, 'neutra'),
  );

  final String? right;
  final String? wrong;
  final String? neutral;
}

class LessonAction {
  const LessonAction({required this.label, required this.route, required this.doneWhen});

  factory LessonAction._fromJson(Map<String, dynamic> json) => LessonAction(
    label: _text(json, 'texto'),
    route: _text(json, 'ruta'),
    doneWhen: _text(json, 'hecha_cuando'),
  );

  final String label;

  /// Empieza por `/app/`. Quien la abra revisa que la app la conozca; si no, no muestra el botón (§2).
  final String route;

  /// `abrir` o `guardar`: cuándo cuenta como hecha.
  final String doneWhen;
}

class LessonCheck {
  const LessonCheck({
    required this.question,
    required this.options,
    required this.correct,
    required this.right,
    required this.wrong,
  });

  factory LessonCheck._fromJson(Map<String, dynamic> json) => LessonCheck(
    question: _text(json, 'pregunta'),
    options: _options(json),
    correct: _text(json, 'correcta'),
    right: _text(json, 'acierto'),
    wrong: _text(json, 'desacierto'),
  );

  final String question;
  final List<LessonOption> options;

  /// Id de la opción correcta.
  final String correct;
  final String right;
  final String wrong;
}

class LessonSource {
  const LessonSource({required this.title, required this.url, required this.reviewed});

  factory LessonSource._fromJson(Map<String, dynamic> json) =>
      LessonSource(title: _text(json, 'titulo'), url: _text(json, 'url'), reviewed: _text(json, 'revisada'));

  final String title;
  final String url;

  /// AAAA-MM-DD.
  final String reviewed;
}

/// Una línea de atención: [contact] es lo que se ve y [url] lo que se abre (`tel:` o `https:`).
class LessonHelp {
  const LessonHelp({required this.name, required this.contact, required this.url});

  factory LessonHelp._fromJson(Map<String, dynamic> json) =>
      LessonHelp(name: _text(json, 'nombre'), contact: _text(json, 'contacto'), url: _text(json, 'url'));

  final String name;
  final String contact;
  final String url;
}

List<LessonOption> _options(Map<String, dynamic> json) => [
  for (final option in readList(json['opciones'])) LessonOption._fromJson(readMap(option)),
];

String _text(Map<String, dynamic> json, String key) =>
    _maybeText(json, key) ?? (throw ContractException('Falta "$key" o no es texto'));

String? _maybeText(Map<String, dynamic> json, String key) => switch (json[key]) {
  final String value when value.isNotEmpty => value,
  _ => null,
};

int _int(Map<String, dynamic> json, String key) => switch (json[key]) {
  final int value => value,
  _ => throw ContractException('Falta "$key" o no es un entero'),
};
