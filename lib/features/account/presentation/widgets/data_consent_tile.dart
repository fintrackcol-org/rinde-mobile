import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../application/data_consent_controller.dart';
import '../../domain/data_consent_text.dart';
import 'account_sheet.dart';
import 'data_consent_field.dart';

/// Interruptor «Ayúdanos a mejorar Rinde» de Cuenta › Preferencias (E0-15 §5.4). Encender espera al
/// servidor; apagar corta la analítica en el acto y, si no se pudo confirmar, lo dice.
class DataConsentTile extends ConsumerStatefulWidget {
  const DataConsentTile({super.key});

  @override
  ConsumerState<DataConsentTile> createState() => _DataConsentTileState();
}

class _DataConsentTileState extends ConsumerState<DataConsentTile> {
  String? _error;

  DataConsentController get _consent => ref.read(dataConsentProvider.notifier);

  @override
  void initState() {
    super.initState();
    // Al entrar a Cuenta se vuelve a intentar lo que quedó sin leer o sin confirmar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(dataConsentProvider);
      if (!state.ready || state.withdrawal != null) unawaited(_consent.refresh());
    });
  }

  Future<void> _toggle(bool on, ConsentText? text) async {
    setState(() => _error = null);
    if (!on) {
      if (await _confirmOff() && mounted) await _consent.turnOff();
      return;
    }
    if (text == null) return;
    try {
      await _consent.turnOn(text);
    } catch (e) {
      if (mounted) setState(() => _error = moneyErrorText(e, ref.read(trProvider)));
    }
  }

  Future<bool> _confirmOff() async {
    final t = ref.read(trProvider);
    final text = offTextFor(ref.read(displayLanguageProvider));
    return await showAccountSheet<bool>(
          context,
          title: text.offTitle,
          child: Builder(
            builder: (sheet) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(text.offBody, style: RindeType.body.copyWith(color: sheet.palette.inkMuted)),
                const SizedBox(height: RindeSpace.s5),
                RindeButtonRow(
                  primary: RindeButton(
                    label: t('Apagar'),
                    variant: RindeButtonVariant.dark,
                    onPressed: () => Navigator.of(sheet).pop(true),
                  ),
                  secondary: RindeButton(
                    label: t('Cancelar'),
                    variant: RindeButtonVariant.outline,
                    onPressed: () => Navigator.of(sheet).pop(false),
                  ),
                  leading: true,
                  even: true,
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final text = ref.watch(consentTextProvider);
    final state = ref.watch(dataConsentProvider);
    // Sin un texto que ofrecer solo se puede apagar.
    final enabled = !state.busy && !state.conflict && (state.on || text != null);
    return Padding(
      padding: const EdgeInsets.only(bottom: RindeSpace.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(
                children: [
                  RindeIcon(RindeIcons.chartPie, color: p.ink.withValues(alpha: 0.7)),
                  const SizedBox(width: RindeSpace.s3),
                  Expanded(
                    child: Text(
                      t('Ayúdanos a mejorar Rinde'),
                      style: RindeType.control.copyWith(color: p.ink),
                    ),
                  ),
                  const SizedBox(width: RindeSpace.s2),
                  // Sin haberlo leído no se sabe si está encendido: verlo apagado sería mentir.
                  if (state.ready)
                    Switch(
                      value: state.on,
                      activeTrackColor: p.brandSolid,
                      onChanged: enabled ? (on) => unawaited(_toggle(on, text)) : null,
                    ),
                ],
              ),
            ),
          ),
          // El texto exacto a la vista: encender es aceptarlo.
          if (text != null) ...[
            SheetNote('${text.body[0].toUpperCase()}${text.body.substring(1)}'),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConsentDetailsLink(text: text),
            ),
          ],
          if (state.conflict) ...[
            const SizedBox(height: RindeSpace.s2),
            RindeBanner(
              tone: RindeBannerTone.info,
              message: t('En otro teléfono se encendió después. ¿Lo apagamos también?'),
              action: Wrap(
                spacing: RindeSpace.s2,
                runSpacing: RindeSpace.s2,
                children: [
                  RindeButton(
                    label: t('Apagarlo también'),
                    size: RindeButtonSize.sm,
                    expand: false,
                    onPressed: () => unawaited(_consent.turnOff()),
                  ),
                  RindeButton(
                    label: t('Dejarlo encendido'),
                    variant: RindeButtonVariant.outline,
                    size: RindeButtonSize.sm,
                    expand: false,
                    onPressed: () => unawaited(_consent.keepOn()),
                  ),
                ],
              ),
            ),
          ] else if (state.withdrawal != null && !state.busy) ...[
            const SizedBox(height: RindeSpace.s2),
            RindeBanner(
              tone: RindeBannerTone.info,
              message: t('Desactivado en este teléfono; falta confirmarlo con Rinde'),
              action: RindeTextLink(
                button: true,
                label: t('Reintentar'),
                onPressed: () => unawaited(_consent.refresh()),
              ),
            ),
          ] else if (state.readError case final error?) ...[
            const SizedBox(height: RindeSpace.s2),
            RindeBanner(
              tone: RindeBannerTone.info,
              message: moneyErrorText(error, t),
              action: RindeTextLink(
                button: true,
                label: t('Reintentar'),
                onPressed: () => unawaited(_consent.refresh()),
              ),
            ),
          ] else if (_error case final error?) ...[
            const SizedBox(height: RindeSpace.s2),
            RindeBanner(message: error),
          ],
        ],
      ),
    );
  }
}
