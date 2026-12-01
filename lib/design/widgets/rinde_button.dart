import 'package:material_ui/material_ui.dart';

import '../tokens/rinde_colors.dart';
import '../tokens/rinde_layout.dart';
import '../tokens/rinde_typography.dart';
import 'rinde_spinner.dart';

/// Variantes de `components/ui/button.jsx` más las dos del cierre violeta de la landing.
enum RindeButtonVariant {
  /// bg-primary (#6142FF) con texto blanco, fijo en los dos temas.
  primary,

  /// Borde ink/15, fondo transparente.
  outline,

  /// Texto ink/60, sin fondo.
  ghost,

  /// Fondo brand-soft, texto brand.
  soft,

  /// Fondo de tarjeta (bg-surface) con texto brand: un botón sobre un aviso brand-soft.
  surface,

  /// bg-obsidian con texto blanco, fijo en los dos temas, y el anillo white/10 que lo separa del fondo
  /// oscuro («Cerrar sesión» de la web).
  dark,

  /// Sobre fondo violeta: blanco con texto violeta ("Crear cuenta gratis").
  onBrand,

  /// Sobre fondo violeta: borde blanco/40 ("Ya tengo cuenta").
  onBrandOutline,
}

enum RindeButtonSize {
  sm(RindeSize.buttonSm),
  md(RindeSize.button),
  lg(RindeSize.buttonLg);

  const RindeButtonSize(this.height);
  final double height;
}

/// Botón de Rinde: radio 12 (o píldora), sin onda, se encoge un poco al presionar.
/// Mientras [loading] muestra el spinner y [loadingLabel], y no responde.
class RindeButton extends StatefulWidget {
  const RindeButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = RindeButtonVariant.primary,
    this.size = RindeButtonSize.lg,
    this.loading = false,
    this.loadingLabel,
    this.expand = true,
    this.pill = false,
    this.trailing,
    this.leading,
    this.semanticsLabel,
  });

  final String label;

  /// Lo que oye el lector en vez de [label] (con montos ocultos, `money.spoken(label)`).
  final String? semanticsLabel;
  final VoidCallback? onPressed;
  final RindeButtonVariant variant;
  final RindeButtonSize size;
  final bool loading;
  final String? loadingLabel;
  final bool expand;
  final bool pill;
  final Widget? trailing;
  final Widget? leading;

  TextStyle get _textStyle => (size == RindeButtonSize.lg ? RindeType.buttonLg : RindeType.bodyMedium)
      .copyWith(fontSize: size == RindeButtonSize.sm ? 14 : null);

  /// Lo que ocupa con el texto en una sola línea (cada ícono, de 18): [RindeButtonRow] lo usa para
  /// saber si los dos caben lado a lado.
  double _oneLineWidth(BuildContext context) {
    final text = TextPainter(
      text: TextSpan(text: label, style: _textStyle),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final icons = [leading, trailing].nonNulls.length;
    final padding = size == RindeButtonSize.sm ? RindeSpace.s4 : RindeSpace.s6;
    final width = text.maxIntrinsicWidth + 2 * padding + icons * (18 + RindeSpace.s2);
    text.dispose();
    return width;
  }

  @override
  State<RindeButton> createState() => _RindeButtonState();
}

