import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_icon.dart';

/// Fila que se desliza a la izquierda para mostrar «Editar» y «Eliminar» (SwipeRow.jsx). Se decide
/// por distancia o por velocidad: un deslizamiento corto y rápido también abre. Abierta, tocarla la
/// cierra. El lector de pantalla tiene las dos acciones como acciones de la fila.
class SwipeRow extends StatefulWidget {
  const SwipeRow({
    super.key,
    required this.child,
    required this.label,
    required this.onEdit,
    required this.onDelete,
    required this.t,
  });

  final Widget child;

  /// La descripción del movimiento: «Editar Almuerzo».
  final String label;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Tr t;

  /// Ancho de las dos acciones (72 cada una).
  static const actions = 144.0;

  @override
  State<SwipeRow> createState() => _SwipeRowState();
}

class _SwipeRowState extends State<SwipeRow> {
  double _offset = 0;
  bool _dragging = false;

  bool get _open => _offset != 0 && !_dragging;

  void _close() => setState(() => _offset = 0);

  void _drag(DragUpdateDetails d) {
    final next = _offset + d.delta.dx;
    // Más allá del borde se frena, para que se sienta el límite.
    setState(() {
      _dragging = true;
      _offset = next > 0
          ? 0
          : next < -SwipeRow.actions
          ? -SwipeRow.actions + (next + SwipeRow.actions) / 4
          : next;
    });
  }

  void _end(DragEndDetails d) {
    final fling = d.primaryVelocity ?? 0; // px/s; negativo hacia la izquierda
    final open = fling < -400 || (fling < 400 && _offset < -SwipeRow.actions / 2);
    setState(() {
      _dragging = false;
      _offset = open ? -SwipeRow.actions : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = widget.t;
    Widget action(String text, RindeIcons icon, Color color, VoidCallback onTap) => SizedBox(
      width: SwipeRow.actions / 2,
      child: Material(
        color: color,
        child: InkWell(
          onTap: () {
            _close();
            onTap();
          },
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: RindeSpace.s1,
            children: [
              RindeIcon(icon, size: 20, color: RindeBrand.white),
              Text(text, style: RindeType.caption.w(FontWeight.w600).copyWith(color: RindeBrand.white)),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: t('Editar {label}', {'label': widget.label})): widget.onEdit,
        CustomSemanticsAction(label: t('Eliminar {label}', {'label': widget.label})): widget.onDelete,
      },
      child: ClipRRect(
        borderRadius: RindeRadius.brX2,
        child: Stack(
          children: [
            // Cerrada, las acciones no se pintan: así no asoman por las esquinas redondeadas.
            if (_offset != 0)
              Positioned.fill(
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      action(t('Editar'), RindeIcons.pencil, p.brandSolid, widget.onEdit),
                      action(t('Eliminar'), RindeIcons.trash2, p.negativeSolid, widget.onDelete),
                    ],
                  ),
                ),
              ),
            GestureDetector(
              onHorizontalDragUpdate: _drag,
              onHorizontalDragEnd: _end,
              // Abierta, tocar la fila la cierra en vez de abrir el detalle.
              onTap: _open ? _close : null,
              child: AnimatedContainer(
                duration: _dragging || MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 300),
                curve: const Cubic(0.32, 0.72, 0, 1),
                transform: Matrix4.translationValues(_offset, 0, 0),
                child: AbsorbPointer(absorbing: _open, child: widget.child),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
