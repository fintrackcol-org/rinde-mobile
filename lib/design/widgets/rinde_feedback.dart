import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/rinde_colors.dart';
import '../tokens/rinde_layout.dart';
import '../tokens/rinde_typography.dart';
import 'rinde_art.dart';
import 'rinde_icon.dart';

/// [confirm] es el nivel 2 de las confirmaciones (Punto 9): un cambio guardado que deja la pantalla a la
/// vista. Violeta con chulo, para no confundirse con [info] (violeta sin ícono: invitaciones y pistas).
enum RindeBannerTone { error, success, info, neutral, confirm }

/// Altura del aviso breve sobre el borde de abajo: lo deja encima de la barra de pestañas.
const noticeBottom = 96.0;

/// Nivel 3 de las confirmaciones (Punto 9): un aviso breve abajo que se va solo, para lo que cierra la
/// pantalla sin dejar nada a la vista (borrar, cambiar una preferencia). Si la pantalla sigue a la
/// vista, va dentro de ella ([RindeBannerTone.confirm]). Reemplaza al que estaba, para no apilarlos.
void showRindeNotice(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final p = context.palette;
  unawaited(HapticFeedback.selectionClick());
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: RindeType.control.copyWith(color: p.canvas)),
        backgroundColor: p.ink,
        behavior: SnackBarBehavior.floating,
        // Encima de la barra de pestañas (64 + 12 de margen + 12 que sobresale Anotar) y de los botones
        // fijos de abajo: no tapa la siguiente acción.
        margin: const EdgeInsets.fromLTRB(RindeSpace.s4, 0, RindeSpace.s4, noticeBottom),
        shape: const RoundedRectangleBorder(borderRadius: RindeRadius.brXl),
        duration: const Duration(seconds: 4),
      ),
    );
}

/// Avisos de Rinde Web: error del servidor (destructive/10), éxito (mint/10), invitación
/// (violet/15) y neutro (white/10). Se anuncian al lector de pantalla al aparecer.
class RindeBanner extends StatelessWidget {
  const RindeBanner({
    super.key,
    required this.message,
    this.tone = RindeBannerTone.error,
    this.action,
    this.semanticsLabel,
  });

  final String message;

  /// Lo que oye el lector si no es [message] (con montos ocultos, `money.spoken(message)`).
  final String? semanticsLabel;
  final RindeBannerTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isPublic = p == RindePalette.public;
    final color = switch (tone) {
      RindeBannerTone.error => isPublic ? RindeBrand.destructive : p.negative,
      RindeBannerTone.success => isPublic ? RindeBrand.mint : p.positive,
      RindeBannerTone.info => isPublic ? RindeBrand.violetLight : p.brand,
      RindeBannerTone.neutral => p.ink.withValues(alpha: 0.8),
      // Tinta sobre violeta suave: el texto se lee en los tres temas; el violeta lo pone el chulo.
      RindeBannerTone.confirm => p.ink,
    };
    final background = switch (tone) {
      RindeBannerTone.info => RindeBrand.violet.withValues(alpha: 0.15),
      RindeBannerTone.neutral => p.ink.withValues(alpha: 0.1),
      RindeBannerTone.confirm => p.brandSoft,
      _ => color.withValues(alpha: 0.1),
    };
    final text = Text(
      message,
      semanticsLabel: semanticsLabel,
      style: RindeType.small.copyWith(color: color),
    );
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(color: background, borderRadius: RindeRadius.brXl),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (tone == RindeBannerTone.confirm)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: RindeIcon(
                        RindeIcons.circleCheck,
                        size: 20,
                        color: isPublic ? RindeBrand.violetLight : p.brand,
                      ),
                    ),
                    const SizedBox(width: RindeSpace.s2),
                    Expanded(child: text),
                  ],
                )
              else
                text,
              if (action != null) ...[const SizedBox(height: RindeSpace.s2), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Panel de Rinde (layout/Panel.jsx): radio 16, borde ink/10, fondo surface, padding 20.
class RindeCard extends StatelessWidget {
  const RindeCard({super.key, required this.child, this.padding = const EdgeInsets.all(RindeSpace.s5)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: RindeRadius.brX2,
        border: Border.all(color: p.line),
      ),
      // Cada texto, su propio nodo: si no, la lista junta los textos sueltos de la tarjeta en uno y
      // TalkBack los lee antes que los botones de arriba (lo que va debajo de un botón, primero).
      child: Semantics(
        explicitChildNodes: true,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Vacío dentro de una pantalla (sin movimientos, sin avisos...): tarjeta con ícono, título, texto y
/// una acción opcional (un [RindeButton] soft o un enlace) para salir del vacío.
class RindeEmptyState extends StatelessWidget {
  const RindeEmptyState({super.key, required this.title, this.icon, this.art, this.message, this.action});

  final String title;
  final RindeIcons? icon;

  /// El objeto de la sección, en vez del ícono de trazo.
  final RindeArt? art;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return RindeCard(
      padding: const EdgeInsets.all(RindeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (art case final art?) ...[
            Center(child: RindeArtImage(art, size: 64)),
            const SizedBox(height: RindeSpace.s2),
          ] else if (icon != null) ...[
            Center(
              child: ExcludeSemantics(child: RindeIcon(icon!, size: 24, color: p.inkMuted)),
            ),
            const SizedBox(height: RindeSpace.s2),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: RindeType.bodyMedium.copyWith(color: p.ink),
          ),
          if (message != null) ...[
            const SizedBox(height: RindeSpace.s2),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: RindeType.small.copyWith(color: p.inkMuted),
            ),
          ],
          if (action != null) ...[const SizedBox(height: RindeSpace.s4), action!],
        ],
      ),
    );
  }
}

/// Cuadro de ícono sobre un título (AuthLayout): 56, radio 16, violeta suave.
class RindeIconTile extends StatelessWidget {
  const RindeIconTile(this.icon, {super.key, this.tone});
  final RindeIcons icon;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final c = tone ?? RindeBrand.violetLight;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: RindeBrand.violet.withValues(alpha: 0.15),
        borderRadius: RindeRadius.brX2,
        border: Border.all(color: RindeBrand.violet.withValues(alpha: 0.3)),
      ),
      alignment: Alignment.center,
      child: RindeIcon(icon, size: 24, color: c),
    );
  }
}

/// Estado de pantalla completa (cargando, error, enlace vencido...): ícono, título, texto y acciones.
class RindeStateView extends StatelessWidget {
  const RindeStateView({
    super.key,
    required this.title,
    this.icon,
    this.leading,
    this.message,
    this.actions = const [],
  });

  final String title;
  final RindeIcons? icon;
  final Widget? leading;
  final String? message;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(RindeSpace.s6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: RindeSpace.authColumn),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) leading! else if (icon != null) RindeIconTile(icon!),
              const SizedBox(height: RindeSpace.s6),
              Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: RindeType.headline.copyWith(color: p.ink),
                ),
              ),
              if (message != null) ...[
                const SizedBox(height: RindeSpace.s2),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: RindeType.small.copyWith(color: p.inkMuted),
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: RindeSpace.s8),
                for (final (i, a) in actions.indexed) ...[
                  if (i > 0) const SizedBox(height: RindeSpace.s3),
                  a,
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
