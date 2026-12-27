import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/tr.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart' show ContractException;
import '../../cards/application/cards_providers.dart' show cardDetailProvider, cardsProvider;
import '../../home/application/home_providers.dart' show clockProvider;
import '../../money/application/money_providers.dart' show afterMoneyChange;
import '../data/json_list_store.dart';
import '../data/movements_repository.dart';
import '../domain/movement.dart';
import 'movements_controller.dart';

/// Tope de la cola (nuevos más cambios en espera): más allá de esto, sin conexión no se guarda (se
/// muestra el error de red).
const kMaxPendingMovements = 50;

/// El tope del invitado, que no tiene servidor adonde subirlos: lo que recibe el cálculo de su cifra libre
/// (contrato B04-1 §5.6).
const kMaxGuestMovements = 200;

/// El aviso de la regla `cardDropped` (sync.service.js:54-72, MovementList.jsx:138-139): el gasto
/// SÍ quedó guardado, pero sin la tarjeta, porque ya no existe.
const kCardDroppedMessage =
    'Guardamos el gasto sin tarjeta: esa tarjeta ya no existe. Puedes asignarle una al editarlo.';

/// El aviso de la regla `dateClamped` (sync.service.js, MovementList.jsx:142): el cambio SÍ quedó, con
/// la fecha de hoy.
const kDateClampedMessage =
    'Un movimiento tenía fecha futura y quedó con fecha de hoy. Puedes cambiarla al editarlo.';

/// Nombre de los campos que puede señalar un 422 de /sync/batch, para el motivo del rechazo
/// (FIELD_LABELS de sync.js).
const _fieldLabels = {
  'amount': 'Monto',
  'description': 'Descripción',
  'type': 'Tipo',
  'date': 'Fecha',
  'category': 'Categoría',
  'card': 'Tarjeta',
  'installments': 'Cuotas',
  'serverId': 'Movimiento',
  'updatedAt': 'Hora del cambio',
};

/// Un movimiento nuevo que no llegó al servidor por falta de conexión. Se reintenta con el MISMO
/// localId: si el primer envío sí llegó, el servidor lo reconoce y no lo duplica.
class PendingMovement {
  const PendingMovement({
    required this.localId,
    required this.input,
    required this.queuedAt,
    this.rejected,
    this.cardName,
    this.cardLast4,
  });

  factory PendingMovement.fromJson(Object? raw) {
    if (raw is! Map || raw['localId'] is! String || raw['queuedAt'] is! String) {
      throw const ContractException('Pendiente ilegible');
    }
    return PendingMovement(
      localId: raw['localId'] as String,
      input: MovementInput.fromJson(raw['input']),
      queuedAt: DateTime.parse(raw['queuedAt'] as String),
      rejected: raw['rejected'] is String ? raw['rejected'] as String : null,
    );
  }

  final String localId;
  final MovementInput input;
  final DateTime queuedAt;

  /// Mensaje del servidor si lo rechazó al reintentar. Se guarda hasta que la persona lo descarte.
  final String? rejected;

  /// La etiqueta de la tarjeta elegida (`input.card`), para mostrarla mientras espera: el servidor
  /// la devolvería al sincronizar. Solo en memoria: no va al disco ([toJson]), porque en una cuenta
  /// real no se guarda nada de tarjetas en el teléfono; en el disco queda solo el id.
  final String? cardName;
  final String? cardLast4;

  Map<String, dynamic> toJson() => {
    'localId': localId,
    'input': input.toJson(),
    'queuedAt': queuedAt.toUtc().toIso8601String(),
    'rejected': ?rejected,
  };

  /// Cómo se ve en la lista. La categoría final, el origen y el monto en otra moneda los decide el
  /// servidor: aquí van como los escribió la persona.
  Movement toMovement() => Movement(
    id: localId,
    localId: localId,
    type: input.type,
    amount: input.amount,
    description: input.description,
    category: input.category,
    source: '',
    date: input.date,
    createdAt: queuedAt,
    pending: true,
    card: input.card == null
        ? null
        : MovementCard(id: input.card!, name: cardName ?? '', last4: cardLast4 ?? '', deleted: false),
    installments: input.installments,
    emotion: input.emotion,
    kakeibo: input.kakeibo,
    original: input.original,
  );
}

/// Una edición o un borrado sin conexión de un movimiento que YA está en el servidor (paridad nº 25).
/// Se envía por POST /sync/batch con `lastSyncedAt` = [since], la versión que se editó: así solo es
/// conflicto lo que alguien cambió después. Reintentar PUT o DELETE pisaría en silencio un cambio más
/// nuevo de otro dispositivo.
///
/// Estados: en espera ([waiting]); rechazado ([rejected] sin [applied]), hasta «Descartar»; aplicado
/// con aviso ([rejected] con [applied]: cardDropped o dateClamped); o conflicto ya resuelto
/// ([resolution]), hasta «Entendido».
class PendingChange {
  const PendingChange({
    required this.op,
    required this.localId,
    required this.serverId,
    required this.updatedAt,
    required this.since,
    required this.name,
    required this.preview,
    required this.queuedAt,
    this.changes,
    this.rejected,
    this.applied = false,
    this.resolution,
    this.removed = false,
  });

