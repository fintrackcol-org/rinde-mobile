import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../auth/application/session_controller.dart';
import '../../movements/application/movement_saver.dart';
import '../../movements/domain/conflict_message.dart';

/// La franja de la cola sin conexión arriba de cada pantalla (SyncStatus.jsx): lo anotado, editado o
/// eliminado que sigue en el teléfono, lo que el servidor rechazó y los conflictos sin ver, con el
/// enlace para revisarlo. Así nadie cree que ya llegó. Sin «Sin conexión» propio: la app no vigila la
/// red (se reintenta cada 30 s, movement_saver).
class SyncBanner extends ConsumerWidget {
  const SyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    // Lo del invitado no espera ninguna sincronización: vive en este celular.
    if (ref.watch(accountProvider)?.guest ?? false) return const SizedBox.shrink();
    final state = ref.watch(pendingMovementsProvider).value;
    final pending = state?.waitingCount ?? 0;
    // cardDropped y dateClamped sí se guardaron: son avisos de la lista, no rechazos (useOfflineSync.js).
    final rejected =
        (state?.rejected.where((r) => !r.cardDropped).length ?? 0) +
        (state?.changes.where((c) => c.rejected != null && !c.applied).length ?? 0);
    final conflicts = [
      for (final c in state?.changes ?? const <PendingChange>[])
        if (c.resolution case final resolution?)
          conflictMessage(op: c.op, resolution: resolution, removed: c.removed, name: c.name, t: t),
    ];
    // «Perdidos»: los que dicen que tu cambio no se aplicó.
    final lost = conflicts.where((c) => c.warning).length;
    if (pending == 0 && rejected == 0 && conflicts.isEmpty) return const SizedBox.shrink();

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
          if (conflicts.isNotEmpty)
            box(
              bg: lost > 0 ? p.caution.withValues(alpha: 0.1) : p.brandSoft,
              icon: lost > 0 ? RindeIcons.triangleAlert : RindeIcons.info,
              iconColor: lost > 0 ? p.caution : p.brand,
              onTap: () => context.go(Routes.movements),
              text: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: lost > 0
                          ? (lost == 1
                                ? t('1 cambio tuyo no se aplicó porque otro dispositivo lo modificó después. ')
                                : t(
                                    '{conflictsLost} cambios tuyos no se aplicaron porque otro dispositivo los modificó después. ',
                                    {'conflictsLost': lost},
                                  ))
                          : (conflicts.length == 1
                                ? t('Un conflicto de sincronización se resolvió a tu favor. ')
                                : t('{conflicts} conflictos de sincronización se resolvieron a tu favor. ', {
                                    'conflicts': conflicts.length,
                                  })),
                    ),
                    TextSpan(
                      text: t('Ver detalle'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ],
                ),
                style: RindeType.small.copyWith(color: lost > 0 ? p.ink : p.brand),
              ),
            ),
        ],
      ),
    );
  }
}
