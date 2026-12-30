import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app.dart' show themeModeProvider;
import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/region/region.dart';
import '../../../core/region/region_provider.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_row_group.dart';
import '../../../design/widgets/rinde_segmented.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_repository.dart';
import '../../home/application/home_providers.dart' show tourRequestedProvider;
import '../../rin_home/presentation/rin_mute_tile.dart';
import '../../shell/presentation/rinde_tab_scaffold.dart';
import '../application/account_providers.dart';
import '../application/account_writer.dart';
import '../application/data_consent_controller.dart';
import '../domain/data_consent_text.dart';
import 'widgets/account_sheet.dart';
import 'widgets/categories_sheet.dart';
import 'widgets/data_consent_tile.dart';
import 'widgets/delete_account_sheet.dart';
import 'widgets/profile_sheet.dart';
import 'widgets/region_sheets.dart';
import 'widgets/reminders_sheet.dart';
import 'widgets/whatsapp_sheet.dart';

/// Nombre para mostrar (getDisplayName de la web): el primer nombre, o la parte del correo antes de
/// la @ con mayúscula inicial.
String displayName(String? name, String email) {
  final fromName = name?.trim().split(RegExp(r'\s+')).first ?? '';
  if (fromName.isNotEmpty) return fromName;
  final first = email
      .split('@')
      .first
      .split(RegExp(r'[._\-+\d]+'))
      .firstWhere((p) => p.isNotEmpty, orElse: () => '');
  return first.isEmpty ? '' : first[0].toUpperCase() + first.substring(1).toLowerCase();
}

/// Nombre guardado de quien está dentro: el del perfil (el servidor) cuando ya llegó; si no, el del
/// ingreso. Vigila el perfil.
String? accountName(WidgetRef ref) {
  final account = ref.watch(accountProvider);
  final profile = ref.watch(profileProvider(account));
  return profile.hasValue ? profile.value!.name : account?.user.name;
}

