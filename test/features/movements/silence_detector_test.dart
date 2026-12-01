import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/features/movements/presentation/record/voice_sheet.dart';

/// Cuántos volúmenes (uno cada 100 ms) hasta que la grabación termina sola; null si no termina.
int? _stopsAfter(List<double> levels) {
  final detector = SilenceDetector();
  for (final (i, level) in levels.indexed) {
    if (detector.add(level)) return i + 1;
  }
  return null;
}

List<double> _steady(int ticks, double level) => List.filled(ticks, level);

/// Algo que sube y baja, como voces lejanas o la propia voz entre sílabas.
List<double> _wavy(int ticks, double low, double high) => [
  for (var i = 0; i < ticks; i++) i.isEven ? low : high,
];

/// Una voz que se repite con este patrón durante [ticks].
List<double> _pattern(int ticks, List<double> pattern) => [
  for (var i = 0; i < ticks; i++) pattern[i % pattern.length],
];

/// Termina entre 1,5 y 1,7 s después de lo que se dijo en [before] (el suavizado arrastra un poco la voz).
Matcher _afterSilence(List<double> before) => inInclusiveRange(before.length + 15, before.length + 17);

void main() {
  test('lo que grabó el A36 con voces en el cuarto: termina 1,5 s después de callar, como en el celular', () {
    // Los volúmenes reales de la prueba del 1-dic: fondo entre 0,28 y 0,55, voz entre 0,72 y 1.
    const before = [
      0.00, 0.38, 0.45, 0.43, 0.45, 0.55, 0.48, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 1.00, 0.76, //
      0.93, 0.84, 0.84, 0.92, 0.90, 0.94, 0.72,
    ];
    const after = [0.42, 0.36, 0.37, 0.31, 0.28, 0.39, 0.42, 0.35, 0.43, 0.46, 0.42, 0.39, 0.43, 0.47, 0.46];
    // En el celular terminó en el volumen 38.
    expect(_stopsAfter([...before, ...after, ...after, ...after]), 38);
  });

  test('cuarto callado: termina 1,5 s después de dejar de hablar', () {
    final before = [..._steady(5, 0.02), ..._wavy(15, 0.5, 0.7)];
    expect(_stopsAfter([...before, ..._steady(40, 0.02)]), _afterSilence(before));
  });

  test('voces de fondo que suben y bajan: también termina, en vez de seguir hasta los 14 s', () {
    final before = [..._wavy(10, 0.35, 0.5), ..._wavy(20, 0.85, 0.95)];
    expect(_stopsAfter([...before, ..._wavy(60, 0.35, 0.5)]), _afterSilence(before));
  });

  test('si el fondo hace una pausa o el micrófono tarda en arrancar, igual termina', () {
    final pause = [
      ..._wavy(6, 0.45, 0.65),
      ..._steady(4, 0.1),
      ..._wavy(6, 0.45, 0.65),
      ..._wavy(20, 0.85, 0.95),
    ];
    expect(_stopsAfter([...pause, ..._wavy(60, 0.45, 0.65)]), _afterSilence(pause));
    final slowStart = [..._steady(3, 0), ..._wavy(10, 0.4, 0.6), ..._wavy(20, 0.85, 0.95)];
    expect(_stopsAfter([...slowStart, ..._wavy(60, 0.4, 0.6)]), _afterSilence(slowStart));
  });

  test('voz baja o el celular lejos: también se da por oída y termina', () {
    // Un ventilador a -46 dBFS y una voz con picos de -32 a -50 dBFS.
    final fan = [
      ..._steady(5, 0.1),
      ..._pattern(25, [0.45, 0.375, 0.25, 0.0]),
    ];
    expect(_stopsAfter([...fan, ..._steady(40, 0.1)]), _afterSilence(fan));
    // Cuarto en silencio total y voz a -36 dBFS.
    final silent = [..._steady(5, 0), ..._steady(20, 0.35)];
    expect(_stopsAfter([...silent, ..._steady(40, 0)]), _afterSilence(silent));
  });

  test('una frase que empieza fuerte y sigue más bajo no se corta a la mitad', () {
    final near = [
      ..._steady(5, 0.05),
      ..._steady(4, 0.95),
      ..._pattern(39, [0.45, 0.45, 0.2]),
    ];
    expect(_stopsAfter([...near, ..._steady(40, 0.05)]), _afterSilence(near));
    // Primero pegado a la boca y después con el celular lejos para mirar la pantalla.
    final away = [
      ..._steady(5, 0),
      ..._pattern(8, [1.0, 0.98, 0.85, 0.6]),
      ..._pattern(30, [0.55, 0.47, 0.35, 0.1]),
    ];
    expect(_stopsAfter([...away, ..._steady(40, 0)]), _afterSilence(away));
  });

  test('una pausa corta entre palabras no la termina', () {
    final before = [..._steady(5, 0.02), ..._wavy(10, 0.6, 0.8), ..._steady(8, 0.02), ..._wavy(10, 0.6, 0.8)];
    expect(_stopsAfter([...before, ..._steady(40, 0.02)]), _afterSilence(before));
  });

  test('si empieza a hablar apenas se abre el micrófono, igual termina al callar (hasta 2,1 s después)', () {
    // Sin fondo previo, primero tiene que oír medio segundo de silencio para saber cuál es.
    final before = [..._steady(2, 0), ..._wavy(15, 0.6, 0.8)];
    expect(
      _stopsAfter([...before, ..._steady(40, 0.02)]),
      inInclusiveRange(before.length + 15, before.length + 21),
    );
  });

  test('un golpe suelto no cuenta como voz: termina después de lo que se dijo de verdad', () {
    expect(_stopsAfter([..._steady(5, 0.02), 1.0, ..._steady(140, 0.02)]), isNull);
    final before = [..._steady(6, 0.02), 1.0, ..._steady(20, 0.02), ..._wavy(15, 0.6, 0.8)];
    expect(_stopsAfter([...before, ..._steady(40, 0.02)]), _afterSilence(before));
  });

  test('sin voz no termina sola: ni en silencio ni con ruido de fondo', () {
    expect(_stopsAfter(_steady(140, 0.02)), isNull);
    expect(_stopsAfter(_wavy(140, 0.35, 0.5)), isNull);
  });
}
