import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';

/// La barra de una lección: un segmento por pantalla, llenos hasta la actual. Con movimiento reducido
/// cambia de una vez.
class LessonProgress extends ConsumerWidget {
  const LessonProgress({super.key, required this.step, required this.total});

  /// Desde 0.
  final int step;
  final int total;

  @visibleForTesting
  static Key trackKey(int i) => ValueKey('segmento-$i');
  @visibleForTesting
  static Key fillKey(int i) => ValueKey('segmento-lleno-$i');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : RindeMotion.state;
    return Semantics(
      container: true,
      label: ref.watch(trProvider)('Paso {step} de {total}', {'step': step + 1, 'total': total}),
      child: Row(
        spacing: RindeSpace.s2,
        children: [
          for (var i = 0; i < total; i++)
            Expanded(
              child: ClipRRect(
                key: trackKey(i),
                borderRadius: const BorderRadius.all(Radius.circular(RindeRadius.pill)),
                child: ColoredBox(
                  color: p.lineStrong,
                  child: SizedBox(
                    height: 6,
                    child: AnimatedFractionallySizedBox(
                      duration: duration,
                      curve: RindeMotion.out,
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: i <= step ? 1 : 0,
                      child: ColoredBox(key: fillKey(i), color: p.brand),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