/// `/app/cuenta`, pestaña «Yo» (MobileAccount de Account.jsx, lienzo «Tu cuenta»): quién eres, lo que
/// más se cambia a la vista (WhatsApp con su estado y el tema) y lo demás en hojas. Cerrar sesión pide
/// confirmación porque lo anotado sin conexión se queda en el celular.
///
/// No se portan: instalar la app (PWA) ni «Pagos con Apple Pay» (atajo de iOS). Los recordatorios
/// diarios van en «Avisos y recordatorios»; el permiso de notificaciones se pide con la invitación del
/// Inicio o al activar un recordatorio.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key, this.openWhatsapp = false});

  /// Llega desde «O conecta WhatsApp…» del Inicio: abre la hoja de WhatsApp al entrar.
  final bool openWhatsapp;

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  Future<void> _sheet(String title, Widget child) =>
      showAccountSheet<void>(context, title: title, child: child);

  @override
  void initState() {
    super.initState();
    if (widget.openWhatsapp) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _whatsapp(ref.read(trProvider));
      });
    }
  }

  Future<void> _whatsapp(Tr t) async {
    await _sheet(t('Anotar por WhatsApp'), const WhatsappSheet());
    // Como la web al cerrar la hoja: vuelve a leer si quedó conectado.
    if (mounted) ref.read(accountWriterProvider).reloadWhatsapp();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final region = ref.watch(appRegionProvider);
    final demo = account?.demo ?? false;
    final email = account?.user.email ?? '';
    final name = displayName(accountName(ref), email);
    final whatsapp = ref.watch(whatsappLinkProvider(account));
    final linked = whatsapp.value?.linked ?? false;
    final country = findCountry(region.country);
    final language = kLanguages.where((l) => l.code == region.language).firstOrNull;

    return RindeTabScaffold(
      current: RindeTab.account,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          RindeSpace.s4,
          RindeSpace.s6,
          RindeSpace.s4,
          RindeTabScaffold.bottomInset(context),
        ),
        children: [
          // El h1 sr-only de la web. Con alto: un nodo vacío (SizedBox.shrink) se cae del árbol del lector.
          Semantics(header: true, label: t('Tu cuenta'), child: const SizedBox(height: 1)),
          _ProfileHeader(
            name: name.isEmpty ? t('Tu cuenta') : name,
            email: email,
            edit: t('Editar'),
            onTap: () => _sheet(t('Tu perfil'), const ProfileSheet()),
          ),
          const SizedBox(height: RindeSpace.s6),
          // Por para qué sirve (YO-1): cómo anotas, cómo se ve la app y ayuda. Exportar vive en Movimientos.
          RindeRowGroup(
            label: t('Cómo anotas y te avisamos'),
            children: [
              // Siempre, como MobileAccount de la web: `available` solo cambia lo que trae la hoja.
              RindeLinkRow(
                icon: RindeIcons.messageCircle,
                label: t('Anotar por WhatsApp'),
                end: whatsapp.hasValue
                    ? _StatusChip(linked: linked, label: linked ? t('Conectado') : t('Conectar'))
                    : null,
                onTap: () => _whatsapp(t),
              ),
              RindeLinkRow(
                icon: RindeIcons.bell,
                label: t('Avisos y recordatorios'),
                onTap: () => _sheet(t('Avisos y recordatorios'), const RemindersSheet()),
              ),
              RindeLinkRow(
                icon: RindeIcons.tags,
                label: t('Mis categorías'),
                onTap: () => _sheet(t('Mis categorías'), const CategoriesSheet()),
              ),
            ],
          ),
          const SizedBox(height: RindeSpace.s6),
          RindeRowGroup(
            label: t('Preferencias'),
            children: [
              _AppearanceRow(
                label: t('Apariencia'),
                options: {
                  ThemeMode.light: t('Claro'),
                  ThemeMode.dark: t('Oscuro'),
                  ThemeMode.system: t('Auto'),
                },
                value: ref.watch(themeModeProvider),
                // La demostración no deja su tema en el dispositivo.
                onChanged: (mode) => demo
                    ? ref.read(themeModeProvider.notifier).set(mode)
                    : ref.read(themeModeProvider.notifier).choose(mode),
              ),
              RindeLinkRow(
                icon: RindeIcons.globe,
                label: t('País'),
                end: Text(
                  '${country?.name(region.language) ?? region.country} · ${region.currency}',
                  // Completo: con la letra agrandada baja de línea en vez de cortarse («Colombia · C…»).
                  textAlign: TextAlign.end,
                  style: RindeType.small.copyWith(color: p.inkMuted),
                ),
                onTap: () => _sheet(t('Tu país'), const CountrySheet()),
              ),
              RindeLinkRow(
                icon: RindeIcons.languages,
                label: t('Idioma'),
                end: Text(
                  language?.name ?? '',
                  overflow: TextOverflow.ellipsis,
                  style: RindeType.small.copyWith(color: p.inkMuted),
                ),
                onTap: () => _sheet(t('Idioma'), const LanguageSheet()),
              ),
              const RinMuteTile(),
              // Sin texto aprobado no se ofrece, pero quien ya lo dio siempre lo puede apagar.
              if (ref.watch(consentTextProvider) != null ||
                  ref.watch(dataConsentProvider.select((s) => s.granted || s.withdrawal != null)))
                const DataConsentTile(),
            ],
          ),
          const SizedBox(height: RindeSpace.s6),
          RindeRowGroup(
            label: t('Seguridad'),
            children: [
              RindeLinkRow(
                icon: RindeIcons.keyRound,
                label: t('Cambiar contraseña'),
                onTap: () => _sheet(t('Cambiar contraseña'), PasswordSheet(email: email, demo: demo)),
              ),
            ],
          ),
          const SizedBox(height: RindeSpace.s6),
          RindeRowGroup(
            label: t('Ayuda'),
            children: [
              RindeLinkRow(
                icon: RindeIcons.graduationCap,
                label: t('Ver el tutorial otra vez'),
                onTap: () {
                  ref.read(tourRequestedProvider.notifier).request();
                  context.go(Routes.app);
                },
              ),
              RindeLinkRow(
                icon: RindeIcons.userPlus,
                label: t('Invitar amigos'),
                onTap: () => context.push(Routes.invite),
              ),
              RindeLinkRow(
                icon: RindeIcons.crown,
                label: t('Planes'),
                onTap: () => context.push(Routes.plans),
              ),
              RindeLinkRow(
                icon: RindeIcons.lightbulb,
                label: t('Lo que viene'),
                onTap: () => context.push(Routes.roadmap),
              ),
            ],
          ),
          const SizedBox(height: RindeSpace.s6),
          RindeButton(
            label: t('Cerrar sesión'),
            pill: true,
            variant: RindeButtonVariant.dark,
            leading: const RindeIcon(RindeIcons.logOut, size: 18, color: RindeBrand.white),
            onPressed: () => _sheet(t('¿Cerrar sesión?'), const SignOutSheet()),
          ),
          const SizedBox(height: RindeSpace.s1),
          Center(
            child: RindeTextLink(
              button: true,
              label: t('Eliminar cuenta'),
              color: p.negative,
              style: RindeType.label,
              onPressed: () => _sheet(t('¿Eliminar tu cuenta?'), const DeleteAccountSheet()),
            ),
          ),
          Text(
            t('Rinde · USCO · INNOVASOFT IX'),
            textAlign: TextAlign.center,
            style: RindeType.caption.copyWith(color: p.inkMuted),
          ),
        ],
      ),
    );
  }
}

