import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../application/rin_home_providers.dart';

/// Interruptor «Rin en el Inicio» de Cuenta › Preferencias. Encendido por defecto.
class RinMuteTile extends ConsumerWidget {
  const RinMuteTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final muted = ref.watch(rinMutedProvider);
    // Un solo nodo para el lector de pantalla: el nombre con su interruptor.
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            RindeIcon(RindeIcons.laugh, color: p.ink.withValues(alpha: 0.7)),
            const SizedBox(width: RindeSpace.s3),
            Expanded(
              child: Text(t('Rin en el Inicio'), style: RindeType.control.copyWith(color: p.ink)),
            ),
            const SizedBox(width: RindeSpace.s2),
            Switch(
              value: !(muted ?? false),
              activeTrackColor: p.brandSolid,
              // Sin leer lo guardado no se sabe qué se estaría cambiando.
              onChanged: muted == null
                  ? null
                  : (on) => unawaited(ref.read(rinMutedProvider.notifier).set(!on)),
            ),
          ],
        ),
      ),
    );
  }
}