  factory PendingChange.fromJson(Map<Object?, Object?> raw) {
    final op = raw['op'], changes = raw['changes'], conflict = raw['conflict'];
    if ((op != 'update' && op != 'delete') ||
        (op == 'update' && changes is! Map) ||
        raw['localId'] is! String ||
        raw['serverId'] is! String ||
        raw['name'] is! String) {
      throw const ContractException('Cambio pendiente ilegible');
    }
    return PendingChange(
      op: op as String,
      localId: raw['localId'] as String,
      serverId: raw['serverId'] as String,
      changes: changes is Map ? Map<String, dynamic>.from(changes) : null,
      updatedAt: DateTime.parse(raw['updatedAt'] as String),
      since: DateTime.parse(raw['since'] as String),
      name: raw['name'] as String,
      preview: Movement.fromJson(raw['preview']),
      queuedAt: DateTime.parse(raw['queuedAt'] as String),
      rejected: raw['rejected'] is String ? raw['rejected'] as String : null,
      applied: raw['applied'] == true,
      resolution: conflict is Map && conflict['resolution'] is String
          ? conflict['resolution'] as String
          : null,
      removed: conflict is Map && conflict['removed'] == true,
    );
  }

  /// `update` o `delete`.
  final String op;

  /// Propio de esta entrada (no es el del movimiento).
  final String localId;
  final String serverId;

  /// Solo en `update`: lo cambiado, con la forma del PUT (`MovementInput.changesFrom`).
  final Map<String, dynamic>? changes;

  /// Hora del teléfono del último cambio: con ella el servidor decide quién ganó.
  final DateTime updatedAt;

  /// El `updatedAt` de la versión del servidor que se editó.
  final DateTime since;

  /// La descripción al editar, para nombrarlo en el aviso de conflicto.
  final String name;

  /// Cómo se ve mientras espera. La tarjeta lleva su nombre solo en memoria: en el disco, solo su id.
  final Movement preview;
  final DateTime queuedAt;
  final String? rejected;
  final bool applied;
  final String? resolution;
  final bool removed;

  bool get waiting => rejected == null && resolution == null;

  /// Todavía no está en el servidor (en espera o rechazado): la fila lleva su marca.
  bool get open => resolution == null && !applied;

  /// [m] (no borrado) ya tiene cada valor de esta edición. Un borrado: false.
  bool shownIn(Movement m) {
    final shown = MovementInput.of(m).toJson(update: true);
    return !m.deleted &&
        (changes?.entries.every((e) => jsonEncode(shown[e.key]) == jsonEncode(e.value)) ?? false);
  }

  PendingChange copyWith({
    Map<String, dynamic>? changes,
    DateTime? updatedAt,
    DateTime? since,
    Movement? preview,
    String? rejected,
    bool? applied,
    String? resolution,
    bool? removed,
  }) => PendingChange(
    op: op,
    localId: localId,
    serverId: serverId,
    changes: changes ?? this.changes,
    updatedAt: updatedAt ?? this.updatedAt,
    since: since ?? this.since,
    name: name,
    preview: preview ?? this.preview,
    queuedAt: queuedAt,
    rejected: rejected ?? this.rejected,
    applied: applied ?? this.applied,
    resolution: resolution ?? this.resolution,
    removed: removed ?? this.removed,
  );

  Map<String, dynamic> toJson() => {
    'op': op,
    'localId': localId,
    'serverId': serverId,
    'changes': ?changes,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'since': since.toUtc().toIso8601String(),
    'name': name,
    // En una cuenta real no se guarda nada de tarjetas en el teléfono más allá del id.
    'preview': {
      ...preview.toJson(),
      'card': preview.card == null ? null : {'id': preview.card!.id, 'deleted': preview.card!.deleted},
    },
    'queuedAt': queuedAt.toUtc().toIso8601String(),
    'rejected': ?rejected,
    if (applied) 'applied': true,
    if (resolution != null) 'conflict': {'resolution': resolution, 'removed': removed},
  };
}

/// Un pendiente que el servidor rechazó (4xx) al reintentar: sale de la cola y queda con el mensaje,
/// guardado en el teléfono, hasta que la persona lo descarte. Con [cardDropped], NO fue un rechazo:
/// el gasto se guardó sin tarjeta y esto es solo el aviso.
class RejectedMovement {
  const RejectedMovement({required this.movement, required this.message, this.cardDropped = false});

  final PendingMovement movement;
  final String message;
  final bool cardDropped;
}

class PendingState {
  const PendingState({
    this.items = const [],
    this.rejected = const [],
    this.changes = const [],
    this.damaged = const [],
    this.readable = true,
  });

  /// Del más viejo al más nuevo.
  final List<PendingMovement> items;

