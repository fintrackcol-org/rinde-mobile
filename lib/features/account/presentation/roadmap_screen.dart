import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/network/api_exception.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_segmented.dart';
import '../../../design/widgets/rinde_spinner.dart';
import '../../auth/application/session_controller.dart';
import '../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../shell/presentation/pushed_frame.dart';
import '../application/ideas_writer.dart';
import '../data/ideas_repository.dart';
import 'widgets/account_sheet.dart';

enum _Tab { upcoming, done }

/// `/app/lo-que-viene` (Roadmap.jsx, FT-0026): lo que viene y lo que ya está disponible. Se vota por lo
/// que aún no está y se piden funciones nuevas, que el equipo revisa antes de publicar. El botón
/// «Administrar» y su panel (`/app/lo-que-viene/admin`) no se portan.
class RoadmapScreen extends ConsumerStatefulWidget {
  const RoadmapScreen({super.key});

  @override
  ConsumerState<RoadmapScreen> createState() => _RoadmapScreenState();
}

class _RoadmapScreenState extends ConsumerState<RoadmapScreen> {
  var _tab = _Tab.upcoming;
  String? _voting;
  String? _voteError;

  Future<void> _vote(Idea idea) async {
    final t = ref.read(trProvider);
    setState(() {
      _voting = idea.id;
      _voteError = null;
    });
    try {
      await ref.read(ideasWriterProvider).toggleVote(idea);
    } on Object catch (e) {
      if (mounted) setState(() => _voteError = moneyErrorText(e, t));
    } finally {
      if (mounted) setState(() => _voting = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final board = ref.watch(ideasProvider(ref.watch(accountProvider)));
    final data = board.value;
    final ideas = data == null ? const <Idea>[] : (_tab == _Tab.upcoming ? data.upcoming : data.done);

    return PushedFrame(
      title: t('Lo que viene'),
      fallback: Routes.account,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s1, RindeSpace.s4, RindeSpace.s6),
        children: [
          Text(t('Vota por lo que quieres primero.'), style: RindeType.body.copyWith(color: p.inkMuted)),
          const SizedBox(height: RindeSpace.s4),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RindeButton(
              label: t('Pedir una función'),
              size: RindeButtonSize.md,
              expand: false,
              leading: const RindeIcon(RindeIcons.plus, size: 16, color: RindeBrand.white),
              onPressed: () =>
                  showAccountSheet<void>(context, title: t('Pedir una función'), child: const IdeaSheet()),
            ),
          ),
          const SizedBox(height: RindeSpace.s6),
          RindeSegmented<_Tab>(
            semanticLabel: t('Lo que viene'),
            options: {_Tab.upcoming: t('Próximamente'), _Tab.done: t('Ya disponible')},
            value: _tab,
            onChanged: (tab) => setState(() => _tab = tab),
          ),
          const SizedBox(height: RindeSpace.s5),
          RindeCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_voteError case final error?) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text(error, style: RindeType.small.copyWith(color: p.negative)),
                  ),
                  const SizedBox(height: RindeSpace.s2),
                ],
                if (board.hasError && data == null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      moneyErrorText(board.error!, t),
                      style: RindeType.small.copyWith(color: p.negative),
                    ),
                  )
                else if (data == null)
                  Row(
                    children: [
                      RindeSpinner(size: 16, color: p.inkMuted),
                      const SizedBox(width: RindeSpace.s2),
                      Text(t('Cargando…'), style: RindeType.small.copyWith(color: p.inkMuted)),
                    ],
                  )
                else if (ideas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: RindeSpace.s6),
                    child: Column(
                      children: [
                        RindeIcon(RindeIcons.lightbulb, size: 24, color: p.brand),
                        const SizedBox(height: RindeSpace.s2),
                        Text(
                          _tab == _Tab.upcoming
                              ? t('Aún no hay ideas publicadas. Cuéntanos la tuya.')
                              : t('Pronto verás aquí las novedades.'),
                          textAlign: TextAlign.center,
                          style: RindeType.small.copyWith(color: p.inkMuted),
                        ),
                      ],
                    ),
                  )
                else
                  for (final (i, idea) in ideas.indexed) ...[
                    if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
                    _IdeaRow(idea: idea, busy: _voting == idea.id, onVote: () => _vote(idea)),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Una idea con su estado y, si aún no está lista, el botón para votar.
class _IdeaRow extends ConsumerWidget {
  const _IdeaRow({required this.idea, required this.busy, required this.onVote});
  final Idea idea;
  final bool busy;
  final VoidCallback onVote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final (label, bg, fg) = switch (idea.status) {
      'en_progreso' => (t('En progreso'), p.brandSoft, p.brand),
      'lista' => (t('Disponible'), p.positive.withValues(alpha: 0.12), p.positive),
      _ => (t('Planeada'), p.wash, p.ink.withValues(alpha: 0.7)),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: RindeSpace.s3),
      child: Row(
        children: [
          if (idea.status != 'lista') ...[
            Semantics(
              button: true,
              toggled: idea.voted,
              enabled: !busy,
              label: t('Votar por {title}. {votes} votos', {'title': idea.title, 'votes': '${idea.votes}'}),
              // excludeSemantics quita también el toque del InkWell: va aquí para TalkBack.
              onTap: busy ? null : onVote,
              excludeSemantics: true,
              child: Opacity(
                opacity: busy ? 0.6 : 1,
                child: Material(
                  color: idea.voted ? p.brandSoft : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: RindeRadius.brXl,
                    side: BorderSide(
                      color: idea.voted ? p.brand.withValues(alpha: 0.4) : p.ink.withValues(alpha: 0.15),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: busy ? null : onVote,
                    child: SizedBox(
                      width: 48,
                      height: 56,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          RindeIcon(RindeIcons.chevronUp, color: idea.voted ? p.brand : p.ink),
                          Text(
                            '${idea.votes}',
                            style: RindeType.small
                                .w(FontWeight.w600)
                                .copyWith(
                                  color: idea.voted ? p.brand : p.ink,
                                  fontFeatures: RindeType.tabular,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: RindeSpace.s3),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(idea.title, style: RindeType.control.copyWith(color: p.ink)),
                const SizedBox(height: RindeSpace.s1),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s2, vertical: 2),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(RindeRadius.pill)),
                  child: Text(label, style: RindeType.caption.w(FontWeight.w500).copyWith(color: fg)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hoja para enviar una idea (IdeaSheet de Roadmap.jsx). Al enviarla muestra el agradecimiento en vez
/// del formulario.
class IdeaSheet extends ConsumerStatefulWidget {
  const IdeaSheet({super.key});

  @override
  ConsumerState<IdeaSheet> createState() => _IdeaSheetState();
}

class _IdeaSheetState extends ConsumerState<IdeaSheet> {
  final _text = TextEditingController();
  var _sending = false;
  var _sent = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit(Tr t) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(ideasWriterProvider).send(_text.text);
      if (!mounted) return;
      _text.clear();
      setState(() => _sent = true);
    } on Object catch (e) {
      // El tope de ideas por día: el mensaje del servidor, como la web. TEXTO NUEVO (viene del backend).
      if (mounted) {
        setState(
          () => _error = e is ApiException && e.status == 429 && e.code == ApiCodes.rateLimited
              ? t('Ya enviaste varias ideas hoy. Gracias: vuelve mañana.')
              : moneyErrorText(e, t),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    if (_sent) {
      return Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetNote(
              t(
                'Gracias por tu idea. La revisamos y, si entra al plan, aparecerá aquí para que todos la voten.',
              ),
            ),
            const SizedBox(height: RindeSpace.s5),
            RindeButton(label: t('Listo'), onPressed: () => Navigator.of(context).pop()),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetNote(t('¿Qué le falta a Rinde?')),
        const SizedBox(height: RindeSpace.s4),
        Semantics(
          label: t('Tu idea'),
          child: TextField(
            controller: _text,
            minLines: 3,
            maxLines: 3,
            maxLength: maxIdeaLength,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            style: RindeType.body.copyWith(color: p.ink),
            cursorColor: RindeBrand.violet,
            decoration: InputDecoration(
              hintText: t('Por ejemplo: recordarme pagar el arriendo'),
              counterText: '',
              semanticCounterText: '',
              contentPadding: const EdgeInsets.all(RindeSpace.s3),
            ),
          ),
        ),
        const SizedBox(height: RindeSpace.s1),
        Text(
          '${_text.text.length} ${t('de')} $maxIdeaLength',
          textAlign: TextAlign.end,
          style: RindeType.caption.copyWith(color: p.inkMuted, fontFeatures: RindeType.tabular),
        ),
        if (_error case final error?) ...[
          const SizedBox(height: RindeSpace.s1),
          Semantics(
            liveRegion: true,
            child: Text(error, style: RindeType.small.copyWith(color: p.negative)),
          ),
        ],
        const SizedBox(height: RindeSpace.s3),
        RindeButton(
          label: t('Enviar idea'),
          loading: _sending,
          loadingLabel: t('Enviando…'),
          onPressed: isValidIdea(_text.text) ? () => _submit(t) : null,
        ),
      ],
    );
  }
}
