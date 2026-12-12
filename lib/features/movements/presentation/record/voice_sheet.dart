import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_sheet.dart';
import '../../../../design/widgets/rinde_spinner.dart';
import '../../../home/application/home_providers.dart' show clockProvider;
import '../../application/voice_capture.dart';
import '../../data/voice_repository.dart';
import '../../domain/movement.dart';
import '../../domain/spoken_entry.dart';
import '../list/movement_dates.dart';
import 'movement_form.dart' show BigAmountWarning, ChoiceChipButton, needsBigConfirm;

/// Lo dictado, listo para el formulario. `date` solo si se dijo una fecha. [save]: se tocó «Guardar
/// gasto» en la hoja y el formulario lo guarda de una vez.
typedef VoiceDraft = ({MovementType type, double? amount, String description, String? date, bool save});

/// Dictar en Anotar (VoiceEntryPanel.jsx): escucha, se detiene sola y muestra lo entendido. Con monto y
/// descripción ofrece guardar de una vez y, aparte, «Editar antes de guardar»; si falta algo, con
/// «Completar» lo pasa al formulario. [type]: el tipo elegido a mano o en `?tipo=` (null: ninguno).
/// [canSave] false (de viaje): siempre al formulario. [categoryChosen]: el formulario ya tiene
/// categoría y se guarda con ella. [date]: la del formulario, que se usa si no se dice otra (se muestra
/// siempre, para que nadie guarde en «hoy» lo de ayer sin verlo). null si se cierra o se prefiere escribir.
Future<VoiceDraft?> showVoiceSheet(
  BuildContext context, {
  MovementType? type,
  bool canSave = true,
  bool categoryChosen = false,
  String? date,
}) => showRindeSheet<VoiceDraft>(
  context: context,
  builder: (_) => VoiceSheet(type: type, canSave: canSave, categoryChosen: categoryChosen, date: date),
);

enum _Stage { listening, transcribing, result, problem }

/// Qué decir en cada error del dictado y si tiene sentido volver a intentar (PROBLEMS de la web).
enum _Problem {
  denied(
    RindeIcons.micOff,
    'Rinde no puede usar el micrófono',
    // TEXTO NUEVO: la web habla de los ajustes del navegador.
    'Permítelo en los ajustes del teléfono, en los permisos de Rinde, y vuelve a intentarlo.',
  ),
  offline(
    RindeIcons.wifiOff,
    'Dictar necesita internet',
    'Escribiendo sí funciona sin conexión: se guarda en tu dispositivo y se sincroniza después.',
    retry: false,
  ),
  noSpeech(
    RindeIcons.mic,
    'No te escuchamos',
    'Acércate al micrófono y di el movimiento, por ejemplo “almuerzo 15 mil”.',
  ),
  busy(
    RindeIcons.mic,
    'El dictado está muy ocupado',
    'Se usó mucho en poco tiempo. Espera un momento o escribe el movimiento.',
  ),
  unavailable(RindeIcons.micOff, 'No se pudo usar el dictado', 'Intenta de nuevo o escribe el movimiento.');

  const _Problem(this.icon, this.title, this.text, {this.retry = true});
  final RindeIcons icon;
  final String title;
  final String text;
  final bool retry;
}

/// Como recorder.js: tras hablar, 1,5 s de silencio terminan la grabación; nunca más de 14 s.
const _speechLevel = 0.12;
const _quietTicks = 15; // el volumen llega cada 100 ms
const _maxRecording = Duration(seconds: 14);

/// Cuándo termina sola la grabación. Un nivel fijo no sirve en un celular: el ruido del cuarto, voces
/// lejanas y la ganancia automática lo superan y la grabación seguía hasta los 14 s. Por eso se compara
/// con lo que sonó en esta grabación: hubo voz si algo se sostuvo 10 dB sobre el fondo, y hay silencio
/// cuando el volumen vuelve a quedar cerca del fondo.
///
/// shortcut: solo mira el volumen, así que si las voces de fondo callan medio segundo o más antes de
/// hablar, el fondo queda bajo y en ese cuarto se vuelve al tope de 14 s (como antes); distinguirlo de
/// una voz baja pediría analizar el audio, no solo su volumen.
@visibleForTesting
class SilenceDetector {
  static const _rise = 0.25; // 10 dB: el volumen va de 0 a 1 en 40 dB
  static const _span = 5; // medio segundo
  static const _voicePairs = 3; // una risa o un roce de 0,2 s no es alguien dictando

