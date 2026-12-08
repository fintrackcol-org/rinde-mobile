import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n/tr.dart';
import '../tokens/rinde_colors.dart';
import '../tokens/rinde_layout.dart';
import '../tokens/rinde_typography.dart';
import 'rinde_button.dart';
import 'rinde_icon.dart';
import 'rinde_motion.dart';
import 'rinde_skeleton.dart';

/// Abre la pantalla de «hecho» en lugar de la hoja que guardó: quien abrió la hoja recibe null (sin
/// aviso) y, al salir, vuelve a donde estaba.
void showRindeDone(BuildContext context, Widget view) {
  if (ModalRoute.of(context)?.isActive ?? false) {
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => view));
  }
}

/// Nivel 1 de las confirmaciones (Punto 9): la pantalla violeta de «Gasto guardado», como resumen de lo
/// que el servidor ya confirmó. Sin confeti, sin temporizador y siempre con una salida a mano. Todas las
/// operaciones de nivel 1 la usan: no se hace otra pantalla violeta por módulo.
class RindeDoneView extends StatefulWidget {
  const RindeDoneView({
    super.key,
    required this.title,
    required this.primary,
    this.secondary,
    this.pending = false,
    this.haptic,
    this.summary = const [],
    this.rows = const [],
    this.notes = const [],
  });

  final String title;

  /// onPressed null: apagado (mientras pasa algo que no se debe cruzar, como «Deshacer»).
  final ({String label, VoidCallback? onPressed}) primary;
  final ({String label, VoidCallback? onPressed})? secondary;

  /// Guardado en el celular, sin respuesta del servidor: reloj en vez del chulo y sin vibrar.
  final bool pending;

  /// Si vibra al confirmar: null mientras no se sabe (por ejemplo, si se pasó del presupuesto). Se
  /// decide una sola vez, con el primer valor que no sea null.
  final bool? haptic;

  /// Debajo del título: lo anotado y sus enlaces.
  final List<Widget> summary;

  /// Las cifras confirmadas, en la caja ([RindeDoneRow]).
  final List<Widget> rows;

  /// Debajo de la caja: avisos y preguntas.
  final List<Widget> notes;

  @override
  State<RindeDoneView> createState() => _RindeDoneViewState();
}

class _RindeDoneViewState extends State<RindeDoneView> {
  bool _decided = false;

  @override
  void initState() {
    super.initState();
    _vibrate();
  }

  @override
  void didUpdateWidget(RindeDoneView old) {
    super.didUpdateWidget(old);
    _vibrate();
  }

  void _vibrate() {
    if (_decided || widget.haptic == null) return;
    _decided = true;
    if (widget.haptic! && !widget.pending) unawaited(HapticFeedback.lightImpact());
  }

  @override
  Widget build(BuildContext context) {
    final secondary = widget.secondary;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: RindeBrand.violet,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.all(RindeSpace.s4),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - RindeSpace.s4 * 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RindeFadeUp(
                      offset: 12,
                      duration: RindeMotion.page,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: RindeSpace.s6),
                          Container(
                            width: 64,
                            height: 64,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(color: RindeBrand.white, shape: BoxShape.circle),
                            child: RindeIcon(
                              widget.pending ? RindeIcons.clock : RindeIcons.checkBold,
                              size: 32,
                              color: RindeBrand.violet,
                            ),
                          ),
                          const SizedBox(height: RindeSpace.s6),
                          Semantics(
                            liveRegion: true,
                            header: true,
                            child: Text(
                              widget.title,
                              style: RindeType.display.copyWith(color: RindeBrand.white),
                            ),
                          ),
                          const SizedBox(height: RindeSpace.s2),
                          ...widget.summary,
                          if (widget.rows.isNotEmpty) ...[
                            const SizedBox(height: RindeSpace.s8),
                            RindeDoneBox(
                              padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4),
                              child: Column(
                                children: [
                                  for (final (i, r) in widget.rows.indexed) ...[
                                    if (i > 0)
                                      Divider(height: 1, color: RindeBrand.white.withValues(alpha: 0.3)),
                                    r,
                                  ],
                                ],
                              ),
                            ),
                          ],
                          for (final note in widget.notes) ...[const SizedBox(height: RindeSpace.s4), note],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: RindeSpace.s8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: RindeSpace.s2,
                        children: [
                          RindeButton(
                            label: widget.primary.label,
                            variant: RindeButtonVariant.onBrand,
                            size: RindeButtonSize.lg,
                            onPressed: widget.primary.onPressed,
                          ),
                          if (secondary != null)
                            TextButton(
                              onPressed: secondary.onPressed,
                              style: TextButton.styleFrom(
                                foregroundColor: RindeBrand.white,
                                minimumSize: const Size.fromHeight(RindeSize.buttonLg),
                                textStyle: RindeType.buttonLg,
                              ),
                              child: Text(secondary.label),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// La caja hundida de [RindeDoneView]: más oscura que el fondo para que el blanco se lea (6,8:1).
class RindeDoneBox extends StatelessWidget {
  const RindeDoneBox({super.key, required this.child, this.padding = const EdgeInsets.all(RindeSpace.s4)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(color: RindeBrand.violetSunken, borderRadius: RindeRadius.brX2),
    child: Padding(padding: padding, child: child),
  );
}

/// Una cifra confirmada de [RindeDoneView]. Sin [value], todavía llega: se ve el bloque de carga, nunca
/// una cifra de antes. Si no llegó (error), quien la usa no pone la fila.
class RindeDoneRow extends ConsumerWidget {
  const RindeDoneRow({super.key, required this.label, this.value});

  final String label;
  final Widget? value;

  static final valueStyle = RindeType.lead.w(FontWeight.w600).copyWith(color: RindeBrand.white);

  @override
  Widget build(BuildContext context, WidgetRef ref) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 60),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: RindeSpace.s2),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            Expanded(
              child: Text(label, style: RindeType.control.copyWith(color: RindeBrand.white)),
            ),
            const SizedBox(width: RindeSpace.s4),
            // Una cifra muy larga (letra al doble en 320 de ancho) se parte en vez de desbordar.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
              child:
                  value ??
                  Semantics(
                    label: ref.watch(trProvider)('Cargando…'),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: RindeBrand.white),
                      child: const RindeSkeleton(width: 96, height: 22),
                    ),
                  ),
            ),
          ],
        ),
      ),
    ),
  );
}
