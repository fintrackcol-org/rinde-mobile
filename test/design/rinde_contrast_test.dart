import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/design/tokens/rinde_colors.dart';

double _lum(Color c) {
  double f(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

Color _over(Color top, Color base) => Color.alphaBlend(top, base);

double _ratio(Color a, Color b) {
  final hi = math.max(_lum(a), _lum(b));
  final lo = math.min(_lum(a), _lum(b));
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final entry in {
    'public': RindePalette.public,
    'light': RindePalette.light,
    'dark': RindePalette.dark,
  }.entries) {
    final p = entry.value;
    test('${entry.key}: ejemplo >= 4,5:1 y borde de campo >= 3:1 sobre sus superficies', () {
      final surfaces = [p.field, _over(p.surface, p.canvas), _over(p.surfaceMuted, p.canvas), p.canvas];
      for (final s in surfaces) {
        expect(_ratio(p.inkPlaceholder, s), greaterThanOrEqualTo(4.5));
        expect(_ratio(p.fieldLine, s), greaterThanOrEqualTo(3.0));
      }
    });
  }
}
