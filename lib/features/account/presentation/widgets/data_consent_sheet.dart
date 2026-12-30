import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_sheet.dart';
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../application/data_consent_controller.dart';
import '../../data/data_consent_store.dart';
import '../../domain/data_consent_text.dart';
import 'account_sheet.dart';
import 'data_consent_field.dart';

/// La hoja del primer ingreso después de registrarse con la casilla marcada (E0-15 §5.2): que el correo
/// coincida no prueba que la haya marcado esta persona, así que la vuelve a ver antes de subir nada.
Future<void> showDataConsentConfirm(BuildContext context, RegisteredConsent saved) => showAccountSheet<void>(
  context,
  title: ProviderScope.containerOf(context).read(trProvider)('Antes de seguir, confirma tu elección'),
  child: DataConsentConfirm(saved: saved),
);

class DataConsentConfirm extends ConsumerStatefulWidget {
  const DataConsentConfirm({super.key, required this.saved});
  final RegisteredConsent saved;

  @override
  ConsumerState<DataConsentConfirm> createState() => _DataConsentConfirmState();
}

class _DataConsentConfirmState extends ConsumerState<DataConsentConfirm> {
  /// El texto que se muestra es el que se manda, aunque cambie el idioma con la hoja abierta.
  late final ConsentText? _text = ref.read(consentTextProvider);

  /// Otro texto u otro idioma: sale sin marcar, la persona elige otra vez.
  late bool _checked = _text?.version == widget.saved.version && _text?.locale == widget.saved.locale;
  bool _sending = false;
  String? _error;

  Future<void> _continue() async {
    final text = _text;
    if (_checked && text != null) {
      setState(() => (_sending = true, _error = null));
      try {
        await ref.read(dataConsentProvider.notifier).confirmRegistered(text);
      } catch (e) {
        if (mounted) setState(() => (_sending = false, _error = moneyErrorText(e, ref.read(trProvider))));
        return;
      }
    }
    if (mounted && (ModalRoute.of(context)?.isActive ?? false)) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final text = _text;
    if (text == null) return const SizedBox.shrink();
    return RindeSheetGuard(
      busy: _sending,
      dirty: () => false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetNote(t('Es opcional. Rinde funciona igual si no la marcas.')),
          const SizedBox(height: RindeSpace.s2),
          IgnorePointer(
            ignoring: _sending,
            child: DataConsentField(
              text: text,
              initialValue: _checked,
              onChanged: (v) => setState(() => _checked = v),
            ),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: RindeSpace.s3),
            RindeBanner(message: error),
          ],
          const SizedBox(height: RindeSpace.s5),
          RindeButton(
            label: t('Continuar'),
            loadingLabel: t('Guardando…'),
            loading: _sending,
            onPressed: _sending ? null : _continue,
          ),
        ],
      ),
    );
  }
}
