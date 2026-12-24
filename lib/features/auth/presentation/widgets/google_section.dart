import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_feedback.dart' show RindeBanner;
import '../../../../design/widgets/rinde_spinner.dart';
import '../../application/session_controller.dart';
import 'auth_switch.dart';

/// Pide a Google la cuenta y devuelve su id_token; null si la persona cerró la ventana.
typedef GoogleCredential = Future<String?> Function();

bool _ready = false;

/// El token se pide para el cliente web (`serverClientId`): es la audiencia que acepta el servidor.
final googleCredentialProvider = Provider<GoogleCredential>((ref) {
  final config = ref.watch(appConfigProvider);
  return () async {
    final google = GoogleSignIn.instance;
    if (!_ready) {
      await google.initialize(
        serverClientId: config.googleServerClientId,
        clientId: config.googleIosClientId.isEmpty ? null : config.googleIosClientId,
      );
      _ready = true;
    }
    try {
      return (await google.authenticate()).authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      rethrow;
    }
  };
});

/// Separador + «Continuar con Google» (SocialAuth.jsx). Sin el cliente de Google configurado se ve
/// apagado con «Próximamente», como la web sin VITE_GOOGLE_CLIENT_ID. En iPhone no sale en la 1.0: Apple
/// pide ofrecer también «Iniciar sesión con Apple» (guía 4.8) y Rinde aún no lo tiene (PUB-9).
class GoogleSection extends ConsumerStatefulWidget {
  const GoogleSection({super.key, required this.mode});
  final AuthMode mode;

  @override
  ConsumerState<GoogleSection> createState() => _GoogleSectionState();
}

class _GoogleSectionState extends ConsumerState<GoogleSection> {
  bool _signingIn = false;
  String? _error;

  Future<void> _signIn() async {
    final t = ref.read(trProvider);
    setState(() {
      _signingIn = true;
      _error = null;
    });
    try {
      final credential = await ref.read(googleCredentialProvider)();
      if (credential == null) return;
      await ref.read(sessionControllerProvider.notifier).signInWithGoogle(credential);
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _error = t(
            e.messageFor(
              byCode: const {
                ApiCodes.googleNotConfigured: 'El inicio de sesión con Google no está disponible por ahora.',
              },
              fallback: 'No pudimos iniciar sesión con Google. Inténtalo de nuevo.',
            ),
          ),
        );
      }
    } on Object {
      if (mounted) setState(() => _error = t('No pudimos iniciar sesión con Google. Inténtalo de nuevo.'));
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.iOS) return const SizedBox.shrink();
    final t = ref.watch(trProvider);
    final available = ref.watch(appConfigProvider).hasGoogle;
    final muted = RindeBrand.white.withValues(alpha: 0.55);
    final line = Expanded(child: Container(height: 1, color: RindeBrand.white.withValues(alpha: 0.1)));
    final button = Container(
      constraints: const BoxConstraints(minHeight: RindeSize.buttonLg),
      padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s2),
      decoration: BoxDecoration(
        borderRadius: RindeRadius.brXl,
        border: Border.all(color: RindeBrand.white.withValues(alpha: 0.15)),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: RindeSpace.s2,
        runSpacing: RindeSpace.s1,
        children: [
          SvgPicture.asset('assets/brand/google-g.svg', width: 16, height: 16, excludeFromSemantics: true),
          Text(t('Continuar con Google'), style: RindeType.bodyMedium.copyWith(color: RindeBrand.white)),
          if (!available)
            DecoratedBox(
              decoration: BoxDecoration(
                color: RindeBrand.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(RindeRadius.pill),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s2, vertical: 2),
                child: Text(
                  t('Próximamente'),
                  style: RindeType.caption.copyWith(color: RindeBrand.white.withValues(alpha: 0.7)),
                ),
              ),
            ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            line,
            const SizedBox(width: RindeSpace.s4),
            // Ocupa lo que necesita (hasta el 70 % del ancho); con texto muy grande baja de línea.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.7),
              child: Text(
                (widget.mode == AuthMode.register ? t('O regístrate con Google') : t('O entra con Google'))
                    .toUpperCase(),
                textAlign: TextAlign.center,
                style: RindeType.caption.copyWith(color: muted, letterSpacing: 0.3),
              ),
            ),
            const SizedBox(width: RindeSpace.s4),
            line,
          ],
        ),
        const SizedBox(height: RindeSpace.s6),
        if (!available)
          Semantics(
            button: true,
            enabled: false,
            label: '${t('Continuar con Google')}. ${t('Próximamente')}',
            excludeSemantics: true,
            child: Opacity(opacity: 0.5, child: button),
          )
        else ...[
          Semantics(
            button: true,
            enabled: !_signingIn,
            label: t('Continuar con Google'),
            // excludeSemantics quita también el toque del InkWell: va aquí para TalkBack.
            onTap: _signingIn ? null : _signIn,
            excludeSemantics: true,
            child: Material(
              color: Colors.transparent,
              borderRadius: RindeRadius.brXl,
              child: InkWell(
                borderRadius: RindeRadius.brXl,
                onTap: _signingIn ? null : _signIn,
                child: button,
              ),
            ),
          ),
          if (_signingIn) ...[
            const SizedBox(height: RindeSpace.s3),
            Semantics(
              liveRegion: true,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  RindeSpinner(size: 16, color: RindeBrand.white.withValues(alpha: 0.65)),
                  const SizedBox(width: RindeSpace.s2),
                  Text(
                    t('Entrando con Google…'),
                    style: RindeType.small.copyWith(color: RindeBrand.white.withValues(alpha: 0.65)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: RindeSpace.s3),
          Text(
            '${widget.mode == AuthMode.register ? t('Solo si tu correo es de Google (Gmail). Si usas Outlook u otro correo, crea la cuenta con el formulario de arriba. ') : ''}'
            '${t('Al usar Google aceptas los')} ${t('términos de uso')} ${t('y la')} ${t('política de privacidad')}.',
            textAlign: TextAlign.center,
            style: RindeType.caption.copyWith(color: muted),
          ),
        ],
        if (_error case final error?) ...[const SizedBox(height: RindeSpace.s3), RindeBanner(message: error)],
      ],
    );
  }
}