  /// Rechazados por el servidor; se guardan junto a la cola hasta que se descartan.
  final List<RejectedMovement> rejected;

  /// Ediciones y borrados sin conexión, del más viejo al más nuevo, en todos sus estados.
  final List<PendingChange> changes;

  /// Lo guardado que ya no se pudo leer. No se borra: se vuelve a escribir tal cual con la cola,
  /// para no perder en silencio un gasto anotado sin conexión.
  final List<Object?> damaged;

  /// false: no se pudo leer la cola guardada. No se escribe encima: se perdería.
  final bool readable;

  List<Movement> get movements => [for (final p in items.reversed) p.toMovement()];

  /// Lo que espera al servidor: los nuevos más los cambios en espera.
  int get waitingCount => items.length + changes.where((c) => c.waiting).length;

  /// El último cambio abierto (en espera o rechazado) de un movimiento del servidor: su marca.
  PendingChange? openChangeOf(String serverId) =>
      changes.where((c) => c.open && c.serverId == serverId).lastOrNull;

  /// Cómo se ve [m] con la cola: con una edición en espera, como quedará; con un borrado en espera,
  /// null. Un rechazado no la tapa: se ve la del servidor, marcada (MovementList.jsx).
  Movement? view(Movement m) => switch (changes.where((c) => c.waiting && c.serverId == m.id).lastOrNull) {
    null => m,
    final c => c.op == 'delete' ? null : c.preview,
  };

  PendingState copyWith({
    List<PendingMovement>? items,
    List<RejectedMovement>? rejected,
    List<PendingChange>? changes,
  }) => PendingState(
    items: items ?? this.items,
    rejected: rejected ?? this.rejected,
    changes: changes ?? this.changes,
    damaged: damaged,
    readable: readable,
  );
}

/// Cola por usuario en `rinde.pendientes.<userId>`.
const securePendingStore = SecureJsonListStore('rinde.pendientes.');
final pendingStoreProvider = Provider<JsonListStore>((ref) => securePendingStore);

/// Cola de pendientes del ingreso vigente. Otra cuenta lee la suya.
class PendingMovements extends AsyncNotifier<PendingState> {
  Future<void> _lock = Future.value();
  Future<int>? _retrying;
  Timer? _timer;

  /// Cambios que van en una petición ahora mismo: no se juntan ni se quitan mientras tanto (si no, la
  /// respuesta borraría de la cola un cambio nuevo que nunca se envió).
  final _sending = <String>{};

  /// La versión más nueva que escribió este teléfono de cada movimiento (respuesta de /sync/batch o del
  /// PUT). Un formulario abierto sobre la vista previa de un cambio que ya se envió trae la de antes:
  /// contra ella el servidor tomaría el cambio propio por uno de otro dispositivo (la web usa su syncedAt).
  final _written = <String, DateTime>{};

  /// Anota [m] como escrito por este teléfono.
  void wrote(Movement m) {
    final at = m.updatedAt;
    if (at != null && !(_written[m.id]?.isAfter(at) ?? false)) _written[m.id] = at;
  }

  /// La versión base de un cambio hecho sobre [from]: la suya, o la que escribió después este teléfono.
  DateTime _since(Movement from) {
    final written = _written[from.id];
    return written != null && written.isAfter(from.updatedAt!) ? written : from.updatedAt!;
  }

  /// Lo del invitado no se sube solo: se queda en el teléfono hasta que lo guarde en una cuenta (B04-3).
  bool get _guest => ref.read(accountProvider)?.guest ?? false;

  /// Cada cuánto se reintenta sola la cola mientras tenga pendientes.
  @visibleForTesting
  static Duration retryEvery = const Duration(seconds: 30);

  /// «Se sincronizará cuando vuelva internet»: mientras haya pendientes se reintenta sola, también
  /// si la persona se queda en la misma pantalla (se vio en un teléfono real, 28-nov-2026).
  // shortcut: reintenta por tiempo, sin detectar la red; cambiar por un aviso de conexión si se agrega esa dependencia.
  void _schedule() {
    if (!ref.mounted || _guest || (state.value?.waitingCount ?? 0) == 0) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer(retryEvery, () {
      _timer = null;
      if (!ref.mounted) return;
      unawaited(retryPending().then((_) => _schedule(), onError: (_) => _schedule()));
    });
  }

