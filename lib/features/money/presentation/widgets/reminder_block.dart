import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_date_box.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../account/application/account_providers.dart' show whatsappLinkProvider;
import '../../../auth/application/session_controller.dart';
import '../../../movements/presentation/record/movement_form.dart' show ChoiceChipButton;
import '../../data/money_models.dart';

/// Con cuántos días de anticipación se puede avisar (REMINDER_DAY_OPTIONS de la web).
const _dayOptions = {0: 'El mismo día', 1: '1 día antes', 3: '3 días antes', 7: '7 días antes'};

/// Un pago nuevo nace con «1 día antes», como en la web; en la app, por WhatsApp (decisión de David:
/// la app aún no tiene notificaciones).
const Reminder newPaymentReminder = (daysBefore: [1], time: null, channel: 'whatsapp');

/// reminderSummary de la web: «Te avisamos 1 día antes, a tu hora de avisos, por WhatsApp.».
String reminderSummary(Reminder r, Tr t) {
  if (r.daysBefore.isEmpty) return t('No te avisaremos.');
  final days = [
    for (final d in [...r.daysBefore]..sort((a, b) => b - a)) t(_dayOptions[d]!).toLowerCase(),
  ];
  final when = days.length == 1
      ? days.first
      : '${days.sublist(0, days.length - 1).join(', ')} ${t('y')} ${days.last}';
  final by = switch (r.channel) {
    'push' => t('por notificación'),
    'both' => t('por notificación y WhatsApp'),
    _ => t('por WhatsApp'),
  };
  return t('Te avisamos {when}, {v2}, {by}.', {
    'when': when,
    // TEXTO NUEVO: la web arma estas dos partes sin traducir.
    'v2': r.time == null ? t('a tu hora de avisos') : t('a las {time}', {'time': r.time}),
    'by': by,
  });
}

/// «Avisarme» de los pagos fijos (ReminderBlock.jsx): cuántos días antes y a qué hora. El canal no se
/// elige: los nuevos van por WhatsApp y uno que venga de la web conserva el suyo. Sin días, no hay aviso.
class ReminderBlock extends ConsumerWidget {
  const ReminderBlock({super.key, required this.value, required this.onChanged});
  final Reminder value;

  /// null: apagado (mientras se guarda).
  final ValueChanged<Reminder>? onChanged;

  void _set(Reminder next) => onChanged?.call(next);

  Future<void> _pickTime(BuildContext context) async {
    final [h, m] = (value.time ?? '08:00').split(':').map(int.parse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: h, minute: m),
    );
    if (picked == null) return;
    String two(int n) => '$n'.padLeft(2, '0');
    _set((
      daysBefore: value.daysBefore,
      time: '${two(picked.hour)}:${two(picked.minute)}',
      channel: value.channel,
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final active = value.daysBefore.isNotEmpty;
    // null mientras no se sabe (o sin conexión): no se advierte nada.
    final linked = ref.watch(whatsappLinkProvider(ref.watch(accountProvider))).value?.linked;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: RindeSpace.s2),
      child: Text(text, style: RindeType.label.copyWith(color: p.inkLabel)),
    );
    return Container(
      padding: const EdgeInsets.all(RindeSpace.s4),
      decoration: BoxDecoration(
        border: Border.all(color: p.line),
        borderRadius: RindeRadius.brX2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label(t('Avisarme')),
          Wrap(
            spacing: RindeSpace.s2,
            runSpacing: RindeSpace.s2,
            children: [
              for (final MapEntry(key: day, value: text) in _dayOptions.entries)
                ChoiceChipButton(
                  pill: true,
                  label: t(text),
                  selected: value.daysBefore.contains(day),
                  onTap: () => _set((
                    daysBefore: value.daysBefore.contains(day)
                        ? [...value.daysBefore.where((d) => d != day)]
                        : ([...value.daysBefore, day]..sort()),
                    time: value.time,
                    channel: value.channel,
                  )),
                ),
            ],
          ),
          if (active) ...[
            const SizedBox(height: RindeSpace.s4),
            label(t('¿A qué hora?')),
            Wrap(
              spacing: RindeSpace.s2,
              runSpacing: RindeSpace.s2,
              children: [
                ChoiceChipButton(
                  pill: true,
                  label: t('A mi hora de avisos'),
                  selected: value.time == null,
                  onTap: () => _set((daysBefore: value.daysBefore, time: null, channel: value.channel)),
                ),
                ChoiceChipButton(
                  pill: true,
                  label: t('Otra hora'),
                  selected: value.time != null,
                  onTap: () => value.time != null ? null : _pickTime(context),
                ),
              ],
            ),
            if (value.time case final time?) ...[
              const SizedBox(height: RindeSpace.s2),
              RindeDateBox(
                text: time,
                semanticLabel: t('Hora del aviso'),
                icon: RindeIcons.clock,
                onTap: onChanged == null ? null : () => _pickTime(context),
              ),
            ],
            if (value.channel != 'push' && linked == false) ...[
              const SizedBox(height: RindeSpace.s3),
              Text(
                // TEXTO NUEVO: la web dice que mientras tanto llega por notificación; la app no las tiene.
                t(
                  'Aún no has conectado WhatsApp: conéctalo en Yo › Anotar por WhatsApp para recibir este aviso.',
                ),
                style: RindeType.small.copyWith(color: p.caution),
              ),
            ],
          ],
          const SizedBox(height: RindeSpace.s3),
          Semantics(
            liveRegion: true,
            child: Text(reminderSummary(value, t), style: RindeType.small.copyWith(color: p.inkMuted)),
          ),
        ],
      ),
    );
  }
}
