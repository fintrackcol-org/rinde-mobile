import 'package:flutter/widgets.dart';
import 'package:rinde_mobile/design/tokens/rinde_colors.dart';
import 'package:rinde_mobile/design/tokens/rinde_layout.dart';
import 'package:rinde_mobile/design/tokens/rinde_typography.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/features/home/presentation/widgets/home_tap.dart' show HomeSurface;
import 'package:rinde_mobile/features/rin/rin.dart';

/// Maquetas para `docs/RIN_EN_MOBILE.md` (B10-6): pantallas que todavía no existen en la app.
///
/// Viven solo en `test/`. No son el diseño final ni se usan en la ficha de las tiendas: las capturas
/// reales las reemplazan cuando se programen la tarjeta (B10-4c) y la lección (B11-8a).
/// Lo único definitivo es Rin, que es el componente real de la app.
enum Maqueta {
  tarjeta('B10-4c'),
  leccion('B11-8a');

  const Maqueta(this.ficha);
  final String ficha;

  String get sello => 'Maqueta: pantalla aún no construida ($ficha)';
}

/// Pantalla de celular con el sello arriba y bloques grises donde iría lo que no se está mostrando.
class PantallaMaqueta extends StatelessWidget {
  const PantallaMaqueta({super.key, required this.tipo, required this.child});

  final Maqueta tipo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ColoredBox(
      color: p.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // El sello no crece con la letra de la persona: es una marca de la imagen, no de la pantalla.
          MediaQuery.withNoTextScaling(
            child: ColoredBox(
              color: p.ink,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s3),
                child: Text(
                  tipo.sello,
                  textAlign: TextAlign.center,
                  style: RindeType.bodyMedium.copyWith(color: p.surface, fontSize: 14),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(padding: const EdgeInsets.all(RindeSpace.s4), child: child),
          ),
        ],
      ),
    );
  }
}

/// Un bloque gris: aquí va algo de la pantalla que esta maqueta no dibuja.
class _Hueco extends StatelessWidget {
  const _Hueco({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: context.palette.surfaceMuted, borderRadius: RindeRadius.brX2),
    child: SizedBox(height: height),
  );
}

/// La tarjeta de Rin en el Inicio: Rin, el texto de B10-2 y los tres botones. Sin montos.
class TarjetaRinMaqueta extends StatelessWidget {
  const TarjetaRinMaqueta({super.key, required this.emotion, this.gesture, required this.texto});

  final RinEmotion emotion;
  final RinGesture? gesture;
  final String texto;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PantallaMaqueta(
      tipo: Maqueta.tarjeta,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: RindeSpace.s4,
        children: [
          const _Hueco(height: 132),
          HomeSurface(
            radius: RindeRadius.brX3,
            padding: const EdgeInsets.all(RindeSpace.s5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 96,
                  child: Center(
                    child: Rin(emotion: emotion, gesture: gesture, compact: true),
                  ),
                ),
                const SizedBox(height: RindeSpace.s4),
                Text(
                  texto,
                  textAlign: TextAlign.center,
                  style: RindeType.lead.copyWith(color: p.ink),
                ),
                const SizedBox(height: RindeSpace.s5),
                RindeButton(label: 'Ver ahora', onPressed: () {}),
                const SizedBox(height: RindeSpace.s2),
                RindeButtonRow(
                  even: true,
                  primary: RindeButton(
                    label: 'Después',
                    variant: RindeButtonVariant.outline,
                    onPressed: () {},
                  ),
                  secondary: RindeButton(
                    label: 'No me interesa',
                    variant: RindeButtonVariant.ghost,
                    onPressed: () {},
                  ),
                ),
              ],
            ),
          ),
          const Expanded(child: _Hueco(height: double.infinity)),
        ],
      ),
    );
  }
}

/// Rin dentro de una lección: barra de segmentos, Rin pensativo y la idea clave, con texto de ejemplo.
class LeccionRinMaqueta extends StatelessWidget {
  const LeccionRinMaqueta({super.key, this.gesture});

  final RinGesture? gesture;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PantallaMaqueta(
      tipo: Maqueta.leccion,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: RindeSpace.s2,
            children: [
              for (var i = 0; i < 4; i++)
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: i == 0 ? p.brand : p.surfaceMuted,
                      borderRadius: const BorderRadius.all(Radius.circular(RindeRadius.pill)),
                    ),
                    child: const SizedBox(height: 6),
                  ),
                ),
            ],
          ),
          const SizedBox(height: RindeSpace.s6),
          HomeSurface(
            radius: RindeRadius.brX3,
            padding: const EdgeInsets.all(RindeSpace.s6),
            child: Column(
              children: [
                SizedBox(
                  height: 96,
                  child: Rin(emotion: RinEmotion.pensativo, gesture: gesture, compact: true),
                ),
                const SizedBox(height: RindeSpace.s5),
                Text(
                  'Lección de ejemplo',
                  textAlign: TextAlign.center,
                  style: RindeType.title.copyWith(color: p.ink),
                ),
                const SizedBox(height: RindeSpace.s2),
                Text(
                  'Texto inventado: aquí va la idea clave de la lección.',
                  textAlign: TextAlign.center,
                  style: RindeType.lead.copyWith(color: p.ink.withValues(alpha: 0.7)),
                ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s4),
          const Expanded(child: _Hueco(height: double.infinity)),
        ],
      ),
    );
  }
}
