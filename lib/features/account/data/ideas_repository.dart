import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../auth/application/session_controller.dart';
import '../../home/data/home_models.dart' show readList, readMap;
import 'demo_account_repository.dart' show demoIdeasRepositoryProvider;

/// Una idea pública de «Lo que viene» (ideasService.js). [status]: `planeada`, `en_progreso` o `lista`.
class Idea {
  const Idea({
    required this.id,
    required this.title,
    required this.status,
    required this.votes,
    required this.voted,
  });

  factory Idea.fromJson(Object? data) {
    final json = readMap(data);
    return Idea(
      id: '${json['id']}',
      title: json['title'] is String ? json['title'] as String : '',
      status: json['status'] is String ? json['status'] as String : 'planeada',
      votes: json['votes'] is num ? (json['votes'] as num).toInt() : 0,
      voted: json['voted'] == true,
    );
  }

  final String id;
  final String title;
  final String status;
  final int votes;
  final bool voted;

  Idea withVote(bool on) =>
      Idea(id: id, title: title, status: status, votes: votes + (on == voted ? 0 : (on ? 1 : -1)), voted: on);
}

/// GET /ideas: lo que viene y lo que ya está disponible, en el orden del servidor.
class IdeasBoard {
  const IdeasBoard({required this.upcoming, required this.done});

  factory IdeasBoard.fromJson(Object? data) {
    final json = readMap(data);
    return IdeasBoard(
      upcoming: [for (final i in readList(json['upcoming'])) Idea.fromJson(i)],
      done: [for (final i in readList(json['done'])) Idea.fromJson(i)],
    );
  }

  final List<Idea> upcoming;
  final List<Idea> done;
}

/// Mismo límite que la API (isValidIdea de Roadmap.jsx).
const minIdeaLength = 5;
const maxIdeaLength = 120;
bool isValidIdea(String text) => text.trim().length >= minIdeaLength && text.trim().length <= maxIdeaLength;

/// «Lo que viene» en el servidor (FT-0026). El panel del equipo (`/ideas/admin`) no se porta.
/// - [ApiIdeasRepository]: la real.
/// - `DemoIdeasRepository`: MODO DEMOSTRACIÓN, en memoria y sin red.
abstract interface class IdeasRepository {
  /// GET /ideas.
  Future<IdeasBoard> list();

  /// POST /ideas {title}: queda en revisión hasta que el equipo la publique (no sale en [list]).
  Future<void> send(String title);

  /// POST /ideas/:id/vote o DELETE /ideas/:id/vote. Los dos se pueden repetir: votar dos veces deja un
  /// solo voto y quitar uno que no estaba no falla.
  Future<void> setVote(String id, bool voted);
}

class ApiIdeasRepository implements IdeasRepository {
  ApiIdeasRepository(this._api);
  final ApiClient _api;

  String _vote(String id) => '/ideas/${Uri.encodeComponent(id)}/vote';

  @override
  Future<IdeasBoard> list() async => IdeasBoard.fromJson(await _api.get('/ideas'));

  @override
  Future<void> send(String title) => _api.post('/ideas', body: {'title': title}, auth: true);

  @override
  Future<void> setVote(String id, bool voted) =>
      voted ? _api.post(_vote(id), auth: true) : _api.delete(_vote(id));
}

/// Una sesión demo nunca usa la API.
final ideasRepositoryProvider = Provider<IdeasRepository>((ref) {
  final session = ref.watch(accountProvider);
  if (session != null && session.demo) return ref.watch(demoIdeasRepositoryProvider(session.user.id));
  return ApiIdeasRepository(ref.watch(apiClientProvider));
});
