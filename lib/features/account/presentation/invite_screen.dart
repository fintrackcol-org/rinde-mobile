import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_art.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../shell/presentation/pushed_frame.dart';

/// Dirección pública de Rinde: la que recibe el amigo (APP_URL de Invite.jsx).
const appUrl = 'https://www.rindecol.online';

/// `/app/invitar` (Invite.jsx): compartir Rinde con amigos. No hay premio ni se cuenta quién se
/// registra. El teléfono siempre tiene hoja de compartir, así que «Compartir Rinde» siempre sale.
class InviteScreen extends ConsumerStatefulWidget {
  const InviteScreen({super.key});

  @override
  ConsumerState<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends ConsumerState<InviteScreen> {
  final _shareButton = GlobalKey();
  var _copied = false;
  var _error = false;

  Future<void> _copy() async {
    setState(() => _error = false);
    try {
      await Clipboard.setData(const ClipboardData(text: appUrl));
      if (!mounted) return;
      setState(() => _copied = true);
      await Future<void>.delayed(const Duration(seconds: 2));
      if (mounted) setState(() => _copied = false);
    } on Object {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _share(Tr t) async {
    final box = _shareButton.currentContext?.findRenderObject() as RenderBox?;
    // Cerrar la hoja de compartir no es un error.
    await SharePlus.instance.share(
      ShareParams(
        title: t('Rinde'),
        text: '${t('Estoy organizando mis finanzas con Rinde. Pruébala y armemos una vaca:')} $appUrl',
        // El iPad abre la hoja junto al botón.
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return PushedFrame(
      title: t('Invitar amigos'),
      fallback: Routes.account,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s1, RindeSpace.s4, RindeSpace.s6),
        children: [
          Text(
            t('Compárteles Rinde y armen una vaca juntos.'),
            style: RindeType.body.copyWith(color: p.inkMuted),
          ),
          const SizedBox(height: RindeSpace.s6),
          RindeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: p.brandSoft, borderRadius: RindeRadius.brXl),
                      child: const RindeArtImage(RindeArt.group, size: 32),
                    ),
                    const SizedBox(width: RindeSpace.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              t('Ordenen sus cuentas juntos'),
                              style: RindeType.title.copyWith(color: p.ink),
                            ),
                          ),
                          const SizedBox(height: RindeSpace.s1),
                          Text(
                            t('Mándales el enlace por WhatsApp o por donde prefieras.'),
                            style: RindeType.small.copyWith(color: p.inkMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: RindeSpace.s4),
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        label: t('Enlace de Rinde'),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          alignment: AlignmentDirectional.centerStart,
                          padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3),
                          decoration: BoxDecoration(
                            color: p.field,
                            borderRadius: RindeRadius.brXl,
                            border: Border.all(color: p.fieldLine),
                          ),
                          child: SelectableText(
                            appUrl,
                            maxLines: 1,
                            style: RindeType.small.copyWith(color: p.ink),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: RindeSpace.s2),
                    IconButton(
                      onPressed: _copy,
                      tooltip: t('Copiar enlace'),
                      style: IconButton.styleFrom(
                        fixedSize: const Size(48, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: RindeRadius.brXl,
                          side: BorderSide(color: p.lineStrong),
                        ),
                      ),
                      icon: RindeIcon(_copied ? RindeIcons.check : RindeIcons.copy, color: p.ink),
                    ),
                  ],
                ),
                const SizedBox(height: RindeSpace.s2),
                Semantics(
                  liveRegion: true,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 20),
                    child: Text(
                      _copied ? t('Enlace copiado.') : '',
                      style: RindeType.small.copyWith(color: p.positive),
                    ),
                  ),
                ),
                if (_error)
                  Text(
                    t('No se pudo copiar. Selecciona el enlace y cópialo a mano.'),
                    style: RindeType.small.copyWith(color: p.negative),
                  ),
                const SizedBox(height: RindeSpace.s2),
                RindeButton(
                  key: _shareButton,
                  label: t('Compartir Rinde'),
                  leading: const RindeIcon(RindeIcons.share2, size: 18, color: RindeBrand.white),
                  onPressed: () => _share(t),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
