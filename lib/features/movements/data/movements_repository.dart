import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/data/home_models.dart' show readMap;
import '../domain/movement.dart';
import 'demo_movements_repository.dart';

/// Movimientos en el servidor (los mismos endpoints que transactionService.js de la web).
/// - [ApiMovementsRepository]: la real.
/// - `DemoMovementsRepository`: MODO DEMOSTRACIÓN, guarda en el teléfono y nunca sale a la red.
///
/// No hay `parse(texto)`: la barra rápida de la web interpreta el texto en el navegador
/// (lib/voiceEntry.js); el backend no tiene un endpoint para eso.
abstract interface class MovementsRepository {
  bool get isDemo;

  /// GET /transactions con filtros, del más reciente al más antiguo.
  Future<MovementPage> list(MovementQuery q);

  /// GET /transactions/:id. 404 `NOT_FOUND` si no existe, se borró o es de otro usuario.
  Future<Movement> get(String id);

  /// POST /transactions con `localId`: el servidor devuelve el mismo movimiento si ya lo recibió.
  /// [pendingMs]: cuánto esperó en la cola del teléfono. Con él, Mi plata lo cuenta desde cuando se
  /// anotó y no desde cuando llegó (RIN-011).
  Future<Movement> create(MovementInput input, {required String localId, int? pendingMs});

  /// PUT /transactions/:id con el estado completo del formulario.
  /// Con [from], solo lo que cambió (lo que no se tocó no se vuelve a decidir en el servidor).
  Future<Movement> update(String id, MovementInput input, {Movement? from});

  /// DELETE /transactions/:id (borrado lógico).
  Future<void> delete(String id);

  /// POST /sync/batch con UNA operación `update` ([changes]: solo lo cambiado) o `delete`, hecha sin
  /// conexión. `lastSyncedAt` = [since]: el servidor solo la cuenta como conflicto si alguien cambió el
  /// movimiento después de esa versión, y entonces gana el cambio más reciente (sync.service.js).
  Future<SyncReply> syncChange({
    required String op,
    required String localId,
    required String serverId,
    required DateTime updatedAt,
    required DateTime since,
    Map<String, dynamic>? changes,
  });

  /// GET /categories.
  Future<CategoryLists> categories();
}

class ApiMovementsRepository implements MovementsRepository {
  ApiMovementsRepository(this._api);
  final ApiClient _api;

  @override
  bool get isDemo => false;

  String _path(String id) => '/transactions/${Uri.encodeComponent(id)}';

  @override
  Future<MovementPage> list(MovementQuery q) async =>
      MovementPage.fromJson(await _api.get('/transactions', query: q.toParams()));

  @override
  Future<Movement> get(String id) async => Movement.fromJson(await _api.get(_path(id)));

  // POST y PUT responden `{ transaction, alert }`; la alerta de presupuesto no se lee todavía.
  @override
  Future<Movement> create(MovementInput input, {required String localId, int? pendingMs}) async =>
      Movement.fromJson(
        readMap(
          await _api.post(
            '/transactions',
            body: {...input.toJson(), 'localId': localId, 'pendingMs': ?pendingMs},
            auth: true,
          ),
        )['transaction'],
      );

  @override
  Future<Movement> update(String id, MovementInput input, {Movement? from}) async => Movement.fromJson(
    readMap(
      await _api.put(_path(id), body: from == null ? input.toJson(update: true) : input.changesFrom(from)),
    )['transaction'],
  );

  @override
  Future<void> delete(String id) async {
    // ApiClient no trae delete: mismo manejo de errores que sus otros verbos.
    try {
      await _api.authed.delete<dynamic>(_path(id));
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  @override
  Future<SyncReply> syncChange({
    required String op,
    required String localId,
    required String serverId,
    required DateTime updatedAt,
    required DateTime since,
    Map<String, dynamic>? changes,
  }) async {
    // shortcut: `serverChanges` trae todo lo cambiado desde [since] y la app no lo usa; si pesa, pedir al
    // backend una opción para no mandarlo.
    final json = readMap(
      await _api.post(
        '/sync/batch',
        body: {
          'lastSyncedAt': _wireTime(since),
          'operations': [
            {
              'op': op,
              'localId': localId,
              'serverId': serverId,
              'updatedAt': _wireTime(updatedAt),
              'transaction': ?changes,
            },
          ],
        },
        auth: true,
      ),
    );
    return SyncReply.fromJson(json, localId);
  }

  @override
  Future<CategoryLists> categories() async => CategoryLists.fromJson(await _api.get('/categories'));
}

/// ISO 8601 en UTC con milisegundos, la precisión con que el servidor compara las horas.
String _wireTime(DateTime time) =>
    DateTime.fromMillisecondsSinceEpoch(time.millisecondsSinceEpoch, isUtc: true).toIso8601String();

/// Cómo quedó UNA operación de POST /sync/batch.
class SyncReply {
  const SyncReply({this.resolution, this.version, this.notices = const []});

  /// La parte de la respuesta que es de [localId] (`synced`, `conflicts` y `notices`).
  factory SyncReply.fromJson(Map<String, dynamic> json, String localId) {
    final synced = json['synced'], conflicts = json['conflicts'], notices = json['notices'];
    if (synced is! List || conflicts is! List) throw const ContractException('Falta "synced" o "conflicts"');
    bool mine(Object? e) => e is Map && e['localId'] == localId;
    Movement? read(Object? raw) => raw == null ? null : Movement.fromJson(raw);
    final codes = [
      if (notices is List)
        for (final n in notices)
          if (mine(n) && n['code'] is String) n['code'] as String,
    ];
    if (synced.where(mine).firstOrNull case final Map s) {
      return SyncReply(version: read(s['transaction']), notices: codes);
    }
    if (conflicts.where(mine).firstOrNull case final Map c) {
      final resolution = c['resolution'];
      if (resolution != 'server_wins' && resolution != 'client_wins') {
        throw const ContractException('"resolution" no es server_wins ni client_wins');
      }
      return SyncReply(resolution: resolution as String, version: read(c['serverVersion']), notices: codes);
    }
    throw const ContractException('La operación no volvió en "synced" ni en "conflicts"');
  }

  /// null: se aplicó sin conflicto. `server_wins` (no se aplicó) o `client_wins` (se aplicó encima de
  /// un cambio de otro dispositivo).
  final String? resolution;

  /// La versión que quedó en el servidor (`synced.transaction` o `conflict.serverVersion`); null si ya
  /// no existe o si fue un borrado sin conflicto.
  final Movement? version;

  /// Ajustes con aviso: `cardDropped` (la tarjeta ya no existe) o `dateClamped` (fecha futura → hoy).
  final List<String> notices;
}

/// El invitado no tiene nada en el servidor: lo suyo es la cola de este celular, que la lista ya junta. Todo
/// lo demás lo rechaza ApiClient sin salir del teléfono.
class _GuestMovementsRepository extends ApiMovementsRepository {
  _GuestMovementsRepository(super.api);

  @override
  Future<MovementPage> list(MovementQuery q) async =>
      MovementPage(items: const [], page: 1, pageSize: q.pageSize, total: 0);
}

/// Elige la implementación según la sesión: una sesión demo nunca usa la API.
final movementsRepositoryProvider = Provider<MovementsRepository>((ref) {
  final session = ref.watch(accountProvider);
  if (session != null && session.demo) return ref.watch(demoMovementsRepositoryProvider(session.user.id));
  final api = ref.watch(apiClientProvider);
  return session?.guest ?? false ? _GuestMovementsRepository(api) : ApiMovementsRepository(api);
});
