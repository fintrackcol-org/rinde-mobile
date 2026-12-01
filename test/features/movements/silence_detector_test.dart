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

void main() {
  test('cuarto callado: termina entre 1,5 y 1,7 s después de dejar de hablar', () {
    final before = [..._steady(5, 0.02), ..._wavy(15, 0.5, 0.7)];
    expect(
      _stopsAfter([...before, ..._steady(40, 0.02)]),
      inInclusiveRange(before.length + 15, before.length + 17),
    );
  });

  test('con voces de fondo (lo que pasó en el A36) también termina, en vez de seguir hasta los 14 s', () {
    final before = [..._wavy(10, 0.35, 0.5), ..._wavy(20, 0.85, 0.95)];
    expect(
      _stopsAfter([...before, ..._wavy(60, 0.35, 0.5)]),
      inInclusiveRange(before.length + 15, before.length + 17),
    );
  });

  test('una pausa corta entre palabras no la termina', () {
    final before = [..._steady(5, 0.02), ..._wavy(10, 0.6, 0.8), ..._steady(8, 0.02), ..._wavy(10, 0.6, 0.8)];
    expect(_stopsAfter([...before, ..._steady(40, 0.02)]), greaterThanOrEqualTo(before.length + 15));
  });

  test('si empieza a hablar apenas se abre el micrófono, igual termina al callar', () {
    final before = [..._steady(2, 0), ..._wavy(15, 0.6, 0.8)];
    expect(
      _stopsAfter([...before, ..._steady(40, 0.02)]),
      inInclusiveRange(before.length + 15, before.length + 17),
    );
  });

  test('sin voz no termina sola: ni en silencio, ni con ruido de fondo, ni por un golpe al abrir', () {
    expect(_stopsAfter(_steady(140, 0.02)), isNull);
    expect(_stopsAfter(_wavy(140, 0.35, 0.5)), isNull);
    expect(_stopsAfter([1, 1, ..._steady(140, 0.02)]), isNull);
  });
}
