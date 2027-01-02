import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_skeleton.dart';
import '../../auth/application/session_controller.dart';
import '../../home/presentation/widgets/home_tap.dart' show HomeSurface;
import '../../rin/rin.dart';
import '../../rin/rin_motion.dart' show RinPose;
import '../../shell/presentation/pushed_frame.dart';
import '../data/lessons_repository.dart';
import '../domain/lesson.dart';
import 'lesson_progress.dart';

/// `/app/lecciones/:id`: una lección de Rin, un texto por pantalla.
///
/// Parte 1 (B11-8a): la idea clave y la explicación. El ejercicio, la comprensión y la pantalla final llegan
/// en B11-8b, y los eventos se mandan desde B11-9: por eso aquí todavía no se manda `terminada`.
class LessonScreen extends ConsumerStatefulWidget {
  const LessonScreen({super.key, required this.id});

  /// `demo` abre la lección que traiga la demostración, solo en una sesión de demostración.
  final String id;

  @override
  ConsumerState<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends ConsumerState<LessonScreen> {
  /// Se pide una vez y se queda aquí hasta salir, aunque el Inicio vuelva a pedir la suya (B11-1 §4.1).
  Lesson? _lesson;
  int _step = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// Sin lección, con otra distinta o con una falla, va al Inicio sin mostrar un error (B11-1 §4). Con una
  /// cuenta real también, mientras el repositorio sea la demostración: sus cifras son inventadas.
  Future<void> _load() async {
    final lessons = ref.read(lessonsRepositoryProvider);
    Lesson? lesson;
    try {
      final session = (await ref.read(sessionControllerProvider.future)).session;
      if (!lessons.isDemo || (session?.demo ?? false)) lesson = await lessons.next();
    } on Object catch (_) {
      lesson = null;
    }
    if (!mounted) return;
    if (lesson != null && (lesson.id == widget.id || (lessons.isDemo && widget.id == 'demo'))) {
      setState(() => _lesson = lesson);
    } else {
      context.go(Routes.app);
    }
  }

  void _leave() => context.canPop() ? context.pop() : context.go(Routes.app);

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final lesson = _lesson;
    return PushedFrame(
      back: false,
      closeLabel: t('Cerrar'),
      title: lesson?.title,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s4, RindeSpace.s4, RindeSpace.s4),
        child: lesson == null
            ? Align(
                alignment: Alignment.topCenter,
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: t('Cargando…'),
                  child: const RindeSkeleton(width: double.infinity, height: 240, radius: RindeRadius.x3),
                ),
              )
            : _content(lesson, t),
      ),
    );
  }

  Widget _content(Lesson lesson, Tr t) {
    final texts = [lesson.concept, ...lesson.explanation];
    final last = _step == texts.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LessonProgress(step: _step, total: texts.length),
        const SizedBox(height: RindeSpace.s6),
        Expanded(
          child: SingleChildScrollView(
            child: _IdeaCard(lesson: lesson, text: texts[_step], isKeyIdea: _step == 0),
          ),
        ),
        const SizedBox(height: RindeSpace.s4),
        RindeButton(
          label: last ? t('Terminar lección') : t('Siguiente'),
          identifier: last ? 'leccion_terminar' : 'leccion_siguiente',
          onPressed: last ? _leave : () => setState(() => _step++),
        ),
      ],
    );
  }
}

/// Rin y un texto de la lección. La idea clave va más grande que la explicación.
class _IdeaCard extends StatelessWidget {
  const _IdeaCard({required this.lesson, required this.text, required this.isKeyIdea});

  final Lesson lesson;
  final String text;
  final bool isKeyIdea;

  @override
  Widget build(BuildContext context) => HomeSurface(
    radius: RindeRadius.brX3,
    padding: const EdgeInsets.all(RindeSpace.s6),
    child: Column(
      children: [
        _LessonRin(emotion: lesson.emotion, gesture: lesson.gesture),
        const SizedBox(height: RindeSpace.s5),
        Semantics(
          // Al avanzar, el lector lee el texto nuevo.
          liveRegion: true,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: (isKeyIdea ? RindeType.title : RindeType.body).copyWith(color: context.palette.ink),
          ),
        ),
      ],
    ),
  );
}

/// Rin hace el gesto de la lección una vez, al abrirla, y queda quieto (docs/RIN_EN_MOBILE.md, «Dentro de la
/// lección»).
class _LessonRin extends StatefulWidget {
  const _LessonRin({required this.emotion, required this.gesture});

  final RinEmotion emotion;
  final RinGesture? gesture;

  @override
  State<_LessonRin> createState() => _LessonRinState();
}

class _LessonRinState extends State<_LessonRin> {
  bool _moving = false;
  bool _started = false;
  Timer? _rest;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _rest?.cancel();
      _moving = false;
    }
    if (_started) return;
    _started = true;
    // null: sin gesto, o uno que la app todavía no tiene.
    final duration = widget.gesture?.duration;
    if (duration == null || MediaQuery.disableAnimationsOf(context)) return;
    _moving = true;
    _rest = Timer(duration + RinPose.transition, () => setState(() => _moving = false));
  }

  @override
  void dispose() {
    _rest?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      height: 96,
      child: Rin(
        compact: true,
        emotion: widget.emotion,
        gesture: _moving ? widget.gesture : null,
        animate: _moving,
      ),
    ),
  );
}
