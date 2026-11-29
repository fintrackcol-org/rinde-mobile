import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/i18n/tr.dart';
import '../design/tokens/rinde_colors.dart';
import '../design/tokens/rinde_layout.dart';
import '../design/tokens/rinde_typography.dart';
import '../design/widgets/rinde_button.dart';
import 'routes.dart';

/// Ruta desconocida (NotFound.jsx): «404», por qué y «Volver al inicio». Sin esto go_router muestra su
/// propia pantalla de error en inglés. Llega cuando haya enlaces que abran la app.
class NotFoundScreen extends ConsumerWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Scaffold(
      backgroundColor: RindeBrand.obsidian,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(RindeSpace.s4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: RindeSpace.s6,
              children: [
                Text(
                  '404',
                  style: RindeType.display.copyWith(fontSize: 96, height: 1, color: RindeBrand.violetLight),
                ),
                Text(
                  t('La página que buscas no existe o fue movida.'),
                  textAlign: TextAlign.center,
                  style: RindeType.body.copyWith(color: RindeBrand.white.withValues(alpha: 0.6)),
                ),
                RindeButton(
                  label: t('Volver al inicio'),
                  size: RindeButtonSize.lg,
                  expand: false,
                  onPressed: () => context.go(Routes.app),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lo que se ve donde una pantalla se rompió al dibujarse, en la app publicada (ErrorBoundary.jsx):
/// «Algo salió mal» en vez de la caja gris de Flutter. En depuración sigue la pantalla roja, que
/// dice el error.
class BuildErrorView extends ConsumerWidget {
  const BuildErrorView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(RindeSpace.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: RindeSpace.s3,
          children: [
            Text(t('Algo salió mal'), style: RindeType.title.copyWith(color: p.ink)),
            // Puede romperse algo fuera del router (pocas veces): entonces solo el aviso.
            if (GoRouter.maybeOf(context) != null)
              RindeButton(
                label: t('Ir al inicio'),
                variant: RindeButtonVariant.outline,
                expand: false,
                onPressed: () => context.go(Routes.app),
              ),
          ],
        ),
      ),
    );
  }
}
