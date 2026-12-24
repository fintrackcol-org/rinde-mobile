import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_typography.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/features/home/presentation/widgets/home_empty.dart';
import 'package:rinde_mobile/features/rin/rin.dart';
import 'package:rinde_mobile/features/rin/rin_motion.dart';
import 'package:rinde_mobile/features/rin/rin_painter.dart';
import 'package:rinde_mobile/features/rin_home/domain/rin_state.dart';

import 'rin_maquetas.dart';

// Las imágenes de `docs/RIN_EN_MOBILE.md`, «Inicio y lecciones» (B10-6). Siempre comprueba la cara, el
// gesto, que Rin quede quieto y que nada se corte. Solo escribe las imágenes si se le pide:
//
//   RIN_CAPTURAS=docs/rin-inicio-lecciones flutter test test/docs/rin_inicio_lecciones_test.dart
final _salida = Platform.environment['RIN_CAPTURAS'];

const _celular = Size(390, 844);
final _imagen = GlobalKey();

// Textos de `fintrack/ml/reglas/estados-rin.md` v0.6: E7 a E9, y E12 y E13.
const _conCalma = 'Vamos con calma. Tengo algo corto que te puede servir. ¿Lo vemos?';
const _encontre = 'Encontré algo que te puede servir. ¿Te cuento en un minuto?';

Future<void> _guardar(WidgetTester tester, String nombre) async {
  final salida = _salida;
  if (salida == null) return;
  final box = _imagen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    // Las pantallas completas van a 2x para que el documento no pese de más.
    final image = await box.toImage(pixelRatio: box.size.height > 200 ? 2 : 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$salida/$nombre.png').writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> _mostrar(WidgetTester tester, Widget body, {double letra = 1, bool quieto = false}) async {
  tester.view.physicalSize = _celular * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: RindeTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(letra), disableAnimations: quieto),
          child: child!,
        ),
        home: Scaffold(body: body),
      ),
    ),
  );
  await tester.pump();
}

Widget _pantalla(Widget child) => RepaintBoundary(
  key: _imagen,
  child: SizedBox.expand(
    child: Builder(
      builder: (context) => ColoredBox(color: Theme.of(context).scaffoldBackgroundColor, child: child),
    ),
  ),
);

/// Solo Rin, en `compact` y con 96 de alto, como en el Inicio.
Widget _soloRin(RinEmotion emotion, RinGesture? gesture) => Align(
  alignment: Alignment.topCenter,
  child: RepaintBoundary(
    key: _imagen,
    child: Builder(
      builder: (context) => ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: SizedBox(
          width: 180,
          height: 144,
          child: Center(
            child: SizedBox(
              height: 96,
              child: Rin(emotion: emotion, gesture: gesture, compact: true),
            ),
          ),
        ),
      ),
    ),
  ),
);

RinFrame _cuadro(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(of: find.byType(Rin), matching: find.byType(CustomPaint)),
  );
  return (paint.painter! as RinPainter).frame;
}

/// Si algún valor de gesto se sale del reposo.
bool _seMueve(RinFrame f) {
  bool off(double value, double rest) => (value - rest).abs() > 1e-9;
  return off(f.actY, 0) ||
      off(f.actSX, 1) ||
      off(f.actSY, 1) ||
      off(f.coinY, 0) ||
      off(f.coinSX, 1) ||
      off(f.coinSY, 1) ||
      off(f.waveL, 0) ||
      off(f.waveR, 0) ||
      f.sparks.any((s) => off(s.$1, 0));
}

/// Cuándo se nota cada gesto. Asentir pasa por el centro a los 400 ms: por eso se toma antes.
Duration _momento(RinGesture? gesture) => Duration(
  milliseconds: switch (gesture) {
    RinGesture.asentir => 300,
    RinGesture.toque => 250,
    RinGesture.celebrar => 800,
    _ => 700,
  },
);

