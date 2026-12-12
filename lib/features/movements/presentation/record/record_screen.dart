import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_skeleton.dart';
import '../../../auth/application/session_controller.dart';
import '../../../cards/application/cards_providers.dart' show cardsProvider;
import '../../../home/application/home_providers.dart' show clockProvider;
import '../../../home/data/home_models.dart' show BudgetLevel;
import '../../../home/domain/home_dates.dart' show isoDay;
import '../../../shell/presentation/pushed_frame.dart';
import '../../application/movement_saver.dart';
import '../../application/movements_controller.dart';
import '../../application/recent_categories.dart';
import '../../domain/movement.dart';
import '../detail/movement_detail_screen.dart' show listedMovement;
import 'movement_form.dart';
import 'saved_view.dart';
import '../widgets/attachments_panel.dart';
import '../../data/attachments_repository.dart';

/// `/app/anotar?tipo=ingreso|gasto&tarjeta=<id>&categoria=<clave>` (Anotar.jsx): anotar un movimiento nuevo.
class RecordScreen extends ConsumerStatefulWidget {
  const RecordScreen({
    super.key,
    this.initialType = MovementType.expense,
    this.initialCard,
    this.initialCategory,
    this.typeChosen = false,
  });

  final MovementType initialType;

  /// `?tipo=` venía en el enlace.
  final bool typeChosen;

  /// `?tarjeta=`: llega desde el detalle de una tarjeta, con esa tarjeta elegida.
  final String? initialCard;

