import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_sheet.dart';
import '../../auth/application/session_controller.dart';
import '../../onboarding/presentation/demo_panel.dart';
import '../../onboarding/presentation/widgets/onboarding_shell.dart';
import 'rinde_tab_scaffold.dart';
import 'sync_banner.dart';

/// Marco de una pantalla que se abre encima de otra: franja demo, botón de salida de 48 y título.
/// Las subpantallas de [subScreenTab] (Mi plata, Presupuestos, Tarjetas…) llevan además la barra de
/// pestañas abajo, como la web en el celular. Abierta sin pantalla anterior (un enlace directo), atrás lleva a
/// [fallback] en vez de cerrar la app (el `backPath` de la web).
class PushedFrame extends ConsumerWidget {
  const PushedFrame({
    super.key,
    required this.child,
    this.title,
    this.closeLabel,
    this.back = true,
    this.fallback = Routes.app,
    this.busy = false,
    this.dirty = false,
  });

  final Widget child;

  /// null: solo el botón (el título va en el contenido).
  final String? title;

  /// Lo que dice el botón al lector; por defecto «Volver».
  final String? closeLabel;

  /// true: flecha al principio. false: «X» al final (cerrar sin guardar).
  final bool back;
  final String fallback;

  /// Mientras se guarda algo que sigue aunque se salga (Anotar): ni la X ni atrás sacan de la pantalla,
  /// para que nadie crea que no se guardó y lo anote otra vez.
  final bool busy;

  /// Hay algo escrito sin guardar (Anotar): la X y atrás preguntan antes de perderlo.
  final bool dirty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final t = ref.watch(trProvider);
    final demo = ref.watch(sessionControllerProvider.select((s) => s.value?.session?.demo ?? false));
    // Fuera del router (pruebas de un widget suelto) no hay ruta: sin barra.
    final tab = GoRouter.maybeOf(context) == null || RindeTabScaffold.keyboardOpen(context)
        ? null
        : subScreenTab(GoRouterState.of(context).uri.path);
    Future<void> leave() async {
      if (dirty && !await _confirmLeave(context, t)) return;
      if (!context.mounted) return;
      context.canPop() ? context.pop() : context.go(fallback);
    }

    final close = IconButton(
      onPressed: busy ? null : leave,
      tooltip: closeLabel ?? t('Volver'),
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      icon: RindeIcon(back ? RindeIcons.chevronLeft : RindeIcons.x, size: 24, color: p.ink),
    );
    final heading = title == null
        ? null
        : Expanded(
            child: Semantics(
              header: true,
              // Un nombre largo con la letra grande no empuja la pantalla: dos líneas (el lector lo lee entero).
              child: Text(
                title!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: RindeType.headline.copyWith(color: p.ink),
              ),
            ),
          );
    return PopScope(
      canPop: !busy && !dirty && context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || busy) return;
        dirty ? leave() : context.go(fallback);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (p.brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: p.canvas,
          body: Column(
            children: [
              // También aquí se dice que es una demostración.
              if (demo) DemoStrip(onTap: () => showDemoPanel(context)),
              Expanded(
                child: SafeArea(
                  top: !demo,
                  bottom: tab == null,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(RindeSpace.s1, RindeSpace.s2, RindeSpace.s1, 0),
                        child: Row(
                          children: back
                              ? [
                                  close,
                                  if (heading != null) ...[const SizedBox(width: RindeSpace.s1), heading],
                                ]
                              : [const SizedBox(width: RindeSpace.s3), heading ?? const Spacer(), close],
                        ),
                      ),
                      const SyncBanner(),
                      Expanded(child: child),
                      if (tab != null)
                        Padding(
                          padding: RindeTabBar.margin(context).copyWith(top: RindeSpace.s2),
                          child: RindeTabBar(current: tab, atRoot: false),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// «¿Salir sin guardar?» (H-M11): true si eligió salir. Cerrar la hoja es seguir editando.
Future<bool> _confirmLeave(BuildContext context, Tr t) async =>
    await showRindeSheet<bool>(
      context: context,
      builder: (sheet) {
        final p = sheet.palette;
        return Padding(
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s6, RindeSpace.s4, RindeSpace.s6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(t('¿Salir sin guardar?'), style: RindeType.title.copyWith(color: p.ink)),
              ),
              const SizedBox(height: RindeSpace.s2),
              Text(t('Lo que escribiste no se guardará.'), style: RindeType.body.copyWith(color: p.inkMuted)),
              const SizedBox(height: RindeSpace.s5),
              RindeButton(label: t('Seguir editando'), onPressed: () => Navigator.of(sheet).pop(false)),
              const SizedBox(height: RindeSpace.s2),
              RindeButton(
                label: t('Salir'),
                variant: RindeButtonVariant.outline,
                onPressed: () => Navigator.of(sheet).pop(true),
              ),
            ],
          ),
        );
      },
    ) ??
    false;