class _RindeButtonState extends State<RindeButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (bg, fg, border) = switch (widget.variant) {
      RindeButtonVariant.primary => (RindeBrand.violet, RindeBrand.white, null),
      RindeButtonVariant.outline => (Colors.transparent, p.ink, p.lineStrong),
      RindeButtonVariant.ghost => (Colors.transparent, p.inkMuted, null),
      RindeButtonVariant.soft => (p.brandSoft, p.brand, p.brand.withValues(alpha: 0.2)),
      RindeButtonVariant.surface => (p.surface, p.brand, p.brand.withValues(alpha: 0.2)),
      RindeButtonVariant.dark => (
        RindeBrand.obsidian,
        RindeBrand.white,
        RindeBrand.white.withValues(alpha: 0.1),
      ),
      RindeButtonVariant.onBrand => (RindeBrand.white, RindeBrand.violet, null),
      RindeButtonVariant.onBrandOutline => (
        Colors.transparent,
        RindeBrand.white,
        RindeBrand.white.withValues(alpha: 0.4),
      ),
    };
    final textStyle = widget._textStyle.copyWith(color: fg);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final radius = BorderRadius.circular(widget.pill ? RindeRadius.pill : RindeRadius.xl);
    final label = widget.loading ? (widget.loadingLabel ?? widget.label) : widget.label;

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading) ...[RindeSpinner(size: 16, color: fg), const SizedBox(width: RindeSpace.s2)],
        if (!widget.loading && widget.leading != null) ...[
          IconTheme.merge(
            data: IconThemeData(color: fg, size: 16),
            child: widget.leading!,
          ),
          const SizedBox(width: RindeSpace.s2),
        ],
        Flexible(
          child: Text(
            label,
            semanticsLabel: widget.loading ? null : widget.semanticsLabel,
            style: textStyle,
            textAlign: TextAlign.center,
          ),
        ),
        if (!widget.loading && widget.trailing != null) ...[
          const SizedBox(width: RindeSpace.s2),
          DefaultTextStyle.merge(
            style: TextStyle(color: fg),
            child: widget.trailing!,
          ),
        ],
      ],
    );

    return Semantics(
      // Su propio nodo: sin esto, si es lo único tocable de un bloque, TalkBack lee todo el bloque como
      // este botón (Pagos del mes entero era un solo botón).
      container: true,
      button: true,
      enabled: _enabled,
      // El lector anuncia el estado de carga, no solo el texto.
      label: widget.loading ? label : null,
      excludeSemantics: widget.loading,
      // Se ve de 36 o 44 como en la web, pero el toque responde en 48 (el mínimo de Android): el margen
      // invisible de arriba y abajo también lo activa.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _enabled ? widget.onPressed : null,
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: (RindeSize.tapTarget - widget.size.height) / 2),
          child: AnimatedOpacity(
            opacity: widget.onPressed == null && !widget.loading ? 0.5 : 1,
            duration: RindeMotion.fast,
            child: AnimatedScale(
              scale: _pressed && !reduceMotion ? 0.98 : 1,
              duration: RindeMotion.fast,
              curve: RindeMotion.standard,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: widget.size.height),
                child: Material(
                  color: bg,
                  shape: RoundedRectangleBorder(
                    borderRadius: radius,
                    side: border == null ? BorderSide.none : BorderSide(color: border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _enabled ? widget.onPressed : null,
                    onHighlightChanged: (v) => setState(() => _pressed = v),
                    hoverColor: fg.withValues(alpha: 0.05),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: widget.size == RindeButtonSize.sm ? RindeSpace.s4 : RindeSpace.s6,
                        vertical: RindeSpace.s2,
                      ),
                      child: Center(widthFactor: widget.expand ? null : 1, child: content),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Enlace de texto (variante `link`): violeta, sin subrayado hasta presionarlo.
class RindeTextLink extends StatelessWidget {
  const RindeTextLink({
    super.key,
    required this.label,
    required this.onPressed,
    this.color,
    this.style,
    this.semanticsLabel,
  });

  final String label;

  /// Lo que oye el lector en vez de [label] (con montos ocultos, `money.spoken(label)`).
  final String? semanticsLabel;
  final VoidCallback? onPressed;
  final Color? color;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.brand;
    return Semantics(
      container: true,
      link: true,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(RindeRadius.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: RindeSize.tapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s1),
            child: Align(
              widthFactor: 1,
              child: Text(
                label,
                semanticsLabel: semanticsLabel,
                style: (style ?? RindeType.small.w(FontWeight.w500)).copyWith(color: c),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dos botones lado a lado, el principal ocupando el resto (`flex gap-3` de los formularios de la
/// web). [leading]: el secundario va a la izquierda («Atrás»); si no, a la derecha («Cancelar»). Si sus
/// textos no caben en una línea (pantalla angosta o letra grande), se apilan, el principal arriba: nunca
/// se parten.
class RindeButtonRow extends StatelessWidget {
  const RindeButtonRow({super.key, required this.primary, this.secondary, this.leading = false});

  final RindeButton primary;
  final RindeButton? secondary;
  final bool leading;

  @override
  Widget build(BuildContext context) {
    final other = secondary;
    if (other == null) return primary;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (primary._oneLineWidth(context) + RindeSpace.s3 + other._oneLineWidth(context) >
            constraints.maxWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RindeSpace.s2,
            children: [primary, other],
          );
        }
        return Row(
          spacing: RindeSpace.s3,
          children: [
            if (leading) other,
            Expanded(child: primary),
            if (!leading) other,
          ],
        );
      },
    );
  }
}
