import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/i18n/tr.dart';

/// Textos del permiso «Ayúdanos a mejorar Rinde» (E0-14 §4.1 a §4.3). TODO lo legal se cambia aquí.
///
/// No pasan por `t()`: el permiso vale para el texto exacto de un idioma, no para su traducción. Un idioma
/// sin texto aprobado no ofrece el permiso.
class ConsentText {
  const ConsentText({
    required this.version,
    required this.locale,
    required this.title,
    required this.body,
    required this.more,
    required this.details,
    required this.offTitle,
    required this.offBody,
  });

  /// La de `textos_autorizacion` en el servidor (hasta 10 caracteres). Vacía: sin aprobar, todo oculto.
  final String version;
  final String locale;

  /// La casilla dice «[title]: [body]»; en Cuenta, el interruptor lleva [title] y [body] va debajo.
  final String title;
  final String body;

  /// El enlace que abre [details].
  final String more;
  final List<String> details;

  /// La pregunta antes de apagarlo en Cuenta.
  final String offTitle;
  final String offBody;

  ConsentText withVersion(String value) => ConsentText(
    version: value,
    locale: locale,
    title: title,
    body: body,
    more: more,
    details: details,
    offTitle: offTitle,
    offBody: offBody,
  );
}

/// BORRADOR: lo revisa el abogado. Al aprobarse se copian aquí el texto final y su [ConsentText.version], la
/// misma que se publique en el servidor; con eso aparece en el registro, en la confirmación y en Cuenta.
const consentTexts = <String, ConsentText>{
  'es': ConsentText(
    version: '',
    locale: 'es',
    title: 'Ayúdanos a mejorar Rinde',
    body:
        'mide cómo uso la app (nunca montos, textos ni emociones) y usa mis datos, sin nombre ni correo, para '
        'mejorar las lecciones. Opcional; lo apago en Cuenta.',
    more: 'Ver qué incluye',
    details: [
      'Si marcas «Ayúdanos a mejorar Rinde»:',
      'Medimos cómo usas la app con Firebase Analytics (Google): solo qué pantallas abres y qué botones tocas. '
          'Nunca enviamos montos, textos, cómo te sentiste con tus gastos, tu grupo Kakeibo ni tus respuestas '
          'de la bienvenida.',
      'Guardamos cada día una foto de tus señales de uso para entrenar y probar cómo elegimos las lecciones, '
          'sin tu nombre ni tu correo. Incluye lo que ya anotaste.',
      'Es opcional. Si no la marcas, Rinde funciona igual y sigues recibiendo tus lecciones.',
      'Puedes apagarla cuando quieras en Cuenta. Al día siguiente borramos tu historial de uso y te sacamos '
          'de esas pruebas.',
    ],
    offTitle: '¿Apagar «Ayúdanos a mejorar Rinde»?',
    offBody:
        'Dejamos de medir cómo usas la app y, a más tardar al día siguiente, borramos tu historial de uso y tus '
        'datos de las pruebas para mejorar las lecciones. Tu cuenta, tus movimientos y tus lecciones siguen '
        'igual. Puedes volver a encenderlo cuando quieras.',
  ),
};

/// Para apagarlo siempre hay texto, aunque el idioma no tenga uno aprobado: retirar siempre se puede.
ConsentText offTextFor(String language) => consentTexts[language] ?? consentTexts['es']!;

/// El texto que se ofrece hoy en el idioma que se ve; null: el permiso no se muestra.
/// Fuera de producción, `CONSENT_TEST_VERSION` lo muestra con esa versión de prueba.
final consentTextProvider = Provider<ConsentText?>((ref) {
  final text = consentTexts[ref.watch(displayLanguageProvider)];
  if (text == null || text.version.isNotEmpty) return text;
  final config = ref.watch(appConfigProvider);
  final test = config.environment == 'production' ? '' : config.consentTestVersion.trim();
  return test.isEmpty ? null : text.withVersion(test);
});