  @override
  Future<PendingState> build() async {
    // Riverpod conserva este objeto al reconstruirse: sin el null, `_timer ??=` no volvería a programar.
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });
    final account = ref.watch(accountProvider);
    if (account == null) return const PendingState();
    final raw = await ref.read(pendingStoreProvider).read(account.user.id);
    if (raw == null) return const PendingState(readable: false);
    final items = <PendingMovement>[];
    final rejected = <RejectedMovement>[];
    final changes = <PendingChange>[];
    final damaged = <Object?>[];
    for (final item in raw) {
      try {
        // Sin `op` es un movimiento nuevo (también lo guardado antes de la paridad nº 25).
        if (item is Map && item['op'] != null) {
          changes.add(PendingChange.fromJson(item));
          continue;
        }
        final p = PendingMovement.fromJson(item);
        if (p.rejected case final message?) {
          rejected.add(
            RejectedMovement(
              movement: p,
              message: message,
              cardDropped: item is Map && item['cardDropped'] == true,
            ),
          );
        } else {
          items.add(p);
        }
      } on Object {
        // Uno dañado no tumba la cola entera, y tampoco se pierde: se guarda aparte.
        damaged.add(item);
      }
    }
    final loaded = PendingState(items: items, rejected: rejected, changes: changes, damaged: damaged);
    if (loaded.waitingCount > 0) scheduleMicrotask(_schedule);
    return loaded;
  }

  /// Cambia la cola de a una operación a la vez y la guarda. Lo hace sobre el usuario con que
  /// empezó: si la cuenta cambió entre medias, no toca la de la nueva.
  Future<bool> _change(PendingState Function(PendingState state) change) {
    final owner = ref;
    final account = ref.read(accountProvider);
    final run = _lock.then((_) async {
      if (account == null) return false;
      final current = await future;
      if (!owner.mounted || !current.readable) return false;
      final next = change(current);
      if (!identical(next.items, current.items) ||
          !identical(next.rejected, current.rejected) ||
          !identical(next.changes, current.changes)) {
        await ref.read(pendingStoreProvider).write(account.user.id, [
          for (final p in next.items) p.toJson(),
          for (final r in next.rejected)
            {...r.movement.toJson(), 'rejected': r.message, if (r.cardDropped) 'cardDropped': true},
          for (final c in next.changes) c.toJson(),
          ...next.damaged,
        ]);
      }
      if (owner.mounted) {
        state = AsyncData(next);
        _schedule();
      }
      return true;
    });
    _lock = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  /// false si no cabe (tope o cola ilegible): quien llama muestra el error de red.
  Future<bool> enqueue(String localId, MovementInput input, {String? cardName, String? cardLast4}) async {
    var added = false;
    final max = _guest ? kMaxGuestMovements : kMaxPendingMovements;
    final ok = await _change((s) {
      final others = s.items.where((p) => p.localId != localId).toList();
      if (s.waitingCount - s.items.length + others.length >= max) return s;
      added = true;
      return s.copyWith(
        items: [
          ...others,
          PendingMovement(
            localId: localId,
            input: input,
            queuedAt: ref.read(clockProvider)(),
            cardName: cardName,
            cardLast4: cardLast4,
          ),
        ],
      );
    });
    return ok && added;
  }

  Future<void> remove(String localId) => _change((s) {
    if (!s.items.any((p) => p.localId == localId)) return s;
    return s.copyWith(items: s.items.where((p) => p.localId != localId).toList());
  });

  /// Descarta uno solo de los rechazados (el «Descartar» de cada fila en SyncNotices.jsx), o un aviso
  /// de conflicto (el «Entendido» de ConflictList.jsx). Uno en espera no se toca.
  Future<void> discardRejected(String localId) => _change(
    (s) => s.copyWith(
      rejected: s.rejected.where((r) => r.movement.localId != localId).toList(),
      changes: s.changes.where((c) => c.waiting || c.localId != localId).toList(),
    ),
  );

  /// «Entendido todos» de ConflictList.jsx.
  Future<void> dismissConflicts() => drop((c) => c.resolution != null);

  /// Quita los cambios que cumplen [gone], salvo los que se están enviando.
  Future<void> drop(bool Function(PendingChange c) gone) => _change((s) {
    final left = [
      for (final c in s.changes)
        if (_sending.contains(c.localId) || !gone(c)) c,
    ];
    return left.length == s.changes.length ? s : s.copyWith(changes: left);
  });

  /// Guarda una edición sin conexión de [from] (con su `updatedAt`). Se junta con la anterior en espera
  /// del mismo movimiento, salvo si esa se está enviando. false si no cabe (tope o cola ilegible).
  Future<bool> queueUpdate(Movement from, Map<String, dynamic> changes, Movement preview) async {
    var added = false;
    final ok = await _change((s) {
      // Detrás de un borrado en espera llegaría como un conflicto falso («se eliminó en otro dispositivo»).
      if (s.changes.any((c) => c.serverId == from.id && c.op == 'delete' && c.waiting)) return s;
      final now = ref.read(clockProvider)();
      final i = s.changes.lastIndexWhere(
        (c) => c.serverId == from.id && c.op == 'update' && c.waiting && !_sending.contains(c.localId),
      );
      if (i >= 0) {
        added = true;
        final earlier = s.changes[i];
        return s.copyWith(
          changes: [...s.changes]
            ..[i] = earlier.copyWith(
              changes: {...?earlier.changes, ...changes},
              updatedAt: now,
              preview: preview,
            ),
        );
      }
      if (s.waitingCount >= kMaxPendingMovements) return s;
      added = true;
      return s.copyWith(
        changes: [
          ...s.changes,
          PendingChange(
            op: 'update',
            localId: MovementSaver.newLocalId(),
            serverId: from.id,
            changes: changes,
            updatedAt: now,
            since: _since(from),
            name: from.description,
            preview: preview,
            queuedAt: now,
          ),
        ],
      );
    });
    return ok && added;
  }

  /// Guarda un borrado sin conexión de [from]. Las ediciones abiertas de ese movimiento que no se están
  /// enviando ya no hacen falta: salen, y el borrado se compara contra la misma versión. Un segundo
  /// borrado del mismo no se duplica. false si no cabe.
  Future<bool> queueDelete(Movement from) async {
    var added = false;
    final ok = await _change((s) {
      if (s.changes.any((c) => c.serverId == from.id && c.op == 'delete' && c.waiting)) {
        added = true;
        return s;
      }
      bool replaced(PendingChange c) => c.serverId == from.id && c.open && !_sending.contains(c.localId);
      // La versión base sale de lo que espera; la de un rechazado es vieja (el servidor siguió sin él).
      final first = s.changes.where((c) => replaced(c) && c.waiting).firstOrNull;
      final kept = s.changes.where((c) => !replaced(c)).toList();
      if (s.items.length + kept.where((c) => c.waiting).length >= kMaxPendingMovements) return s;
      added = true;
      final now = ref.read(clockProvider)();
      return s.copyWith(
        changes: [
          ...kept,
          PendingChange(
            op: 'delete',
            localId: MovementSaver.newLocalId(),
            serverId: from.id,
            updatedAt: now,
            since: first?.since ?? _since(from),
            name: first?.name ?? from.description,
            preview: from,
            queuedAt: now,
          ),
        ],
      );
    });
    return ok && added;
  }

  /// Reintenta la cola en orden: primero los nuevos (con el mismo localId de cada uno), luego cada
  /// cambio en espera, uno por petición. Se detiene en el primer error de red, del servidor (5xx), 401,
  /// 408 o 429; otro 4xx lo saca de la cola y guarda el mensaje. Devuelve cuántos confirmó el
  /// servidor (los conflictos no cuentan). Una sola pasada a la vez.
  Future<int> retryPending() => _retrying ??= _retry().whenComplete(() => _retrying = null);

  Future<int> _retry() async {
    final owner = ref;
    final repo = ref.read(movementsRepositoryProvider);
    var done = 0;
    var resolved = 0;
    var stopped = false;
    bool fatal(int status) => status < 400 || status >= 500 || const {401, 408, 429}.contains(status);
    Future<void> reject(PendingMovement pending, String message, {bool cardDropped = false}) => _change(
      (s) => s.copyWith(
        items: s.items.where((p) => p.localId != pending.localId).toList(),
        rejected: [
          ...s.rejected,
          RejectedMovement(movement: pending, message: message, cardDropped: cardDropped),
        ],
      ),
    );

    for (final pending in (await future).items) {
      if (!owner.mounted) break;
      try {
        await repo.create(pending.input, localId: pending.localId, pendingMs: _pendingMs(pending.queuedAt));
        await remove(pending.localId);
        done++;
      } on ApiException catch (e) {
        // Sesión vencida, espera o demasiados intentos no son un rechazo del movimiento: se queda.
        var status = e.status ?? 0;
        if (fatal(status)) {
          stopped = true;
          break;
        }
        // Regla cardDropped (sync.service.js:54-72): la tarjeta elegida ya no existe. Se reenvía
        // UNA sola vez, con el MISMO localId, sin tarjeta ni cuotas; el gasto queda y la fila avisa.
        if (e.fields.containsKey('card') && pending.input.card != null) {
          try {
            await repo.create(
              _withoutCard(pending.input),
              localId: pending.localId,
              pendingMs: _pendingMs(pending.queuedAt),
            );
            await reject(pending, kCardDroppedMessage, cardDropped: true);
            done++;
            continue;
          } on ApiException catch (retryError) {
            status = retryError.status ?? 0;
            if (fatal(status)) {
              stopped = true;
              break;
            }
            await reject(pending, retryError.messageFor(fallback: ApiMessages.generic));
            continue;
          } on ContractException {
            stopped = true;
            break;
          }
        }
        await reject(pending, e.messageFor(fallback: ApiMessages.generic));
      } on ContractException {
        // Respuesta ilegible: pudo guardarse. Se queda y el próximo reintento lo confirma sin duplicar.
        stopped = true;
        break;
      }
    }

    // Después, los cambios en espera, en orden. Cada uno se vuelve a leer antes de enviarlo: pudo
    // juntarse con otro, salir o cambiar su versión base mientras se enviaba el anterior.
    final ids = stopped
        ? const <String>[]
        : [
            for (final c in (await future).changes)
              if (c.waiting) c.localId,
          ];
    for (final id in ids) {
      if (!owner.mounted) break;
      // Se lee y se marca dentro de la cola, después de lo que se está guardando: si no, un cambio que
      // se está juntando con este (el llavero tarda) saldría de la cola sin haberse enviado.
      PendingChange? next;
      await _change((s) {
        next = s.changes.where((c) => c.localId == id && c.waiting).firstOrNull;
        if (next != null) _sending.add(id);
        return s;
      });
      final c = next;
      if (c == null) continue;
      // Marcado hasta aplicar la respuesta, por lo mismo.
      try {
        SyncReply reply;
        try {
          reply = await _sync(repo, c);
        } on ApiException catch (e) {
          if (fatal(e.status ?? 0)) break;
          if (owner.mounted) await _settle(id, (c) => c.copyWith(rejected: _rejection(e)));
          continue;
        } on ContractException {
          // Respuesta ilegible: pudo aplicarse. Se queda; el reenvío lo reconoce (abajo).
          break;
        }
        // Una respuesta que llega después de cambiar de cuenta no se aplica: la entrada sigue para su dueño.
        if (!owner.mounted) break;
        // Si se perdió la respuesta de un envío que sí se aplicó, el reenvío choca contra ese mismo cambio
        // (server_wins con todo lo de la edición ya puesto): no es de otro dispositivo, llegó.
        final v = reply.version;
        if (reply.resolution == 'server_wins' && v != null && c.shownIn(v)) {
          reply = SyncReply(version: v, notices: reply.notices);
        }
        // La lista toma ya lo que quedó en el servidor (como la copia local de la web): si su recarga
        // falla, la fila no vuelve a la versión de antes. Antes de sacarlo de la cola, para que no parpadee.
        if ((v != null || c.op == 'delete' || reply.resolution != null) &&
            ref.container.read(movementsControllerProvider.exists)) {
          ref.container
              .read(movementsControllerProvider.notifier)
              .put(c.serverId, v != null && !v.deleted ? v : null);
        }
        await _apply(id, c, reply);
        if (reply.resolution == null) {
          done++;
        } else {
          resolved++;
        }
      } finally {
        _sending.remove(id);
      }
    }
    if ((done > 0 || resolved > 0) && owner.mounted) afterMovementChange(ref.container);
    return done;
  }

  /// Aplica a la cola la respuesta de [c] (enviado con [id]).
  Future<void> _apply(String id, PendingChange c, SyncReply reply) {
    final version = reply.version;
    if (version != null && reply.resolution != 'server_wins') wrote(version);
    final notice = reply.notices.contains('cardDropped')
        ? kCardDroppedMessage
        : reply.notices.contains('dateClamped')
        ? kDateClampedMessage
        : null;
    return _change((s) {
      final out = <PendingChange>[];
      for (final e in s.changes) {
        if (e.localId == id) {
          if (reply.resolution != null) {
            out.add(e.copyWith(resolution: reply.resolution, removed: version == null || version.deleted));
          } else if (notice != null) {
            out.add(e.copyWith(rejected: notice, applied: true));
          }
          // Aplicado sin aviso: sale de la cola.
        } else if (e.serverId == c.serverId &&
            e.waiting &&
            reply.resolution != 'server_wins' &&
            version?.updatedAt != null) {
          // Lo que quedó en espera de ese movimiento se compara ahora contra la versión que se acaba
          // de escribir: si no, chocaría contra el propio cambio. Con server_wins no: esa versión es
          // de otro dispositivo y el cambio que espera tiene que competir con ella.
          out.add(e.copyWith(since: version!.updatedAt));
        } else {
          out.add(e);
        }
      }
      return s.copyWith(changes: out);
    });
  }

  /// Envía un cambio. Si el 422 es solo por la categoría (catálogo desactualizado), se reenvía UNA vez
  /// sin ella y la IA la sugiere (sync.js).
  static Future<SyncReply> _sync(MovementsRepository repo, PendingChange c) async {
    Future<SyncReply> send(Map<String, dynamic>? changes) => repo.syncChange(
      op: c.op,
      localId: c.localId,
      serverId: c.serverId,
      updatedAt: c.updatedAt,
      since: c.since,
      changes: changes,
    );
    try {
      return await send(c.changes);
    } on ApiException catch (e) {
      final onlyCategory =
          e.status == 422 &&
          e.fields.isNotEmpty &&
          e.fields.keys.every((f) => f.endsWith('.transaction.category'));
      if (!onlyCategory || c.changes?['category'] == null) rethrow;
      return send({...c.changes!, 'category': null});
    }
  }

  Future<void> _settle(String localId, PendingChange Function(PendingChange c) change) =>
      _change((s) => s.copyWith(changes: [for (final c in s.changes) c.localId == localId ? change(c) : c]));

  /// El motivo como en la web: `<campo>: <problema>` (o el mensaje del servidor).
  String _rejection(ApiException e) {
    final first = e.fields.entries.firstOrNull;
    if (first == null) return e.messageFor(fallback: ApiMessages.generic);
    final label = _fieldLabels[first.key.split('.').last];
    return '${label == null ? first.key : ref.read(trProvider)(label)}: ${first.value}';
  }

  /// El mismo movimiento sin tarjeta ni cuotas, para la regla cardDropped.
  /// Cuánto lleva [queuedAt] en la cola, medido con el mismo reloj del teléfono (su desfase no
  /// importa). Acotado a lo que acepta el servidor: 0 a 180 días.
  int _pendingMs(DateTime queuedAt) => ref
      .read(clockProvider)()
      .difference(queuedAt)
      .inMilliseconds
      .clamp(0, const Duration(days: 180).inMilliseconds);

  static MovementInput _withoutCard(MovementInput input) => MovementInput(
    type: input.type,
    amount: input.amount,
    description: input.description,
    date: input.date,
    category: input.category,
    emotion: input.emotion,
    kakeibo: input.kakeibo,
    original: input.original,
  );
}

