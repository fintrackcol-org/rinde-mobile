import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/tr.dart';
import '../tokens/rinde_colors.dart';
import '../tokens/rinde_layout.dart';
import '../tokens/rinde_typography.dart';
import 'rinde_button.dart';
import 'rinde_icon.dart';

/// Abre una hoja de Rinde (SheetPanel.jsx): fondo de página, la rayita para arrastrarla hacia abajo y
/// la «X» de «Cerrar» en la esquina. Cerrar con la X o arrastrando pide permiso como el botón atrás
/// (`maybePop`): una hoja que está guardando (PopScope con `canPop: false`) no se cierra a la mitad.
/// Se arrastra solo desde la rayita, como en la web: el contenido sigue desplazándose con el dedo.
/// Una hoja con formulario envuelve su contenido en [RindeSheetGuard] para no perder lo escrito.
Future<T?> showRindeSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useSafeArea = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: isScrollControlled,
  useSafeArea: useSafeArea,
  // El arrastre de Flutter cierra sin preguntar a PopScope: lo maneja la rayita.
  enableDrag: false,
  backgroundColor: Colors.transparent,
  elevation: 0,
  builder: (context) => RindeSheetFrame(child: builder(context)),
);

/// El marco de [showRindeSheet]. Público para probarlo suelto.
class RindeSheetFrame extends ConsumerStatefulWidget {
  const RindeSheetFrame({super.key, required this.child});

  final Widget child;

  /// Arrastrar más que esto (o soltar rápido hacia abajo) pide cerrar (CLOSE_OFFSET de la web).
  static const closeOffset = 100.0;
  static const closeVelocity = 700.0;

  @override
  ConsumerState<RindeSheetFrame> createState() => _RindeSheetFrameState();
}

class _RindeSheetFrameState extends ConsumerState<RindeSheetFrame> {
  double _dy = 0;
  bool _dragging = false;

  Future<void> _close() async {
    await Navigator.of(context).maybePop();
    // No se cerró (está guardando o pregunta «¿Salir sin guardar?»): vuelve a su lugar.
    if (mounted && (ModalRoute.of(context)?.isActive ?? false)) setState(() => _dy = 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return AnimatedContainer(
      duration: _dragging || MediaQuery.disableAnimationsOf(context) ? Duration.zero : RindeMotion.fast,
      transform: Matrix4.translationValues(0, _dy, 0),
      decoration: BoxDecoration(
        color: p.canvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: p.line)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // La rayita: toda la franja de arriba se puede arrastrar.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (d) => setState(() {
                  _dragging = true;
                  _dy = (_dy + d.delta.dy).clamp(0, double.infinity);
                }),
                onVerticalDragEnd: (d) {
                  final close =
                      _dy > RindeSheetFrame.closeOffset ||
                      (d.primaryVelocity ?? 0) > RindeSheetFrame.closeVelocity;
                  setState(() => _dragging = false);
                  close ? _close() : setState(() => _dy = 0);
                },
                child: SizedBox(
                  height: 28,
                  child: Center(
                    child: ExcludeSemantics(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: p.ink.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // El fondo llega al borde de abajo; el contenido queda encima de la barra del sistema.
              Flexible(child: SafeArea(top: false, child: widget.child)),
            ],
          ),
          PositionedDirectional(
            top: 2,
            end: 4,
            child: IconButton(
              onPressed: _close,
              tooltip: t('Cerrar'),
              style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
              icon: RindeIcon(RindeIcons.x, size: 20, color: p.ink.withValues(alpha: 0.5)),
            ),
          ),
        ],
      ),
    );
  }
}

/// El contenido de una hoja con formulario. Mientras [busy] (guardando) no se cierra; si [dirty] dice
/// que hay algo escrito, la X, el fondo, la rayita y atrás preguntan «¿Salir sin guardar?» (H-M11).
class RindeSheetGuard extends ConsumerWidget {
  const RindeSheetGuard({super.key, required this.busy, required this.dirty, required this.child});

  final bool busy;

  /// Se mira al intentar cerrar: así no hace falta redibujar la hoja con cada letra.
  final ValueGetter<bool> dirty;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PopScope(
    // Todo cierre pasa por aquí y decide con lo escrito en ese momento.
    canPop: false,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || busy) return;
      if (dirty() && !await confirmLeave(context, ref.read(trProvider))) return;
      // Una sola vez: un segundo cierre durante la salida sacaría de la pantalla de abajo.
      if (context.mounted && (ModalRoute.of(context)?.isActive ?? false)) Navigator.of(context).pop();
    },
    child: child,
  );
}

/// «¿Salir sin guardar?» (H-M11): true si eligió salir. Cerrar esta hoja es seguir editando.
Future<bool> confirmLeave(BuildContext context, Tr t) async =>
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
