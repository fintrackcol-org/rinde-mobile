import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../auth/application/session_controller.dart';
import '../../../cards/application/cards_providers.dart' show cardsProvider;
import '../../../home/data/home_models.dart' show BudgetLevel;
import '../../../shell/presentation/pushed_frame.dart';
import '../../application/movement_saver.dart';
import '../../application/movements_controller.dart';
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

  /// «Anotar otro»: un borrador nuevo (otro localId) y el formulario en blanco.
  void _again() => setState(() {
    _saved = null;
    _files = const [];
    _attached = null;
    _localId = MovementSaver.newLocalId();
    _type = widget.initialType;
  });

  Future<String?> _save(MovementInput input, Movement? _) async {
    // Antes de esperar: con la pantalla cerrada, ref ya no se puede leer y los soportes no subirían.
    final attachments = ref.read(attachmentsRepositoryProvider);
    setState(() => _saving = true);
    try {
      return await _create(input, attachments);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _create(MovementInput input, AttachmentsRepository attachments) async {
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
    if (_saved case final saved?) return SavedView(saved: saved, onAgain: _again, attached: _attached);
    return PushedFrame(
      title: t(_type == MovementType.income ? 'Anotar un ingreso' : 'Anotar un gasto'),
      closeLabel: t('Cerrar sin anotar'),
      back: false,
      busy: _saving,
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

  void _leave() => context.canPop() ? context.pop() : context.go(Routes.movements);

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final key = (ref.watch(accountProvider), widget.movementId);
    final movement = ref.watch(movementDetailProvider(key));
    final p = context.palette;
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
          Semantics(
            liveRegion: true,
            child: DecoratedBox(
              decoration: BoxDecoration(color: p.brandSoft, borderRadius: RindeRadius.brXl),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: 10),
                child: Text(
                  done.pending
                      ? t('Cambios guardados sin conexión. Se sincronizarán cuando vuelva internet.')
                      : t('Cambios guardados.'),
                  style: RindeType.control.copyWith(color: p.ink),
                ),
              ),
            ),
          ),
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
        onSave: (input, opened) async {
          final saved = await ref.read(movementSaverProvider).update(m.id, input, from: opened ?? m);
          if (mounted) setState(() => _done = saved);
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
      body = Center(
        child: Text(t('Cargando…'), style: RindeType.body.copyWith(color: p.inkMuted)),
      );
    }
    return PushedFrame(title: t('Editar movimiento'), child: body);
  }
}
