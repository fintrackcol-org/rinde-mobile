import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/session_controller.dart';
import '../data/json_list_store.dart';
import '../domain/movement.dart';

/// Las categorías con que se anotó hace poco, por usuario y solo en este teléfono.
final recentCategoriesStoreProvider = Provider<JsonListStore>(
  (ref) => const SecureJsonListStore('rinde.categorias-recientes.'),
);

/// Cuántas recuerda por tipo: las mismas que se ven en Anotar sin abrir «Ver todas».
const kRecentCategories = 5;

/// Las últimas categorías guardadas por tipo (`gasto:comida`, `ingreso:salario`), la más reciente
/// primero. Anotar las pone delante: lo que se anota seguido queda a un toque.
class RecentCategories extends AsyncNotifier<List<String>> {
  /// false: no se pudo leer lo guardado; lo nuevo dura solo mientras la app siga abierta, para no pisar
  /// lo que no se leyó.
  bool _readable = true;

  @override
  Future<List<String>> build() async {
    final account = ref.watch(accountProvider);
    if (account == null) return const [];
    final raw = await ref.read(recentCategoriesStoreProvider).read(account.user.id);
    _readable = raw != null;
    return [
      for (final key in raw ?? const <Object?>[])
        if (key is String) key,
    ];
  }

  /// Las de [type], la más reciente primero.
  static List<String> of(List<String> all, MovementType type) {
    final prefix = '${type == MovementType.income ? 'ingreso' : 'gasto'}:';
    return [
      for (final k in all)
        if (k.startsWith(prefix)) k.substring(prefix.length),
    ];
  }

  Future<void> remember(MovementType type, String category) async {
    final account = ref.read(accountProvider);
    final List<String> current;
    try {
      current = await future;
    } on Object {
      return;
    }
    // Otra cuenta entró mientras se leía: esta categoría no es suya.
    if (account == null || !ref.mounted || ref.read(accountProvider) != account) return;
    final kind = type == MovementType.income ? 'ingreso' : 'gasto';
    final key = '$kind:$category';
    final mine = [key, ...current.where((k) => k != key && k.startsWith('$kind:'))].take(kRecentCategories);
    final next = [...mine, ...current.where((k) => !k.startsWith('$kind:'))];
    state = AsyncData(next);
    if (!_readable) return;
    try {
      await ref.read(recentCategoriesStoreProvider).write(account.user.id, next);
    } on Object {
      // Sin almacenamiento: el orden dura solo esta visita.
    }
  }
}

final recentCategoriesProvider = AsyncNotifierProvider<RecentCategories, List<String>>(RecentCategories.new);