final pendingMovementsProvider = AsyncNotifierProvider<PendingMovements, PendingState>(PendingMovements.new);

/// Lo que cambia tras guardar, editar o borrar: la lista, el detalle, todo el Inicio y Mi plata (la plata
/// del perfil sale de los movimientos).
void afterMovementChange(ProviderContainer container) {
  if (container.read(movementsControllerProvider.exists)) {
    unawaited(container.read(movementsControllerProvider.notifier).refresh());
  }
  container.invalidate(movementDetailProvider);
  // Si los nombres de las categorías fallaron sin señal, se vuelven a pedir: si no, las filas muestran la
  // clave («otros» en vez de «Otros»; se vio en un teléfono real tras el modo avión).
  final categories = movementCategoriesProvider(container.read(accountProvider));
  if (container.read(categories.exists) && container.read(categories).hasError) {
    container.invalidate(categories);
  }
  // Una compra con tarjeta cambia lo usado de esa tarjeta (y el servidor lo recalcula).
  container.invalidate(cardsProvider);
  container.invalidate(cardDetailProvider);
  afterMoneyChange(container);
}

/// Guarda, edita y borra movimientos.
class MovementSaver {
  MovementSaver(this._ref);
  final Ref _ref;

  static final _random = math.Random.secure();

  /// 'm-' + 128 bits al azar en hexadecimal. Uno por movimiento nuevo: el formulario lo genera al
  /// abrirse y lo reusa en cada reintento del mismo borrador.
  static String newLocalId() =>
      'm-${List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';

