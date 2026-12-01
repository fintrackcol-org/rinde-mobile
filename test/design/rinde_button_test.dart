import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_typography.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';

Future<void> _pump(WidgetTester tester, RindeButton button) => tester.pumpWidget(
  MaterialApp(
    theme: RindeTheme.light,
    home: Scaffold(
      body: Column(mainAxisAlignment: MainAxisAlignment.center, children: [button]),
    ),
  ),
);

void main() {
  for (final size in [RindeButtonSize.sm, RindeButtonSize.md]) {
    testWidgets('${size.name}: se ve de ${size.height.toInt()}, pero el toque responde en 48 dp', (
      tester,
    ) async {
      var taps = 0;
      await _pump(tester, RindeButton(label: 'Agregar', size: size, expand: false, onPressed: () => taps++));
      final visual = tester.getRect(
        find.descendant(of: find.byType(RindeButton), matching: find.byType(Material)),
      );
      // El dibujo no crece (con la letra de pruebas el texto lo empuja un punto); el área de toque, sí.
      expect(visual.height, lessThan(size.height + 2));
      expect(tester.getSize(find.byType(RindeButton)).height, greaterThanOrEqualTo(48));

      // Arriba y abajo del dibujo, dentro de los 48: también lo activa.
      await tester.tapAt(Offset(visual.center.dx, visual.top - 1));
      await tester.tapAt(Offset(visual.center.dx, visual.bottom + 1));
      expect(taps, 2);
      // Fuera de los 48: no.
      await tester.tapAt(Offset(visual.center.dx, visual.center.dy - 25));
      expect(taps, 2);
    });
  }

  testWidgets('cargando: ni el botón ni su margen responden', (tester) async {
    var taps = 0;
    await _pump(
      tester,
      RindeButton(label: 'Agregar', size: RindeButtonSize.md, loading: true, onPressed: () => taps++),
    );
    final visual = tester.getRect(
      find.descendant(of: find.byType(RindeButton), matching: find.byType(Material)),
    );
    await tester.tapAt(visual.center);
    await tester.tapAt(Offset(visual.center.dx, visual.top - 1));
    await tester.pump();
    expect(taps, 0);
  });

  testWidgets(
    'RindeButtonRow: lado a lado si caben; si una etiqueta se partiría, o con la letra al 130 % (el tope '
    'de la app), se apilan, el principal arriba',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Con la letra de pruebas (cada letra 18 de ancho) «Crear presupuesto» mide 306 + 48 de relleno y
      // «Cancelar» 144 + 48: caben lado a lado en 600, no en 400.
      for (final (width, scale, side) in [(600.0, 1.0, true), (400.0, 1.0, false), (320.0, 1.3, false)]) {
        tester.view.physicalSize = Size(width, 568);
        await tester.pumpWidget(
          MaterialApp(
            theme: RindeTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              body: Center(
                child: RindeButtonRow(
                  primary: RindeButton(label: 'Crear presupuesto', onPressed: () {}),
                  secondary: RindeButton(
                    label: 'Cancelar',
                    variant: RindeButtonVariant.outline,
                    expand: false,
                    onPressed: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        final primary = tester.getRect(find.widgetWithText(RindeButton, 'Crear presupuesto'));
        final secondary = tester.getRect(find.widgetWithText(RindeButton, 'Cancelar'));
        if (side) {
          expect(primary.right, lessThanOrEqualTo(secondary.left));
        } else {
          expect(primary.bottom, lessThanOrEqualTo(secondary.top));
        }
        // Con letra normal la etiqueta queda en una línea (24 de alto); antes a 400 se partía.
        if (scale == 1.0) expect(tester.getSize(find.text('Crear presupuesto')).height, 24);
      }
    },
  );

  // Al final: la fuente queda cargada para lo que corra después en este archivo.
  group('dos botones, con Inter Tight (la letra de pruebas no deja ver dónde se parte un texto)', () {
    setUpAll(() async {
      final bytes = File('assets/fonts/InterTight-Variable.ttf').readAsBytesSync();
      await (FontLoader(RindeType.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    });

    Future<void> row(WidgetTester tester, {required double width, required double scale}) {
      tester.view.physicalSize = Size(width, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(
        MaterialApp(
          theme: RindeTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              // Los de la hoja de dictar: «Repetir» con su ícono de 18.
              child: RindeButtonRow(
                leading: true,
                primary: RindeButton(label: 'Guardar ingreso', onPressed: () {}),
                secondary: RindeButton(
                  label: 'Repetir',
                  variant: RindeButtonVariant.outline,
                  expand: false,
                  leading: const SizedBox.square(dimension: 18),
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('320 de ancho con letra al 130 %: se apilan y ningún texto se parte', (tester) async {
      await row(tester, width: 320, scale: 1.3);
      // Una línea de buttonLg al 130 % mide 31,2.
      expect(tester.getSize(find.text('Guardar ingreso')).height, lessThan(40));
      expect(tester.getSize(find.text('Repetir')).height, lessThan(40));
      expect(
        tester.getCenter(find.text('Repetir')).dy,
        greaterThan(tester.getCenter(find.text('Guardar ingreso')).dy),
        reason: 'el principal arriba',
      );
    });

    testWidgets('390 de ancho con letra normal: lado a lado, en una línea', (tester) async {
      await row(tester, width: 390, scale: 1);
      expect(tester.getCenter(find.text('Repetir')).dy, tester.getCenter(find.text('Guardar ingreso')).dy);
      expect(tester.getSize(find.text('Guardar ingreso')).height, lessThan(30));
    });
  });
}
