import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_date_box.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../account/application/account_providers.dart' show whatsappLinkProvider;
import '../../../account/data/account_models.dart' show WhatsappAccess;
import '../../../auth/application/session_controller.dart';
import '../../../movements/presentation/record/movement_form.dart' show ChoiceChipButton;
import '../../data/money_models.dart';

/// Con cuántos días de anticipación se puede avisar (REMINDER_DAY_OPTIONS de la web).
const _dayOptions = {0: 'El mismo día', 1: '1 día antes', 3: '3 días antes', 7: '7 días antes'};

/// Por dónde avisar (REMINDER_CHANNEL_OPTIONS de la web). La notificación es gratis para todos;
/// WhatsApp y Ambos son Premium.
const _channelOptions = {'push': 'Notificación', 'whatsapp': 'WhatsApp', 'both': 'Ambos'};

/// Un pago nuevo nace con «1 día antes» y por notificación, como en la web y en el servidor.
const Reminder newPaymentReminder = (daysBefore: [1], time: null, channel: 'push');

/// reminderSummary de la web: «Te avisamos 1 día antes, a tu hora de avisos, por notificación.».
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

/// «Avisarme» de los pagos fijos (ReminderBlock.jsx): cuántos días antes, a qué hora y por dónde. Sin
/// días, no hay aviso. WhatsApp y Ambos solo los elige quien es Premium (el bot aprobado y vinculado);
/// un aviso que ya venía por WhatsApp se ve elegido y se puede pasar a Notificación.
class ReminderBlock extends ConsumerWidget {
  const ReminderBlock({super.key, required this.value, required this.onChanged, this.weekly = false});
  final Reminder value;

  /// Pago de cada semana: «7 días antes» caería en el cobro anterior y no se ofrece (si ya venía
  /// marcado, desde la web u otro cliente, se ve para poder quitarlo).
  final bool weekly;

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
    // null mientras no se sabe (o sin conexión): no se advierte nada y WhatsApp no se puede elegir.
    final link = ref.watch(whatsappLinkProvider(ref.watch(accountProvider))).value;
    // Premium = el bot de WhatsApp disponible, aprobado y vinculado (todavía no hay cobro). Es lo mismo que
    // exige el servidor para mandar por WhatsApp; si no, manda por notificación.
    final premium = link != null && link.available && link.access == WhatsappAccess.approved && link.linked;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: RindeSpace.s2),
      child: Text(text, style: RindeType.label.copyWith(color: p.inkLabel)),
    );
    Widget channelChip(String channel, String text) {
      final open = channel == 'push' || premium;
      return ChoiceChipButton(
        pill: true,
        leading: open ? null : RindeIcons.crown,
        label: open ? t(text) : '${t(text)} · ${t('Premium')}',
        semanticsLabel: open ? null : '${t(text)}, ${t('Premium')}',
        selected: value.channel == channel,
        onTap: open ? () => _set((daysBefore: value.daysBefore, time: value.time, channel: channel)) : null,
      );
    }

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
                if (!weekly || day != 7 || value.daysBefore.contains(day))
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
            const SizedBox(height: RindeSpace.s4),
            // TEXTO NUEVO: la web dice «¿Por dónde?».
            label(t('¿Por dónde te aviso?')),
            Wrap(
              spacing: RindeSpace.s2,
              runSpacing: RindeSpace.s2,
              children: [
                for (final MapEntry(key: channel, value: text) in _channelOptions.entries)
                  channelChip(channel, text),
              ],
            ),
            if (link != null && !premium) ...[
              const SizedBox(height: RindeSpace.s3),
              // Sin Premium el servidor lo manda por notificación (vinculado o no, aprobado o no).
              if (value.channel != 'push')
                // TEXTO NUEVO.
                Text(
                  t('Los avisos por WhatsApp son Premium: mientras tanto te llega por notificación.'),
                  style: RindeType.small.copyWith(color: p.caution),
                )
              else
                // TEXTO NUEVO.
                Text(
                  t('Los avisos por WhatsApp son Premium.'),
                  style: RindeType.small.copyWith(color: p.inkMuted),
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