  MovementsRepository get _repo => _ref.read(movementsRepositoryProvider);
  PendingMovements get _queue => _ref.read(pendingMovementsProvider.notifier);
  Future<PendingState> get _pending => _ref.read(pendingMovementsProvider.future);

  /// Solo un movimiento con su versión del servidor (`updatedAt`) puede esperar en la cola. Un nuevo
  /// que aún no subió no la tiene: reenviarlo con su localId devolvería lo que el servidor ya tenía y
  /// la edición se perdería en silencio. La demostración nunca encola.
  bool _queueable(Movement? from) => from?.updatedAt != null && !_repo.isDemo;

  bool _waiting(PendingState s, String id) => s.changes.any((c) => c.serverId == id && c.waiting);

  /// Crea con el localId que el formulario guarda ([newLocalId]). Sin conexión (o si se venció la
  /// espera) queda en la cola y devuelve el movimiento con `pending: true`. Si la cola no lo acepta,
  /// o el servidor lo rechaza, lanza el error. [cardName] y [cardLast4]: la etiqueta de la tarjeta
  /// de `input.card`, para que el pendiente se vea con su tarjeta. Lo del invitado siempre va a la cola.
  Future<Movement> create(
    MovementInput input, {
    required String localId,
    String? cardName,
    String? cardLast4,
  }) async {
    final owner = _ref.read(accountProvider)?.user.id;
    final Movement created;
    try {
      created = await _repo.create(input, localId: localId);
    } on ApiException catch (e) {
      // Si la cuenta cambió mientras iba el envío, no se mete en la cola de la otra persona.
      final offline = e.isNetwork || e.code == ApiCodes.guestNoBackend;
      if (!offline || _ref.read(accountProvider)?.user.id != owner) rethrow;
      if (!await _queue.enqueue(localId, input, cardName: cardName, cardLast4: cardLast4)) rethrow;
      return PendingMovement(
        localId: localId,
        input: input,
        queuedAt: _ref.read(clockProvider)(),
        cardName: cardName,
        cardLast4: cardLast4,
      ).toMovement();
    }
    // Si este borrador estaba en la cola, ya llegó.
    await _queue.remove(localId);
    afterMovementChange(_ref.container);
    return created;
  }