/// Quién eres: inicial, nombre y correo; tocarlo abre «Tu perfil».
class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.name, required this.email, required this.edit, required this.onTap});
  final String name;
  final String email;
  final String edit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      label: '$name, $email. $edit',
      // excludeSemantics quita también el toque del InkWell: va aquí para TalkBack.
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: RindeRadius.brX2,
        child: Row(
          children: [
            ProfileInitial(name: name, email: email),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RindeType.title.copyWith(fontSize: 20, color: p.ink),
                  ),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RindeType.small.copyWith(color: p.inkMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: RindeSpace.s2),
            Text(
              edit,
              style: RindeType.label.copyWith(color: p.brand, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// Círculo con la inicial (getInitial de la web): orquídea en Yo; [soft], violeta claro con la letra
/// violeta, como la tarjeta de perfil (ProfileCard.jsx).
class ProfileInitial extends StatelessWidget {
  const ProfileInitial({super.key, required this.name, required this.email, this.soft = false});
  final String name;
  final String email;
  final bool soft;

  @override
  Widget build(BuildContext context) {
    final source = name.isNotEmpty ? name : (email.isNotEmpty ? email : '?');
    final p = context.palette;
    return ExcludeSemantics(
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: soft ? p.brandSoft : RindeBrand.orchid, shape: BoxShape.circle),
        child: Text(
          source.characters.first.toUpperCase(),
          style: RindeType.headline.copyWith(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: soft ? p.brand : RindeBrand.obsidian,
          ),
        ),
      ),
    );
  }
}

/// Apariencia: el tema se cambia aquí mismo. Si no cabe al lado (pantalla angosta o letra grande), el
/// selector baja debajo del nombre.
class _AppearanceRow extends StatelessWidget {
  const _AppearanceRow({
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final Map<ThemeMode, String> options;
  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  static const _selectorWidth = 188.0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final title = Row(
      children: [
        RindeIcon(RindeIcons.palette, color: p.ink.withValues(alpha: 0.7)),
        const SizedBox(width: RindeSpace.s3),
        Expanded(
          child: Text(label, style: RindeType.control.copyWith(color: p.ink)),
        ),
      ],
    );
    final selector = RindeSegmented<ThemeMode>(
      semanticLabel: label,
      options: options,
      value: value,
      onChanged: onChanged,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Lo que necesita la etiqueta (ícono, espacio y unas 9 letras) a la escala de letra actual.
        final inline =
            constraints.maxWidth >= _selectorWidth + 32 + MediaQuery.textScalerOf(context).scale(110);
        if (inline) {
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Row(
              children: [
                Expanded(child: title),
                const SizedBox(width: RindeSpace.s2),
                SizedBox(width: _selectorWidth, child: selector),
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: RindeSpace.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              const SizedBox(height: RindeSpace.s3),
              selector,
            ],
          ),
        );
      },
    );
  }
}

/// «Conectado» con su punto verde, o «Conectar».
class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.linked, required this.label});
  final bool linked;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: RindeSpace.s1),
      decoration: BoxDecoration(
        color: linked ? RindeBrand.success.withValues(alpha: 0.15) : p.wash,
        borderRadius: BorderRadius.circular(RindeRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (linked) ...[
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: RindeBrand.success, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: RindeType.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: linked ? p.positive : p.ink.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// «¿Cerrar sesión?» con su explicación, «Cancelar» y «Cerrar sesión».
class SignOutSheet extends ConsumerStatefulWidget {
  const SignOutSheet({super.key});

  @override
  ConsumerState<SignOutSheet> createState() => _SignOutSheetState();
}

class _SignOutSheetState extends ConsumerState<SignOutSheet> {
  bool _leaving = false;

  Future<void> _signOut() async {
    // Avisar al servidor puede tardar unos segundos si está dormido; la salida en el teléfono es segura.
    setState(() => _leaving = true);
    await ref.read(sessionControllerProvider.notifier).signOut();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final cancel = RindeButton(
      label: t('Cancelar'),
      variant: RindeButtonVariant.outline,
      onPressed: _leaving ? null : () => Navigator.of(context).pop(),
    );
    // Negro, como el botón de la pantalla Yo (Account.jsx, variant="dark").
    final leave = RindeButton(
      label: t('Cerrar sesión'),
      variant: RindeButtonVariant.dark,
      loading: _leaving,
      loadingLabel: t('Cerrando sesión…'),
      onPressed: _signOut,
    );
    return PopScope(
      canPop: !_leaving,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('Lo que anotaste sin conexión se queda en este celular y se sube cuando vuelvas a entrar.'),
            style: RindeType.control.copyWith(
              color: p.ink.withValues(alpha: 0.7),
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: RindeSpace.s5),
          // Mitad y mitad como la web; si «Cerrar sesión» no cabe en una línea, uno debajo del otro.
          RindeButtonRow(primary: leave, secondary: cancel, leading: true, even: true),
        ],
      ),
    );
  }
}

/// «Cambiar contraseña» (YO-2): el enlace de «¿Olvidaste tu contraseña?» al correo de la sesión, sin
/// cerrarla. Sirve también a quien entró con Google, cuya contraseña es aleatoria. Usa el mismo límite de
/// envíos; no pide la actual porque el servidor solo tiene recuperar.
class PasswordSheet extends ConsumerStatefulWidget {
  const PasswordSheet({super.key, required this.email, this.demo = false});

  final String email;

  /// La demostración no tiene cuenta en el servidor: solo avisa.
  final bool demo;

  @override
  ConsumerState<PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends ConsumerState<PasswordSheet> {
  bool _sending = false;

  /// Clave en español o mensaje del servidor; se traduce al mostrarlo.
  String? _error;

  Future<void> _send() async {
    const failed = 'No pudimos enviar el enlace. Inténtalo de nuevo.';
    setState(() => (_sending = true, _error = null));
    try {
      if (!widget.demo) await ref.read(authRepositoryProvider).forgotPassword(widget.email);
      if (!mounted) return;
      final t = ref.read(trProvider);
      showRindeNotice(context, t('Te enviamos un enlace a {email}', {'email': widget.email}));
      Navigator.of(context).pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => (_sending = false, _error = e.messageFor(fallback: failed)));
    } on Object {
      if (mounted) setState(() => (_sending = false, _error = failed));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return PopScope(
      canPop: !_sending,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('Te enviaremos un enlace a {email} para crear una contraseña nueva.', {'email': widget.email}),
            style: RindeType.body.copyWith(color: p.inkMuted),
          ),
          if (_error case final error?) ...[
            const SizedBox(height: RindeSpace.s4),
            RindeBanner(message: t(error)),
          ],
          const SizedBox(height: RindeSpace.s5),
          RindeButton(
            label: t('Enviar enlace'),
            loadingLabel: t('Enviando…'),
            loading: _sending,
            onPressed: _send,
          ),
        ],
      ),
    );
  }
}
