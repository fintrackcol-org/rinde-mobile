import 'package:flutter/foundation.dart' show LocalKey, VoidCallback;
import 'package:go_router/go_router.dart';

import 'analytics.dart';

/// Las rutas donde el catálogo (E0-8 §2.1) no usa el nombre que daría la regla general.
const _excepciones = {
  '/app': 'inicio',
  '/app/vacas/unirse/:code': 'vacas_unirse',
  '/app/transacciones/:id/editar': 'transacciones_editar',
};

/// El valor de `pantalla` para la PLANTILLA de una ruta (`/app/metas/:id`, nunca `/app/metas/123`):
/// se quita `/app/`, `/` y `-` pasan a `_` y todo id pasa a `detalle`. Null si no está en [pantallas]:
/// esa pantalla no se registra.
String? pantallaDeRuta(String plantilla) {
  final nombre =
      _excepciones[plantilla] ??
      (plantilla.startsWith('/app/')
          ? plantilla
                .substring('/app/'.length)
                .split('/')
                .map((parte) => parte.startsWith(':') ? 'detalle' : parte.replaceAll('-', '_'))
                .join('_')
          : null);
  return pantallas.contains(nombre) ? nombre : null;
}

/// Registra cada cambio de pantalla de [router] (catálogo §5.5). Volver atrás también cuenta: la persona
/// ve otra vez esa pantalla. Cambiar solo la consulta (`?lado=`) o abrir una hoja no cuenta.
/// Devuelve cómo dejar de escuchar.
VoidCallback watchScreens(GoRouter router, Analytics analytics) {
  final delegate = router.routerDelegate;
  (LocalKey, String)? anterior;

  void alCambiar() {
    final actual = delegate.currentConfiguration.lastOrNull;
    // No se comparan los RouteMatch: al refrescarse la sesión, go_router rehace los de push y la misma
    // pantalla contaría dos veces.
    final visible = actual == null ? null : (actual.pageKey, actual.matchedLocation);
    if (visible == anterior) return;
    anterior = visible;
    // Lo abierto con push trae su propia plantilla; la de la lista es la de la pantalla de abajo.
    final plantilla = actual is ImperativeRouteMatch
        ? actual.matches.fullPath
        : delegate.currentConfiguration.fullPath;
    final pantalla = pantallaDeRuta(plantilla);
    if (pantalla != null) analytics.screen(pantalla);
  }

  delegate.addListener(alCambiar);
  return () => delegate.removeListener(alCambiar);
}
