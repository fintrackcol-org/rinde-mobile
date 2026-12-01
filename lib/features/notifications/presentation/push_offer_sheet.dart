import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_sheet.dart';
import '../../account/data/account_models.dart';
import '../../account/presentation/widgets/reminders_sheet.dart' show formatReminderTime, reminderList;

/// La invitación de Rinde antes de la pregunta del sistema (guía de Android: pedir el permiso con
/// contexto). true: «Sí, avísame»; false: «Ahora no»; null: la cerraron sin elegir.
Future<bool?> showPushOffer(BuildContext context) =>
    showRindeSheet<bool>(context: context, builder: (_) => const _PushOffer());

/// Ya aceptó: con qué horas quedó y la invitación a anotar lo de hoy.
Future<void> showPushConfirmed(BuildContext context, List<String> times) => showRindeSheet<void>(
  context: context,
  builder: (_) => _PushConfirmed(times: times),
);

class _PushOffer extends ConsumerWidget {
  const _PushOffer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final [first, second] = [for (final time in kDefaultReminderTimes) formatReminderTime(context, time)];
    return _SheetBody(
      icon: RindeIcons.bell,
      // TEXTO NUEVO (los cuatro de la invitación).
      title: t('¿Te aviso para que no se te olvide anotar?'),
      body: t(
        'A casi todos se nos va la plata sin darnos cuenta. Rinde te escribe dos veces al día, a las {first} y a las {second}. Nada de publicidad.',
        {'first': first, 'second': second},
      ),
      note: t('Cambias las horas cuando quieras en Yo › Avisos y recordatorios.'),
      primary: t('Sí, avísame'),
      onPrimary: () => Navigator.of(context).pop(true),
      secondary: t('Ahora no'),
      onSecondary: () => Navigator.of(context).pop(false),
    );
  }
}

class _PushConfirmed extends ConsumerWidget {
  const _PushConfirmed({required this.times});
  final List<String> times;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final list = reminderList([for (final time in times) formatReminderTime(context, time)], t);
    return _SheetBody(
      icon: RindeIcons.check,
      // TEXTO NUEVO (los cuatro de la confirmación).
      title: t('¡Trato hecho! 🤝'),
      body: t('Te escribo todos los días a las {list}. ¿Anotamos lo de hoy?', {'list': list}),
      primary: t('Anotar ahora'),
      onPrimary: () {
        Navigator.of(context).pop();
        GoRouter.of(context).push(Routes.recordExpense);
      },
      secondary: t('Después'),
      onSecondary: () => Navigator.of(context).pop(),
    );
  }
}

class _SheetBody extends StatelessWidget {
  const _SheetBody({
    required this.icon,
    required this.title,
    required this.body,
    this.note,
    required this.primary,
    required this.onPrimary,
    required this.secondary,
    required this.onSecondary,
  });

  final RindeIcons icon;
  final String title;
  final String body;
  final String? note;
  final String primary;
  final VoidCallback onPrimary;
  final String secondary;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(RindeSpace.s6, RindeSpace.s6, RindeSpace.s6, RindeSpace.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: p.brandSoft, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: RindeIcon(icon, size: 26, color: p.brand),
            ),
          ),
          const SizedBox(height: RindeSpace.s4),
          Semantics(
            header: true,
            child: Text(title, style: RindeType.title.copyWith(color: p.ink)),
          ),
          const SizedBox(height: RindeSpace.s3),
          Text(body, style: RindeType.body.copyWith(color: p.inkMuted)),
          if (note case final note?) ...[
            const SizedBox(height: RindeSpace.s3),
            Text(note, style: RindeType.small.copyWith(color: p.inkMuted)),
          ],
          const SizedBox(height: RindeSpace.s6),
          RindeButton(label: primary, onPressed: onPrimary),
          const SizedBox(height: RindeSpace.s3),
          RindeButton(label: secondary, variant: RindeButtonVariant.outline, onPressed: onSecondary),
        ],
      ),
    );
  }
}