  /// Edita [id]. Con [from] (la versión que se editó), manda solo lo que cambió. Sin conexión, y si
  /// [from] trae su versión del servidor, queda en la cola y devuelve cómo se verá, con `pending:
  /// true`; si no cabe, o el cambio está vacío, sale el error de red.
  Future<Movement> update(String id, MovementInput input, {Movement? from}) async {
    if (_queueable(from) && _waiting(await _pending, id)) {
      // Primero lo que ya esperaba de este movimiento: respeta el orden y no choca contra sí mismo.
      await _queue.retryPending();
      // Sigue esperando: el cambio nuevo va detrás, en la misma entrada (un PUT directo lo adelantaría).
      if (_waiting(await _pending, id)) {
        return await _enqueueUpdate(from!, input) ?? (throw const ApiException(code: ApiCodes.network));
      }
    }
    // Se editó sobre la vista previa de un cambio que el servidor rechazó (lo que se ve trae lo suyo): allá
    // no está, así que va todo (solo lo distinto a la vista previa perdería, en silencio, lo del rechazado).
    // Por contenido, no por `pending`: la vista previa leída del disco no lo trae.
    bool rejected(PendingChange c) => c.serverId == id && c.open && !c.waiting && c.shownIn(from!);
    final whole = from != null && (await _pending).changes.any(rejected);
    final owner = _ref.read(accountProvider)?.user.id;
    final Movement updated;
    try {
      updated = await _repo.update(id, input, from: whole ? null : from);
    } on ApiException catch (e) {
      if (!e.isNetwork || !_queueable(from) || _ref.read(accountProvider)?.user.id != owner) rethrow;
      final queued = await _enqueueUpdate(from!, input, whole: whole);
      if (queued == null) rethrow;
      return queued;
    }
    // Con todo enviado, ese rechazado ya llegó. Si no, se queda hasta «Descartar» (como la web).
    if (whole) await _queue.drop(rejected);
    _queue.wrote(updated);
    afterMovementChange(_ref.container);
    return updated;
  }

