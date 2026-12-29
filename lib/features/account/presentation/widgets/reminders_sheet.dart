import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_sheet.dart';
import '../../../auth/application/session_controller.dart';
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../../notifications/application/push_controller.dart';
import '../../../notifications/data/push_messaging.dart';
import '../../application/account_providers.dart';
import '../../application/account_writer.dart';
import '../../data/account_models.dart';
import 'account_sheet.dart';

/// NotificationSettings.jsx: «Recordatorios diarios» (hasta 5 horas al día; llegan como aviso push a cada
/// celular y navegador de la cuenta) y «Pago de tarjetas». «Notificaciones en este dispositivo» no va: el
/// permiso se pide con la invitación del Inicio o, si dijo «Ahora no», al activar aquí un recordatorio.
class RemindersSheet extends ConsumerStatefulWidget {
  const RemindersSheet({super.key});

  @override
  ConsumerState<RemindersSheet> createState() => _RemindersSheetState();
}

class _RemindersSheetState extends ConsumerState<RemindersSheet> {
  bool _saving = false;

  /// Lo que devolvió el último guardado, mientras la lista se vuelve a pedir.
  ReminderSettings? _saved;

  /// Las horas que se están editando; null: las guardadas.
  List<String>? _times;
  String? _error;
  String? _notice;

  static List<String> _shown(List<String> saved) => saved.isEmpty ? [kSuggestedReminderTimes.first] : saved;

