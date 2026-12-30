import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/region/money_text.dart';
import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/application/home_providers.dart' show clockProvider;
import '../../home/domain/home_dates.dart' show isoDay;
import '../../movements/application/movement_saver.dart' show PendingMovement, pendingStoreProvider;
import '../../movements/data/json_list_store.dart';
import '../../onboarding/data/draft_store.dart';
import '../../onboarding/domain/commitments.dart';
import '../../onboarding/domain/guest_plan.dart';
import '../../onboarding/domain/onboarding_draft.dart';

/// Lo más viejo que acepta el servidor en `pendingMs` y en `createdOn` (contrato B04-1 §2.5).
final _maxPendingMs = const Duration(days: 180).inMilliseconds;
const _maxCreatedDays = 31;

/// Lo que se separan un movimiento y el saldo al enviarlos, para que una demora no los cambie de orden
/// (contrato B04-1 §2.5).
final _marginMs = const Duration(minutes: 2).inMilliseconds;

/// Cuerpo de POST /liquidity/free/guest: solo los campos de la tabla del contrato B04-1 §5.6, nunca el
/// borrador entero. El saldo va como lo escribió la persona y los gastos aparte: la app no suma ni resta.
Map<String, dynamic> guestPlanBody(OnboardingDraft draft, List<PendingMovement> movements, DateTime now) {
  final today = bogotaDay(now);
  final day = DateTime.parse(today);
  final oldest = isoDay(DateTime(day.year, day.month, day.day - _maxCreatedDays));
  String createdOn(CommitmentItem item) {
    final on = item.createdOn ?? today;
    if (on.compareTo(today) > 0) return today;
    return on.compareTo(oldest) < 0 ? oldest : on;
  }

  int limit(int ms) => ms.clamp(0, _maxPendingMs);
  final balance = moneyValue(draft.balance);
  final saidAt = draft.balanceSaidAt ?? now;
  final balanceMs = limit(now.difference(saidAt).inMilliseconds);
  int pendingMs(DateTime at) {
    final age = now.difference(at).inMilliseconds;
    return limit(
      at.isBefore(saidAt) ? math.max(age, balanceMs + _marginMs) : math.min(age, balanceMs - _marginMs),
    );
  }

  final read = readCommitments(draft.items);
  if (read.problem != null) throw const ContractException('Hay un pago sin completar');
  // Van los que cambian la plata (anotados después del saldo) y los que dicen si un pago ya se hizo (con
  // fecha desde el día 1 del mes anterior).
  final windowStart = isoDay(DateTime(day.year, day.month - 1));
  return {
    'balance': balance,
    if (balance != null) 'balancePendingMs': balanceMs,
    'commitments': [
      for (final (i, c) in read.commitments.indexed) {...c, 'createdOn': createdOn(draft.items[i])},
    ],
    'sources': draft.apiSources(),
    'debts': ?draft.debts,
    ...draft.answers,
    if (balance != null)
      'expenses': [
        for (final m in movements)
          if (!m.queuedAt.isBefore(saidAt) || m.input.date.compareTo(windowStart) >= 0)
            {
              'type': m.input.type.wire,
              'amount': m.input.amount,
              'date': m.input.date,
              'description': m.input.description,
              'category': m.input.category,
              'pendingMs': pendingMs(m.queuedAt),
            },
      ],
  };
}

/// La cifra de quien usa la app sin cuenta: junta el borrador y lo anotado en el celular y se la pide al
/// servidor, que no guarda nada.
class GuestRepository {
  GuestRepository(this._api, this._queue, this._now);
  final ApiClient _api;
  final JsonListStore _queue;
  final DateTime Function() _now;

  Future<GuestPlan> plan(OnboardingDraft draft) async {
    final now = _now();
    // Con un saldo muy viejo no se calcula: se pide el de hoy (contrato B04-1, DB23).
    if (draft.balanceExpired(now)) return const GuestPlan.withoutBalance();
    final queue = await _queue.read(anonDraftId);
    // Sin todos los gastos la cifra saldría más alta de lo que es: mejor ninguna.
    if (queue == null) throw const ContractException('No se pudo leer lo anotado');
    final body = guestPlanBody(draft, queue.map(PendingMovement.fromJson).toList(), now);
    return GuestPlan.fromJson(await _api.post('/liquidity/free/guest', body: body));
  }
}

final guestRepositoryProvider = Provider<GuestRepository>(
  (ref) => GuestRepository(
    ref.watch(apiClientProvider),
    ref.watch(pendingStoreProvider),
    ref.watch(clockProvider),
  ),
);