  /// null si no se encoló (cambio vacío, tope o cola ilegible). Sin [afterMovementChange]: sin red, el
  /// Inicio y Mi plata quedarían en error; la lista y el detalle escuchan la cola. Con [whole], el
  /// cambio lleva todo el formulario.
  Future<Movement?> _enqueueUpdate(Movement from, MovementInput input, {bool whole = false}) async {
    final changes = whole ? input.toJson(update: true) : input.changesFrom(from);
    // Vacío, el servidor respondería 422 «Envía al menos un campo».
    if (changes.isEmpty) return null;
    final preview = _preview(from, input, changes);
    return await _queue.queueUpdate(from, changes, preview) ? preview : null;
  }

  /// [from] con lo escrito. El origen cambia solo si cambió la categoría (queueUpdate de la web): sin
  /// ella la IA la sugiere al sincronizar y mientras tanto se ve «Sin clasificar».
  Movement _preview(Movement from, MovementInput input, Map<String, dynamic> changes) {
    final cardChanged = changes.containsKey('card');
    final card = !cardChanged || input.card == null
        ? null
        : _ref
              .read(cardsProvider(_ref.read(accountProvider)))
              .value
              ?.where((c) => c.id == input.card)
              .firstOrNull;
    return Movement(
      id: from.id,
      localId: from.localId,
      type: input.type,
      amount: input.amount,
      description: input.description,
      category: input.category,
      source: changes.containsKey('category')
          ? (input.category == null ? 'sin_clasificar' : 'manual')
          : from.source,
      date: input.date,
      createdAt: from.createdAt,
      updatedAt: from.updatedAt,
      pending: true,
      card: !cardChanged
          ? from.card
          : input.card == null
          ? null
          : MovementCard(id: input.card!, name: card?.name ?? '', last4: card?.last4 ?? '', deleted: false),
      installments: input.installments,
      emotion: input.emotion,
      kakeibo: input.kakeibo,
      original: input.original,
      link: from.link, // Sigue vinculado: sin borrar ni cambiar su plata aunque esté en espera.
    );
  }

  /// Borra [id]. Devuelve true si quedó en la cola (sin conexión, y [from] trae su versión del
  /// servidor). Un 404 cuenta como borrado: el borrado del servidor es lógico y un reintento, tras
  /// perder la respuesta del primero, recibe 404 aunque sí se borró.
  Future<bool> delete(String id, {Movement? from}) async {
    if (_queueable(from)) {
      final s = await _pending;
      if (s.changes.any((c) => c.serverId == id && c.op == 'delete' && c.waiting)) return true;
      // Primero la edición que esperaba: si no, llegaría después del borrado como un conflicto falso.
      if (_waiting(s, id)) await _queue.retryPending();
    }
    final owner = _ref.read(accountProvider)?.user.id;
    try {
      await _repo.delete(id);
    } on ApiException catch (e) {
      if (e.status != 404) {
        if (!e.isNetwork || !_queueable(from) || _ref.read(accountProvider)?.user.id != owner) rethrow;
        if (!await _queue.queueDelete(from!)) rethrow;
        return true;
      }
    }
    // Ya no existe: lo abierto de este movimiento (en espera o rechazado) no tiene a dónde llegar.
    await _queue.drop((c) => c.serverId == id && c.open);
    afterMovementChange(_ref.container);
    return false;
  }
}

final movementSaverProvider = Provider<MovementSaver>(MovementSaver.new);
