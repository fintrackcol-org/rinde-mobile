import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../movements/application/movement_saver.dart';

/// La franja de la cola sin conexión arriba de cada pantalla (SyncStatus.jsx): lo anotado que sigue
/// en el teléfono y lo que el servidor rechazó, con el enlace para revisarlo. Así nadie cree que ya
/// llegó. Sin «Sin conexión» propio: la app no vigila la red (se reintenta cada 30 s, movement_saver).
class SyncBanner extends ConsumerWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final state = ref.watch(pendingMovementsProvider).value;
    final pending = state?.items.length ?? 0;
    final rejected = state?.rejected.length ?? 0;
    if (pending == 0 && rejected == 0) return const SizedBox.shrink();

    String plural(int n, String one, String many) => '$n ${n == 1 ? t(one) : t(many)}';
    Widget box({
      required Color bg,
      required RindeIcons icon,
      required Color iconColor,
      required Widget text,
      VoidCallback? onTap,
    }) => Padding(
      padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s2, RindeSpace.s4, 0),
      child: Material(
        color: bg,
        borderRadius: RindeRadius.brXl,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: 10),
            child: Row(
              spacing: RindeSpace.s2,
              children: [
                RindeIcon(icon, size: 16, color: iconColor),
                Expanded(child: text),
              ],
            ),
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pending > 0)
            box(
              bg: p.brandSoft,
              icon: RindeIcons.cloudUpload,
              iconColor: p.brand,
              text: Text(
                t('{pending} de sincronizar. Se reintentará automáticamente.', {
                  'pending': plural(pending, 'movimiento pendiente', 'movimientos pendientes'),
                }),
                style: RindeType.small.copyWith(color: p.brand),
              ),
            ),
          if (rejected > 0)
            box(
              bg: p.negative.withValues(alpha: 0.1),
              icon: RindeIcons.triangleAlert,
              iconColor: p.negative,
              // Toda la franja lleva a la lista (en la app vive en Movimientos; en la web, en Mi plata).
              onTap: () => context.go(Routes.movements),
              text: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: rejected == 1
                          ? t('Un movimiento guardado sin conexión no se pudo sincronizar. ')
                          : t('{rejected} movimientos guardados sin conexión no se pudieron sincronizar. ', {
                              'rejected': rejected,
                            }),
                    ),
                    TextSpan(
                      text: t('Revisar'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ],
                ),
                style: RindeType.small.copyWith(color: p.ink),
              ),
            ),
        ],
      ),
    );
  }
}