  Future<void> _save(Future<ReminderSettings> Function() send, {bool times = false}) async {
    final t = ref.read(trProvider);
    setState(() {
      _saving = true;
      _error = null;
      _notice = null;
    });
    try {
      final saved = await send();
      if (!mounted) return;
      setState(() {
        _saved = saved;
        if (times) {
          _times = null;
          _notice = saved.times.isEmpty
              ? t('Recordatorio desactivado.')
              : _doneText([for (final time in saved.times) formatReminderTime(context, time)], t);
        }
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = moneyErrorText(e, t));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveTimes(List<String> times) async {
    await _save(() => ref.read(accountWriterProvider).saveReminderTimes(times), times: true);
    if (!mounted || times.isEmpty || _error != null) return;
    // Si nunca se preguntó en este teléfono, ahora sí: sin permiso el recordatorio no llegaría.
    await ref.read(pushControllerProvider).askFromSettings();
    if (mounted) ref.invalidate(pushAllowedProvider);
  }

  /// Lo que se está editando aún no está guardado: el «Listo…» de antes ya no es lo que se ve.
  void _edit(List<String> times) => setState(() {
    _times = times;
    _notice = null;
  });

  void _toggleCards(bool on) => _save(() => ref.read(accountWriterProvider).setCardReminders(on));

  Future<void> _pick(List<String> times, int index) async {
    final [h, m] = times[index].split(':').map(int.parse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: h, minute: m),
    );
    if (picked == null || !mounted) return;
    String two(int n) => '$n'.padLeft(2, '0');
    _edit([...times]..[index] = '${two(picked.hour)}:${two(picked.minute)}');
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final settings = ref.watch(reminderSettingsProvider(ref.watch(accountProvider)));
    final saved = settings.isLoading ? _saved ?? settings.value : settings.value;
    final timezone = reminderTimezone(ref.watch(appRegionProvider));

    if (settings.hasError && !settings.isLoading) {
      return RindeBanner(
        message: moneyErrorText(settings.error!, t),
        action: RindeButton(
          label: t('Reintentar'),
          variant: RindeButtonVariant.outline,
          size: RindeButtonSize.sm,
          expand: false,
          onPressed: () => ref.invalidate(reminderSettingsProvider),
        ),
      );
    }
    if (saved == null) return SheetNote(t('Cargando…'));

    final times = _times ?? _shown(saved.times);
    final cleaned = normalizeTimes(times);
    final reminderOn = saved.times.isNotEmpty;
    final unchanged = _sameList(saved.times, cleaned) && saved.timezone == timezone;

    final blocked = reminderOn && ref.watch(pushAllowedProvider).value == false;

    return RindeSheetGuard(
      busy: _saving,
      dirty: () => _times != null && !_sameList(saved.times, cleaned),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('Recordatorios diarios'), style: RindeType.bodyMedium.copyWith(color: p.ink)),
          const SizedBox(height: RindeSpace.s2),
          SheetNote('${t('Hasta')} $kMaxDailyReminders ${t('avisos al día para que registres tus gastos.')}'),
          const SizedBox(height: RindeSpace.s3),
          for (final (i, time) in times.indexed)
            Padding(
              // Por posición y hora: quitar una no deja el estado de la de al lado.
              key: ValueKey('reminder-$i-$time'),
              padding: const EdgeInsets.only(bottom: RindeSpace.s2),
              child: Row(
                children: [
                  Expanded(
                    child: _TimeField(
                      label: '${t('Hora del recordatorio')} ${i + 1}',
                      value: formatReminderTime(context, time),
                      onTap: _saving ? null : () => _pick(times, i),
                    ),
                  ),
                  if (times.length > 1)
                    IconButton(
                      onPressed: _saving ? null : () => _edit([...times]..removeAt(i)),
                      tooltip: t('Quitar el recordatorio {v1}', {'v1': i + 1}),
                      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                      icon: RindeIcon(RindeIcons.x, size: 20, color: p.inkMuted),
                    ),
                ],
              ),
            ),
          if (times.length < kMaxDailyReminders)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: RindeButton(
                label: t('Agregar otro recordatorio'),
                variant: RindeButtonVariant.outline,
                size: RindeButtonSize.sm,
                expand: false,
                leading: RindeIcon(RindeIcons.plus, size: 16, color: p.ink),
                onPressed: _saving ? null : () => _edit([...times, nextReminderSuggestion(times)]),
              ),
            ),
          if (cleaned.length < times.length) ...[
            const SizedBox(height: RindeSpace.s2),
            SheetNote(t('Hay horas repetidas; se guardará una sola vez.')),
          ],
          const SizedBox(height: RindeSpace.s2),
          SheetNote('${t('Zona horaria:')} ${_zoneName(ref.watch(appRegionProvider))}'),
          const SizedBox(height: RindeSpace.s3),
          Wrap(
            spacing: RindeSpace.s3,
            runSpacing: RindeSpace.s2,
            children: [
              RindeButton(
                label: reminderOn ? t('Guardar cambios') : t('Activar recordatorios'),
                size: RindeButtonSize.sm,
                expand: false,
                loading: _saving,
                onPressed: _saving || (unchanged && reminderOn) ? null : () => _saveTimes(cleaned),
              ),
              if (reminderOn)
                RindeButton(
                  label: t('Desactivar recordatorios'),
                  variant: RindeButtonVariant.outline,
                  size: RindeButtonSize.sm,
                  expand: false,
                  onPressed: _saving ? null : () => _saveTimes(const []),
                ),
            ],
          ),
          // Con los avisos del celular apagados no va a llegar: no se dice «Listo».
          if (_notice case final notice? when !blocked) ...[
            const SizedBox(height: RindeSpace.s3),
            RindeBanner(message: notice, tone: RindeBannerTone.success),
          ],
          if (blocked) ...[
            const SizedBox(height: RindeSpace.s3),
            // TEXTO NUEVO: la web dice «este dispositivo»; en la app se activan en los ajustes del teléfono.
            RindeBanner(
              tone: RindeBannerTone.info,
              message: t(
                'Tienes un recordatorio programado, pero los avisos de Rinde están apagados en este celular. Actívalos en los ajustes del teléfono para que te lleguen.',
              ),
              action: RindeTextLink(
                button: true,
                label: t('Activar avisos'),
                onPressed: () => ref.read(pushControllerProvider).turnOn(),
              ),
            ),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: RindeSpace.s3),
            RindeBanner(message: error),
          ],
          const SizedBox(height: RindeSpace.s6),
          Text(t('Pago de tarjetas'), style: RindeType.bodyMedium.copyWith(color: p.ink)),
          const SizedBox(height: RindeSpace.s2),
          MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  // TEXTO NUEVO: el mismo interruptor apaga el aviso de vencimiento del plástico.
                  child: SheetNote(
                    t('Te avisamos 3 días antes del pago y 2 meses antes de que venza cada tarjeta.'),
                  ),
                ),
                const SizedBox(width: RindeSpace.s4),
                Switch(
                  value: saved.cardReminders,
                  activeTrackColor: p.brandSolid,
                  onChanged: _saving ? null : _toggleCards,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Países de la app con varias horas: se dice también la ciudad con la que se manda el recordatorio.
const _severalZones = {'US', 'CA', 'MX', 'BR', 'AU', 'ID'};

/// «Colombia» o «Estados Unidos (New York)», en vez de «America/Bogota».
String _zoneName(Region region) {
  final country = findCountry(region.country) ?? findCountry(kDefaultRegion.country)!;
  final name = country.name(region.language);
  if (!_severalZones.contains(country.code)) return name;
  return '$name (${country.timeZone.split('/').last.replaceAll('_', ' ')})';
}

bool _sameList(List<String> a, List<String> b) =>
    a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);

/// «20:00» → «8:00 p. m.» con el formato del idioma de la app (o «20:00» si el teléfono usa 24 horas).
String formatReminderTime(BuildContext context, String time) {
  final [h, m] = time.split(':').map(int.parse).toList();
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: h, minute: m),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

/// «8:00 a. m., 1:00 p. m. y 8:00 p. m.» (Intl.ListFormat de la web).
String reminderList(List<String> shown, Tr t) => shown.length == 1
    ? shown.first
    : '${shown.sublist(0, shown.length - 1).join(', ')} ${t('y')} ${shown.last}';

/// «Listo: te recordaremos todos los días a las 8:00 a. m. y 8:00 p. m.».
String _doneText(List<String> shown, Tr t) {
  final list = reminderList(shown, t);
  return t('Listo: te recordaremos todos los días a las {list}{v2}', {
    'list': list,
    'v2': list.endsWith('.') ? '' : '.',
  });
}

/// Una hora del recordatorio: se toca y abre el reloj del sistema.
class _TimeField extends StatelessWidget {
  const _TimeField({required this.label, required this.value, required this.onTap});
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      container: true,
      excludeSemantics: true,
      label: '$label: $value',
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: RindeRadius.brXl,
        child: Container(
          constraints: const BoxConstraints(minHeight: RindeSize.tapTarget),
          padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4),
          decoration: BoxDecoration(
            border: Border.all(color: p.line),
            borderRadius: RindeRadius.brXl,
          ),
          child: Row(
            children: [
              RindeIcon(RindeIcons.clock, size: 18, color: p.inkMuted),
              const SizedBox(width: RindeSpace.s3),
              Expanded(
                child: Text(value, style: RindeType.body.copyWith(color: p.ink)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