  final _heard = <double>[];
  double _floor = 1;
  double _voice = 0;
  double? _smooth;
  int _quiet = 0;

  /// Suma un volumen (de 0 a 1, cada 100 ms); true cuando ya hay que terminar.
  bool add(double level) {
    _heard.add(level);
    final n = _heard.length;
    // Voz: lo más fuerte que duró dos volúmenes seguidos; un golpe suelto no cuenta.
    if (n >= 2) _voice = math.max(_voice, math.min(level, _heard[n - 2]));
    // Fondo: lo más bajo que se sostuvo medio segundo. Ni el arranque del micrófono (llega en 0), ni una
    // pausa breve de las voces de fondo, ni los huecos entre palabras lo bajan; un silencio de verdad, sí.
    if (n >= _span) _floor = math.min(_floor, _heard.sublist(n - _span).reduce(math.max));
    final loud = math.max(_speechLevel, _floor + _rise);
    var pairs = 0;
    for (var i = 1; i < n; i++) {
      if (math.min(_heard[i], _heard[i - 1]) >= loud) pairs++;
    }
    // Suavizado: los huecos entre palabras no cuentan como silencio.
    final s = _smooth = _smooth == null ? level : _smooth! * 0.6 + level * 0.4;
    // Silencio: nada 10 dB sobre el fondo y, suavizado, más cerca del fondo que de la voz. Así una frase
    // en voz baja con una palabra más fuerte no se corta.
    final quiet = level < loud && s < math.max(_speechLevel, math.min((_floor + _voice) / 2, loud));
    _quiet = pairs >= _voicePairs && quiet ? _quiet + 1 : 0;
    return _quiet >= _quietTicks;
  }
}

class VoiceSheet extends ConsumerStatefulWidget {
  const VoiceSheet({super.key, this.type, this.canSave = true, this.categoryChosen = false, this.date});

  final MovementType? type;
  final bool canSave;
  final bool categoryChosen;
  final String? date;

