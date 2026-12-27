import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../account/application/account_writer.dart';
import '../../account/presentation/widgets/account_sheet.dart';
import '../../shell/presentation/rinde_tab_scaffold.dart';

/// «Guardar en mi cuenta»: la única pantalla del invitado para todo lo que necesita una cuenta (B04-10).
/// El paso de guardar es de B04-2 y B04-3.
class SaveAccountScreen extends ConsumerWidget {
  const SaveAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return RindeTabScaffold(
      current: RindeTab.account,
      child: Padding(
        padding: EdgeInsets.only(bottom: RindeTabScaffold.bottomInset(context)),
        child: RindeStateView(
          icon: RindeIcons.userRound,
          // TEXTO NUEVO
          title: t('Guardar en mi cuenta'),
          message: t(
            'Con una cuenta gratis puedes recuperar tu plan y tus movimientos si cambias de celular.',
          ),
          actions: [
            // `go` y no `push`: encima de una pantalla de la app, al entrar se quedaría viendo el login.
            RindeButton(label: t('Crear cuenta gratis'), onPressed: () => context.go(Routes.register)),
            RindeButton(
              label: t('Ya tengo cuenta'),
              variant: RindeButtonVariant.outline,
              onPressed: () => context.go(Routes.login),
            ),
            RindeTextLink(
              button: true,
              label: t('Borrar mis datos'),
              color: context.palette.negative,
              onPressed: () => unawaited(
                showAccountSheet<void>(
                  context,
                  title: t('¿Borrar tus datos?'),
                  child: const _ForgetGuestSheet(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ForgetGuestSheet extends ConsumerStatefulWidget {
  const _ForgetGuestSheet();

  @override
  ConsumerState<_ForgetGuestSheet> createState() => _ForgetGuestSheetState();
}

class _ForgetGuestSheetState extends ConsumerState<_ForgetGuestSheet> {
  bool _busy = false;
  bool _failed = false;

  Future<void> _forget() async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final router = GoRouter.of(context);
    if (await ref.read(accountWriterProvider).forgetGuest()) {
      // Como recién instalada; sin esto quedaría en el login, adonde va quien sale de una cuenta.
      return router.go(Routes.welcome);
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    return PopScope(
      canPop: !_busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetNote(t('Se borra de este celular todo lo que respondiste y anotaste. No se puede recuperar.')),
          if (_failed) ...[
            const SizedBox(height: RindeSpace.s3),
            RindeBanner(message: t('No pudimos borrar todo. Inténtalo de nuevo.')),
          ],
          const SizedBox(height: RindeSpace.s5),
          RindeButtonRow(
            primary: RindeButton(
              label: t('Borrar mis datos'),
              variant: RindeButtonVariant.danger,
              loading: _busy,
              onPressed: _forget,
            ),
            secondary: RindeButton(
              label: t('Cancelar'),
              variant: RindeButtonVariant.outline,
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
            ),
            leading: true,
            even: true,
          ),
        ],
      ),
    );
  }
}
