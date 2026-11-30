import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// navigator.onLine de la web: false si el teléfono no tiene Wi-Fi ni datos. Como en el navegador,
/// tener red no asegura llegar al servidor; sirve para apagar a tiempo lo que no funcionaría.
/// Mientras no se sabe (o si el teléfono no lo dice) cuenta como en línea: nunca bloquea de más.
final onlineProvider = StreamProvider<bool>((ref) async* {
  bool online(List<ConnectivityResult> r) => r.isEmpty || r.any((x) => x != ConnectivityResult.none);
  final connectivity = Connectivity();
  try {
    yield online(await connectivity.checkConnectivity());
  } on Object {
    yield true;
  }
  yield* connectivity.onConnectivityChanged.map(online).handleError((Object _) {});
});

/// El último estado conocido; true mientras no se sabe.
bool isOnline(WidgetRef ref) => ref.watch(onlineProvider).value ?? true;