/// Toma la imagen con el gesto a la vista y comprueba que después Rin queda quieto, con la misma cara.
Future<void> _capturar(
  WidgetTester tester,
  String nombre, {
  required RinEmotion emotion,
  RinGesture? gesture,
}) async {
  final rin = tester.widget<Rin>(find.byType(Rin));
  expect((rin.emotion, rin.gesture, rin.compact), (emotion, gesture, true));
  await tester.pump(_momento(gesture));
  expect(_seMueve(_cuadro(tester)), gesture != null);
  expect(_cuadro(tester).sparks.isNotEmpty, gesture == RinGesture.celebrar);
  await _guardar(tester, nombre);

  await tester.pump(gesture?.duration ?? Duration.zero);
  await tester.pump(RinPose.transition);
  await tester.pump();
  final frame = _cuadro(tester);
  expect(_seMueve(frame), isFalse);
  final pose = RinPose.target(emotion: emotion);
  for (final c in RinChannel.values) {
    expect(frame.pose[c], closeTo(pose[c], 1e-6), reason: c.name);
  }
  expect(tester.takeException(), isNull);
}

/// Cada botón muestra su texto completo, dentro de él y de la pantalla.
void _botonesCompletos(WidgetTester tester, List<String> labels) {
  for (final label in labels) {
    final text = find.text(label);
    final button = tester.getRect(find.ancestor(of: text, matching: find.byType(RindeButton)));
    final rect = tester.getRect(text);
    expect(button.contains(rect.topLeft) && button.contains(rect.bottomRight), isTrue, reason: label);
    expect((Offset.zero & _celular).contains(button.bottomRight), isTrue, reason: label);
    expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse, reason: label);
  }
}

/// Lo que toda maqueta cumple: el sello con su ficha y ninguna cifra en la pantalla.
void _esMaqueta(WidgetTester tester, String ficha) {
  final textos = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data!).toList();
  final sello = 'Maqueta: pantalla aún no construida ($ficha)';
  expect(textos.where((t) => t == sello), hasLength(1));
  expect(textos.where((t) => t != sello).join(' '), isNot(matches(RegExp(r'[\d$]'))));
}

