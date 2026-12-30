import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_checkbox.dart';
import '../../domain/data_consent_text.dart';
import 'account_sheet.dart';

/// La casilla «Ayúdanos a mejorar Rinde» (E0-17): la misma en el registro, en la confirmación del primer
/// ingreso y en la bienvenida (P10B, B04-3). Opcional y sin validador: nunca impide seguir. Quien la pone
/// lee el texto de `consentTextProvider` y, si es null, no la muestra.
class DataConsentField extends StatefulWidget {
  const DataConsentField({super.key, required this.text, required this.onChanged, this.initialValue = false});

  final ConsentText text;
  final ValueChanged<bool> onChanged;

  /// Sin marcar, salvo al volver a mostrar lo que la persona ya había marcado.
  final bool initialValue;

  @override
  State<DataConsentField> createState() => _DataConsentFieldState();
}

class _DataConsentFieldState extends State<DataConsentField> {
  late final _more = TapGestureRecognizer()..onTap = () => showConsentDetails(context, widget.text);

  @override
  void dispose() {
    _more.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.text;
    final p = context.palette;
    final link = p.brightness == Brightness.dark ? RindeBrand.violetLight : p.brand;
    return RindeCheckboxField(
      initialValue: widget.initialValue,
      onChanged: widget.onChanged,
      semanticLabel: '${text.title}: ${text.body}',
      label: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '${text.title}: ${text.body} '),
            TextSpan(
              text: text.more,
              style: TextStyle(color: link, decoration: TextDecoration.underline, decorationColor: link),
              recognizer: _more,
            ),
          ],
        ),
        // Como la de los términos: el enlace queda más fácil de tocar.
        style: const TextStyle(height: 1.6),
      ),
    );
  }
}

/// «Ver qué incluye»: el texto completo del permiso.
Future<void> showConsentDetails(BuildContext context, ConsentText text) => showAccountSheet<void>(
  context,
  title: text.title,
  child: Builder(
    builder: (context) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: RindeSpace.s3,
      children: [
        for (final paragraph in text.details)
          Text(paragraph, style: RindeType.body.copyWith(color: context.palette.ink)),
      ],
    ),
  ),
);

/// El enlace suelto de «Ver qué incluye», para Cuenta.
class ConsentDetailsLink extends StatelessWidget {
  const ConsentDetailsLink({super.key, required this.text});
  final ConsentText text;

  @override
  Widget build(BuildContext context) =>
      RindeTextLink(button: true, label: text.more, onPressed: () => showConsentDetails(context, text));
}