  /// `?categoria=`: llega desde un presupuesto, con esa categoría elegida.
  final String? initialCategory;

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen> {
  // Uno por borrador: cada reintento del mismo formulario lo repite y el servidor no lo duplica.
  var _localId = MovementSaver.newLocalId();
  late MovementType _type = widget.initialType;

  /// Lo recién guardado: se ve la pantalla de cierre en vez del formulario.
  Movement? _saved;

  /// Los soportes elegidos y cómo quedó su subida (null: no se eligió ninguno).
  List<PendingFile> _files = const [];
  ({int uploaded, List<String> failed})? _attached;

  /// Guardando: no se puede salir (el envío sigue aunque la pantalla se cierre).
  bool _saving = false;

  /// Lo que se mandó a guardar: «Deshacer» vuelve al formulario con esto.
  MovementInput? _input;

  /// El formulario arranca lleno con esto (lo deshecho); null: en blanco.
  MovementInput? _draft;

  /// La fecha con que arranca el formulario; null: hoy.
  String? _date;

  /// Hay monto o descripción escritos: salir pregunta antes de perderlos.
  bool _dirty = false;

  /// «Anotar otro»: un borrador nuevo (otro localId) y el formulario en blanco. Si lo anterior fue de
  /// ayer, sigue en ayer: quien pone al día lo de ayer suele anotar varios seguidos.
  void _again() {
    final now = ref.read(clockProvider)();
    final yesterday = isoDay(DateTime(now.year, now.month, now.day - 1));
    setState(() {
      _date = _saved?.date == yesterday ? yesterday : null;
      _saved = null;
      _files = const [];
      _attached = null;
      _draft = null;
      _dirty = false;
      _localId = MovementSaver.newLocalId();
      _type = widget.initialType;
    });
  }

  /// «Deshacer»: borra lo recién guardado (con su reflexión) y vuelve al formulario como estaba, con
  /// otro localId para que el servidor no lo tome por el borrado. Si el borrado falla, lanza.
  Future<void> _undo() async {
    final saved = _saved!;
    final input = _input!;
    await ref.read(movementSaverProvider).delete(saved.id, from: saved);
    // Ya salió del cierre (no debería: se apaga mientras tanto): no se pisa lo que haya en pantalla.
    if (!mounted || _saved != saved) return;
    setState(() {
      _saved = null;
      _attached = null;
      _files = const [];
      _draft = input;
      _date = null;
      _dirty = true;
      _localId = MovementSaver.newLocalId();
      _type = input.type;
    });
  }

  Future<String?> _save(MovementInput input, Movement? _) async {
    // Antes de esperar: con la pantalla cerrada, ref ya no se puede leer y los soportes no subirían.
    final attachments = ref.read(attachmentsRepositoryProvider);
    final recent = ref.read(recentCategoriesProvider.notifier);
    _input = input;
    setState(() => _saving = true);
    try {
      return await _create(input, attachments, recent);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _create(
    MovementInput input,
    AttachmentsRepository attachments,
    RecentCategories recent,
  ) async {
    // La etiqueta de la tarjeta va con el pendiente, para que en la cola se vea con su tarjeta.
    final card = input.card == null
        ? null
        : ref
              .read(cardsProvider(ref.read(accountProvider)))
              .value
              ?.where((c) => c.id == input.card)
              .firstOrNull;
    final saved = await ref
        .read(movementSaverProvider)
        .create(input, localId: _localId, cardName: card?.name, cardLast4: card?.last4);
    // La elegida o la que puso la IA: la próxima vez sale primero.
    if (saved.category ?? input.category case final category?) {
      unawaited(recent.remember(saved.type, category));
    }
    // Los soportes van después del movimiento: necesitan su id. Sin conexión no se pueden subir.
    final files = _files;
    final attached = files.isEmpty
        ? null
        : saved.pending
        ? (uploaded: 0, failed: [for (final f in files) f.name])
        : await uploadPending(attachments, saved.id, files);
    if (mounted) {
      setState(() {
        _saved = saved;
        _attached = attached;
      });
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    if (_saved case final saved?) {
      return SavedView(
        saved: saved,
        onAgain: _again,
        attached: _attached,
        // Sin conexión no tiene id en el servidor; con soportes, deshacer también los borraría.
        onUndo: saved.pending || _attached != null ? null : _undo,
      );
    }
    return PushedFrame(
      title: t(_type == MovementType.income ? 'Anotar un ingreso' : 'Anotar un gasto'),
      closeLabel: t('Cerrar sin anotar'),
      back: false,
      busy: _saving,
      dirty: _dirty,
      child: MovementForm(
        key: ValueKey(_localId),
        closeOnSave: false,
        typeChosen: widget.typeChosen,
        initialType: widget.initialType,
        initialCard: widget.initialCard,
        initialCategory: widget.initialCategory,
        onSave: _save,
        onFilesChanged: (files) => _files = files,
        onTypeChanged: (type) => setState(() => _type = type),
        draft: _draft,
        initialDate: _date,
        onDirty: (dirty) {
          if (dirty != _dirty) setState(() => _dirty = dirty);
        },
      ),
    );
  }
}

/// `/app/transacciones/:id/editar` (TransactionEdit.jsx): el mismo formulario con lo guardado.
/// Al guardar cambios muestra «Cambios guardados.», la alerta del presupuesto si la categoría llegó
/// al 80 % o se pasó, y «Listo» (TransactionEdit.jsx). Sin cambios, cierra de una vez. Sin conexión
/// edita la copia de la lista (como el detalle) y el cambio queda en la cola.
class EditMovementScreen extends ConsumerStatefulWidget {
  const EditMovementScreen({super.key, required this.movementId});

  final String movementId;

  @override
  ConsumerState<EditMovementScreen> createState() => _EditMovementScreenState();
}

class _EditMovementScreenState extends ConsumerState<EditMovementScreen> {
  /// Lo que respondió el servidor al guardar: se ve el «listo» en vez del formulario.
  Movement? _done;

  /// Hay un cambio sin guardar: salir pregunta, como en Anotar.
  bool _dirty = false;

  /// Guardando: no se puede salir (el cambio llega igual y el aviso diría lo contrario).
  bool _saving = false;

  void _leave() => context.canPop() ? context.pop() : context.go(Routes.movements);

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final key = (ref.watch(accountProvider), widget.movementId);
    final movement = ref.watch(movementDetailProvider(key));
    // Con un 404 no se edita ninguna copia: ya no existe.
    final gone = movement.error is ApiException && (movement.error! as ApiException).status == 404;
    final base = gone
        ? null
        : movement.value ?? (movement.hasError ? listedMovement(ref, widget.movementId) : null);
    // Una edición sin conexión que espera: se sigue desde como quedará. Una rechazada no: se edita la del
    // servidor (lo que se ve es lo que hay allá).
    final editable = base == null ? null : (ref.watch(pendingMovementsProvider).value?.view(base) ?? base);

    final Widget body;
    if (_done case final done?) {
      // Sin conexión no hay alerta del presupuesto: la daría el servidor (TransactionEdit.jsx).
      final budget = done.pending ? null : movementBudget(ref, done);
      final names = ref.watch(movementCategoriesProvider(key.$1)).value?.names ?? const <String, String>{};
      body = ListView(
        padding: const EdgeInsets.all(RindeSpace.s4),
        children: [
          // Nivel 2 del Punto 9. Lo que solo quedó en el celular no va en violeta (como el reloj de F1).
          done.pending
              ? RindeBanner(
                  tone: RindeBannerTone.neutral,
                  message: t('Cambios guardados sin conexión. Se sincronizarán cuando vuelva internet.'),
                )
              : RindeBanner(tone: RindeBannerTone.confirm, message: t('Cambios guardados.')),
          if (budget != null && budget.level != BudgetLevel.none) ...[
            const SizedBox(height: RindeSpace.s4),
            BudgetAlertNote(budget: budget, categoryName: t(names[budget.category] ?? budget.category)),
          ],
          const SizedBox(height: RindeSpace.s4),
          RindeButton(label: t('Listo'), size: RindeButtonSize.lg, onPressed: _leave),
        ],
      );
    } else if (editable case final m?) {
      body = MovementForm(
        initial: m,
        closeOnSave: false,
        onDirty: (dirty) {
          if (dirty != _dirty) setState(() => _dirty = dirty);
        },
        onSave: (input, opened) async {
          setState(() => _saving = true);
          try {
            final saved = await ref.read(movementSaverProvider).update(m.id, input, from: opened ?? m);
            if (mounted) setState(() => _done = saved);
          } finally {
            if (mounted) setState(() => _saving = false);
          }
          return null;
        },
      );
    } else if (movement.hasError) {
      final e = movement.error;
      body = RindeStateView(
        icon: RindeIcons.circleAlert,
        title: e is ApiException ? t(e.messageFor(fallback: ApiMessages.generic)) : t(ApiMessages.generic),
        actions: [
          RindeButton(label: t('Reintentar'), onPressed: () => ref.invalidate(movementDetailProvider(key))),
        ],
      );
    } else {
      // Monto y campos del formulario: al llegar el movimiento no salta.
      body = Semantics(
        container: true,
        label: t('Cargando…'),
        child: const Padding(
          padding: EdgeInsets.all(RindeSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: RindeSpace.s4,
            children: [
              RindeSkeleton(width: double.infinity, height: 72, radius: 16),
              RindeSkeleton(width: double.infinity, height: 48, radius: 12),
              RindeSkeleton(width: double.infinity, height: 48, radius: 12),
              RindeSkeleton(width: double.infinity, height: 48, radius: 12),
            ],
          ),
        ),
      );
    }
    return PushedFrame(
      title: t('Editar movimiento'),
      busy: _saving,
      dirty: _dirty && _done == null,
      child: body,
    );
  }
}