  @override
  ConsumerState<VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends ConsumerState<VoiceSheet> {
  // La grabadora vive lo que viva la hoja (Riverpod cierra esta suscripción al cerrarla): con un
  // ref.read suelto, autoDispose la apagaba antes de empezar a grabar.
  late final VoiceCapture _capture = ref.listenManual(voiceCaptureProvider, (_, _) {}).read();
  _Stage _stage = _Stage.listening;
  _Problem? _problem;
  String _transcript = '';
  double _level = 0;
  StreamSubscription<double>? _levels;
  Timer? _limit;
  bool _recording = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _release() {
    _limit?.cancel();
    unawaited(_levels?.cancel());
    _levels = null;
  }

  Future<void> _start() async {
    setState(() {
      _stage = _Stage.listening;
      _problem = null;
      _level = 0;
    });
    try {
      if (!await _capture.permission()) return _fail(_Problem.denied);
      final levels = await _capture.start();
      if (!mounted) return unawaited(_capture.cancel());
      _recording = true;
      final silence = SilenceDetector();
      _levels = levels.listen((level) {
        if (silence.add(level)) unawaited(_stop());
        if (mounted && _stage == _Stage.listening) setState(() => _level = level);
      });
      _limit = Timer(_maxRecording, _stop);
    } catch (e) {
      debugPrint('Dictado: no se pudo grabar: $e');
      _fail(_Problem.unavailable);
    }
  }

  Future<void> _stop() async {
    if (!_recording) return;
    _recording = false;
    _release();
    setState(() => _stage = _Stage.transcribing);
    try {
      final audio = await _capture.stop();
      if (audio == null) return _fail(_Problem.noSpeech);
      final text = (await ref.read(voiceRepositoryProvider).transcribe(audio.$1, audio.$2)).trim();
      if (!mounted) return;
      if (text.isEmpty) return _fail(_Problem.noSpeech);
      setState(() {
        _transcript = text;
        _stage = _Stage.result;
      });
    } on ApiException catch (e) {
      _fail(switch (e.code) {
        ApiCodes.rateLimited => _Problem.busy,
        ApiCodes.network => _Problem.offline,
        _ => _Problem.unavailable,
      });
    } catch (e) {
      debugPrint('Dictado: no se pudo entender: $e');
      _fail(_Problem.unavailable);
    }
  }

  void _cancel() {
    _recording = false;
    _release();
    unawaited(_capture.cancel());
    Navigator.of(context).pop();
  }

  void _fail(_Problem problem) {
    if (!mounted) return;
    setState(() {
      _stage = _Stage.problem;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(RindeSpace.s6, RindeSpace.s8, RindeSpace.s6, RindeSpace.s6),
      child: switch (_stage) {
        _Stage.listening => _Listening(level: _level, onStop: _stop, onCancel: _cancel),
        _Stage.transcribing => Semantics(
          liveRegion: true,
          child: Column(
            children: [
              const SizedBox(height: RindeSpace.s6),
              RindeSpinner(size: 40, color: context.palette.brand),
              const SizedBox(height: RindeSpace.s5),
              Text(t('Entendiendo lo que dijiste…'), style: RindeType.title, textAlign: TextAlign.center),
              const SizedBox(height: RindeSpace.s6),
            ],
          ),
        ),
        _Stage.result => _Result(
          key: ValueKey(_transcript),
          transcript: _transcript,
          type: widget.type,
          canSave: widget.canSave,
          categoryChosen: widget.categoryChosen,
          date: widget.date,
          onRetry: _start,
        ),
        _Stage.problem => _ProblemView(problem: _problem!, onRetry: _start),
      },
    );
  }
}

/// Mientras escucha: la onda sigue el volumen de la voz.
class _Listening extends ConsumerWidget {
  const _Listening({required this.level, required this.onStop, required this.onCancel});
  final double level;
  final VoidCallback onStop;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return Column(
      children: [
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(color: p.brand, shape: BoxShape.circle),
          child: const Center(child: RindeIcon(RindeIcons.mic, size: 32, color: RindeBrand.white)),
        ),
        const SizedBox(height: RindeSpace.s5),
        _Wave(level: level),
        const SizedBox(height: RindeSpace.s4),
        Semantics(
          liveRegion: true,
          label: t('Escuchando'),
          child: Text(
            t('Habla ahora…'),
            style: RindeType.headline.copyWith(color: p.inkMuted),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: RindeSpace.s1),
        Text(
          t('Se detiene sola cuando dejas de hablar.'),
          style: RindeType.small.copyWith(color: p.inkMuted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: RindeSpace.s6),
        RindeButtonRow(
          leading: true,
          primary: RindeButton(label: t('Listo'), onPressed: onStop),
          secondary: RindeButton(
            label: t('Cancelar'),
            variant: RindeButtonVariant.outline,
            expand: false,
            onPressed: onCancel,
          ),
        ),
        const SizedBox(height: RindeSpace.s4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            RindeIcon(RindeIcons.lock, size: 14, color: p.inkMuted),
            Flexible(
              child: Text(
                t('Tu voz se convierte en texto y no se guarda.'),
                style: RindeType.caption.copyWith(color: p.inkMuted),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Las barras del centro suben más que las de los bordes.
const _waveShape = [0.45, 0.7, 0.9, 1.0, 0.9, 0.7, 0.45];

class _Wave extends StatelessWidget {
  const _Wave({required this.level});
  final double level;

  @override
  Widget build(BuildContext context) {
    final color = context.palette.brand;
    // Con movimiento reducido la onda queda quieta: no sigue el volumen.
    final reduce = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: 24,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 4,
          children: [
            for (final weight in _waveShape)
              AnimatedContainer(
                duration: reduce ? Duration.zero : const Duration(milliseconds: 75),
                width: 4,
                height: 24 * ((reduce ? 0.2 : level) * 2.2 * weight).clamp(0.15, 1.0),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lo que se entendió. Si se dijo una cantidad («2 almuerzos de 12 mil»), se elige el monto.
class _Result extends ConsumerStatefulWidget {
  const _Result({
    super.key,
    required this.transcript,
    required this.type,
    required this.canSave,
    required this.categoryChosen,
    required this.date,
    required this.onRetry,
  });
  final String transcript;
  final MovementType? type;
  final bool canSave;
  final bool categoryChosen;
  final String? date;
  final VoidCallback onRetry;

  @override
  ConsumerState<_Result> createState() => _ResultState();
}

class _ResultState extends ConsumerState<_Result> {
  late final SpokenEntry _read = parseSpokenEntry(
    widget.transcript,
    now: ref.read(clockProvider)(),
    smallMeansThousands: ref.read(appRegionProvider).currency == 'COP',
    receivedLabel: ref.read(trProvider)('Pago recibido'),
  );
  late final bool _mustChoose = _read.options.length > 1;
  late double? _amount = _mustChoose ? null : _read.amount;
  // Lo dicho manda («me pagaron» es ingreso aunque se eligiera gasto); sin palabras de ingreso, el
  // ingreso elegido se respeta («freelance 200 mil» desde «Anotar ingreso» no se vuelve gasto).
  late final MovementType _type = widget.type == MovementType.income ? MovementType.income : _read.type;

  /// Sin monto o sin descripción no se guarda directo: se completa en el formulario (como la web).
  late final bool _direct = widget.canSave && _read.amount != null && _read.description.isNotEmpty;

  /// El monto grande que espera el segundo toque (BigAmountWarning).
  double? _askBig;

  void _leave({required bool save}) => Navigator.of(context).pop<VoiceDraft>((
    type: _type,
    amount: _amount,
    description: _read.description,
    date: _read.dateSaid ? _read.date : null,
    save: save,
  ));

  void _save() {
    final amount = _amount!;
    if (needsBigConfirm(amount) && _askBig != amount) return setState(() => _askBig = amount);
    _leave(save: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final format = formatFor(region);
    final income = _type == MovementType.income;
    final confirming = _amount != null && _askBig == _amount;
    final tone = income ? p.positive : p.negative;
    // La dicha o, si no se dijo, la del formulario: con la que se va a guardar.
    final date = _read.dateSaid ? _read.date : widget.date;
    final day = date == null ? null : relativeDayInline(date, ref.read(clockProvider)(), region, t);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            '“${widget.transcript}”',
            style: RindeType.small.copyWith(color: p.inkMuted),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: RindeSpace.s4),
        Semantics(
          liveRegion: true,
          container: true,
          child: Container(
            padding: const EdgeInsets.all(RindeSpace.s4),
            decoration: BoxDecoration(
              color: p.surfaceMuted,
              borderRadius: BorderRadius.circular(RindeRadius.x2),
              border: Border.all(color: p.brand.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: RindeSpace.s1),
                      decoration: BoxDecoration(
                        color: tone.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(RindeRadius.pill),
                      ),
                      child: Text(
                        t(income ? 'Ingreso' : 'Gasto'),
                        style: RindeType.caption.w(FontWeight.w500).copyWith(color: tone),
                      ),
                    ),
                    const SizedBox(width: RindeSpace.s3),
                    Expanded(
                      child: Text(
                        _amount != null
                            ? format.money(_amount!)
                            : t(_mustChoose ? 'Elige abajo' : '¿Cuánto?'),
                        textAlign: TextAlign.end,
                        style: RindeType.display.tabular.copyWith(
                          color: _amount != null ? p.ink : p.inkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: RindeSpace.s2),
                Text.rich(
                  TextSpan(
                    children: [
                      _read.description.isEmpty
                          ? TextSpan(
                              text: t('Sin descripción'),
                              style: TextStyle(color: p.inkMuted),
                            )
                          : TextSpan(text: _read.description),
                      if (day != null) TextSpan(text: ' · $day'),
                    ],
                  ),
                  style: RindeType.body.copyWith(color: p.ink),
                ),
                // Con categoría elegida (un chip o `?categoria=`) se guarda con ella: no la elige la IA.
                if (!widget.categoryChosen) ...[
                  const SizedBox(height: RindeSpace.s1),
                  Row(
                    spacing: 6,
                    children: [
                      RindeIcon(RindeIcons.sparkles, size: 14, color: p.brand),
                      Flexible(
                        child: Text(
                          t('La IA elige la categoría al guardar.'),
                          style: RindeType.caption.copyWith(color: p.inkMuted),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_mustChoose) ...[
          const SizedBox(height: RindeSpace.s4),
          Text(
            t('Dijiste más de un número. ¿Cuánto fue?'),
            style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.7)),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: RindeSpace.s2),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: RindeSpace.s2,
            runSpacing: RindeSpace.s2,
            children: [
              for (final (i, value) in _read.options.indexed)
                ChoiceChipButton(
                  pill: true,
                  label: i == 0
                      ? format.money(value)
                      : '${format.money(value)} · ${(value / _read.options.first).round()} × '
                            '${format.money(_read.options.first)}',
                  selected: _amount == value,
                  onTap: () => setState(() => _amount = value),
                ),
            ],
          ),
        ],
        if (_read.amount == null) ...[
          const SizedBox(height: RindeSpace.s3),
          Text(
            t('No escuchamos el monto: repítelo o escríbelo en el formulario.'),
            style: RindeType.small.copyWith(color: p.inkMuted),
            textAlign: TextAlign.center,
          ),
        ],
        if (confirming) ...[
          const SizedBox(height: RindeSpace.s4),
          BigAmountWarning(
            question: '${t('¿Seguro que son')} ${format.money(_amount!)}?',
            detail: t(
              'Es un monto muy alto: revisa que no sobre un cero. Si está bien, toca de nuevo para guardar.',
            ),
          ),
        ],
        const SizedBox(height: RindeSpace.s6),
        RindeButtonRow(
          leading: true,
          // Con dos montos, primero se elige uno.
          primary: _direct
              ? RindeButton(
                  label: confirming ? t('Sí, guardar') : t(income ? 'Guardar ingreso' : 'Guardar gasto'),
                  onPressed: _amount == null ? null : _save,
                )
              : RindeButton(
                  label: t('Completar'),
                  onPressed: _mustChoose && _amount == null ? null : () => _leave(save: false),
                ),
          secondary: RindeButton(
            label: t('Repetir'),
            variant: RindeButtonVariant.outline,
            expand: false,
            leading: RindeIcon(RindeIcons.rotateCcw, size: 18, color: p.ink),
            onPressed: widget.onRetry,
          ),
        ),
        if (_direct) ...[
          const SizedBox(height: RindeSpace.s2),
          RindeButton(
            label: t('Editar antes de guardar'),
            variant: RindeButtonVariant.ghost,
            onPressed: () => _leave(save: false),
          ),
        ],
      ],
    );
  }
}

/// Algo impidió dictar: qué pasó y la salida (intentar de nuevo o escribir).
class _ProblemView extends ConsumerWidget {
  const _ProblemView({required this.problem, required this.onRetry});
  final _Problem problem;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final write = RindeButton(
      label: t('Escribir en vez de hablar'),
      variant: problem.retry ? RindeButtonVariant.outline : RindeButtonVariant.primary,
      leading: RindeIcon(RindeIcons.keyboard, size: 18, color: problem.retry ? p.ink : RindeBrand.white),
      onPressed: () => Navigator.of(context).pop(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(color: p.ink.withValues(alpha: 0.05), shape: BoxShape.circle),
            child: Center(child: RindeIcon(problem.icon, size: 32, color: p.ink.withValues(alpha: 0.7))),
          ),
        ),
        const SizedBox(height: RindeSpace.s5),
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            t(problem.title),
            style: RindeType.title.copyWith(color: p.ink),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: RindeSpace.s2),
        Text(
          t(problem.text),
          style: RindeType.small.copyWith(color: p.inkMuted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: RindeSpace.s6),
        if (problem.retry) ...[
          RindeButton(
            label: t('Intentar de nuevo'),
            leading: const RindeIcon(RindeIcons.mic, size: 18, color: RindeBrand.white),
            onPressed: onRetry,
          ),
          const SizedBox(height: RindeSpace.s3),
        ],
        write,
      ],
    );
  }
}