void main() {
  setUpAll(() async {
    final salida = _salida;
    if (salida != null) Directory(salida).createSync(recursive: true);
    final bytes = File('assets/fonts/InterTight-Variable.ttf').readAsBytesSync();
    await (FontLoader(RindeType.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  group('Rin, cada cara y gesto de B10-2', () {
    const casos = <(RinEmotion, RinGesture?)>[
      (RinEmotion.empatico, null),
      (RinEmotion.curioso, RinGesture.asentir),
      (RinEmotion.feliz, RinGesture.saludar),
      (RinEmotion.tranquilo, null),
      (RinEmotion.dormido, null),
      (RinEmotion.pensativo, null),
      (RinEmotion.pensativo, RinGesture.asentir),
      (RinEmotion.pensativo, RinGesture.saludar),
      (RinEmotion.pensativo, RinGesture.celebrar),
      (RinEmotion.pensativo, RinGesture.toque),
    ];
    for (final (emotion, gesture) in casos) {
      final nombre = 'rin-${emotion.name}-${gesture?.name ?? 'sin-gesto'}';
      testWidgets(nombre, (tester) async {
        await _mostrar(tester, _soloRin(emotion, gesture));
        await _capturar(tester, nombre, emotion: emotion, gesture: gesture);
      });

      testWidgets('$nombre no se mueve con «reducir movimiento»', (tester) async {
        await _mostrar(tester, _soloRin(emotion, gesture), quieto: true);
        await tester.pump(_momento(gesture));
        expect(_seMueve(_cuadro(tester)), isFalse);
        expect(tester.hasRunningAnimations, isFalse);
      });
    }
  });

  group('La cuenta vacía', () {
    const vacia = SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16, 24, 16, 24),
        child: HomeEmpty(rin: RinState(RinEmotion.feliz, RinGesture.saludar)),
      ),
    );

    testWidgets('saluda una vez y queda quieta', (tester) async {
      await _mostrar(tester, _pantalla(vacia));
      await tester.pump(_momento(RinGesture.saludar));
      final rin = tester.widget<Rin>(find.byType(Rin));
      expect((rin.emotion, rin.gesture, rin.animate), (RinEmotion.feliz, RinGesture.saludar, true));
      expect(_seMueve(_cuadro(tester)), isTrue);
      await _guardar(tester, 'cuenta-vacia-saluda');
      await tester.pump(RinGesture.saludar.duration! + RinPose.transition);
      await tester.pump();
      expect(tester.widget<Rin>(find.byType(Rin)).animate, isFalse);
      expect(_seMueve(_cuadro(tester)), isFalse);
      await _guardar(tester, 'cuenta-vacia-quieto');
    });

    testWidgets('con «reducir movimiento» no saluda ni gasta el saludo', (tester) async {
      await _mostrar(tester, _pantalla(vacia), quieto: true);
      await tester.pump(_momento(RinGesture.saludar));
      expect(tester.widget<Rin>(find.byType(Rin)).animate, isFalse);
      await _mostrar(tester, _pantalla(vacia));
      await tester.pump(_momento(RinGesture.saludar));
      expect(tester.widget<Rin>(find.byType(Rin)).animate, isTrue);
      expect(_seMueve(_cuadro(tester)), isTrue);
    });

    testWidgets('con letra 1,3 el botón no se corta', (tester) async {
      await _mostrar(tester, _pantalla(vacia), letra: 1.3);
      await tester.pump(RinGesture.saludar.duration! + RinPose.transition);
      await tester.pump();
      _botonesCompletos(tester, ['Anotar mi primer gasto']);
      expect(tester.takeException(), isNull);
      await _guardar(tester, 'cuenta-vacia-letra-1-3');
    });
  });

  group('Maquetas de la tarjeta del Inicio (B10-4c)', () {
    const botones = ['Ver ahora', 'Después', 'No me interesa'];
    const casos = <(String, RinEmotion, RinGesture?, String, double)>[
      ('maqueta-01-tarjeta-empatico', RinEmotion.empatico, null, _conCalma, 1),
      ('maqueta-02-tarjeta-curioso-asentir', RinEmotion.curioso, RinGesture.asentir, _encontre, 1),
      ('maqueta-10-tarjeta-letra-1-3', RinEmotion.empatico, null, _conCalma, 1.3),
    ];
    for (final (nombre, emotion, gesture, texto, letra) in casos) {
      testWidgets(nombre, (tester) async {
        await _mostrar(
          tester,
          _pantalla(TarjetaRinMaqueta(emotion: emotion, gesture: gesture, texto: texto)),
          letra: letra,
        );
        expect(find.text(texto), findsOneWidget);
        _esMaqueta(tester, 'B10-4c');
        _botonesCompletos(tester, botones);
        await _capturar(tester, nombre, emotion: emotion, gesture: gesture);
      });
    }
  });

  group('Maquetas de la lección (B11-8a)', () {
    const casos = <(String, RinGesture?)>[
      ('maqueta-05-leccion-asentir', RinGesture.asentir),
      ('maqueta-06-leccion-saludar', RinGesture.saludar),
      ('maqueta-07-leccion-celebrar', RinGesture.celebrar),
      ('maqueta-08-leccion-toque', RinGesture.toque),
      ('maqueta-09-leccion-sin-gesto', null),
    ];
    for (final (nombre, gesture) in casos) {
      testWidgets(nombre, (tester) async {
        await _mostrar(tester, _pantalla(LeccionRinMaqueta(gesture: gesture)));
        _esMaqueta(tester, 'B11-8a');
        await _capturar(tester, nombre, emotion: RinEmotion.pensativo, gesture: gesture);
      });
    }
  });
}
