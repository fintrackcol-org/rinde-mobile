import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rinde_mobile/app/router.dart';
import 'package:rinde_mobile/core/analytics/analytics.dart';
import 'package:rinde_mobile/core/analytics/screen_observer.dart';

import '../../support/fake_analytics.dart';

/// Rutas de /app que a propósito no se registran: «Guardar en mi cuenta» solo la ve el invitado.
const _sinRegistro = {'/app/guardar'};

/// Un router con las plantillas de la app y pantallas vacías: aquí solo importa la navegación.
Future<GoRouter> _pump(WidgetTester tester, Analytics analytics) async =>
    (await _pumpConCierre(tester, analytics)).$1;

Future<(GoRouter, VoidCallback)> _pumpConCierre(WidgetTester tester, Analytics analytics) async {
  GoRoute ruta(String path) => GoRoute(path: path, builder: (_, _) => const SizedBox());
  final router = GoRouter(
    initialLocation: '/login',
    errorBuilder: (_, _) => const SizedBox(),
    routes: [
      for (final p in [
        '/login',
        '/bienvenida',
        '/app',
        '/app/guardar',
        '/app/planear',
        '/app/cuentas',
        '/app/vacas/unirse/:code',
        '/app/metas/:id',
        '/app/lecciones/:id',
      ])
        ruta(p),
    ],
  );
  addTearDown(router.dispose);
  final stop = watchScreens(router, analytics);
  addTearDown(stop);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Router.withConfig(config: router),
    ),
  );
  await tester.pumpAndSettle();
  return (router, stop);
}

List<Object?> _vistas(FakeSink sink) => [for (final e in sink.events) e.$2['pantalla']];

void main() {
  test('la plantilla se convierte con la regla del catálogo', () {
    for (final MapEntry(key: plantilla, value: pantalla) in {
      '/app': 'inicio',
      '/app/lo-que-viene': 'lo_que_viene',
      '/app/mi-plata/pagos': 'mi_plata_pagos',
      '/app/bienvenida/preguntas': 'bienvenida_preguntas',
      '/app/lecciones/:id': 'lecciones_detalle',
      '/app/metas/:id': 'metas_detalle',
      '/app/presupuestos/:category': 'presupuestos_detalle',
      '/app/cuentas/abonos': 'cuentas_abonos',
      '/app/vacas/unirse/:code': 'vacas_unirse',
      '/app/transacciones/:id/editar': 'transacciones_editar',
    }.entries) {
      expect(pantallaDeRuta(plantilla), pantalla, reason: plantilla);
    }
  });

  test('sin sesión, desconocida o con un id de verdad: no da nada', () {
    for (final ruta in [
      '',
      '/',
      '/arranque',
      '/bienvenida',
      '/bienvenida/preguntas',
      '/login',
      '/registro',
      '/recuperar',
      '/application',
      '/app/',
      '/app/guardar',
      '/app/no-existe',
      '/app/metas/3f2a-91',
      '/app/lecciones/L05',
    ]) {
      expect(pantallaDeRuta(ruta), isNull, reason: ruta);
    }
  });

  test('cada ruta de /app está en `pantallas` y cada valor de `pantallas` tiene su ruta', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final plantillas = [
      for (final r in container.read(routerProvider).configuration.routes.cast<GoRoute>()) r.path,
    ];
    final registradas = <String>{};
    for (final p in plantillas) {
      final pantalla = pantallaDeRuta(p);
      final debe = (p == '/app' || p.startsWith('/app/')) && !_sinRegistro.contains(p);
      expect(
        pantalla,
        debe ? isNotNull : isNull,
        reason: '$p: una ruta nueva de /app va en `pantallas` y en el catálogo §2.1',
      );
      if (pantalla != null) expect(registradas.add(pantalla), isTrue, reason: 'dos rutas dan $pantalla');
    }
    expect(registradas, pantallas);
  });

  testWidgets('encendida: cada cambio manda su pantalla, sin ids ni consulta', (tester) async {
    final sink = FakeSink();
    final analytics = layer(sink, strict: true);
    await analytics.setEnabled(true);
    final router = await _pump(tester, analytics);
    expect(_vistas(sink), isEmpty, reason: '/login no se registra');

    Future<void> ir(void Function() navegar) async {
      navegar();
      await tester.pumpAndSettle();
    }

    await ir(() => router.go('/app'));
    await ir(() => router.go('/app/cuentas?lado=debo'));
    await ir(() => router.go('/app/cuentas?lado=me-deben')); // la misma pantalla
    await ir(() => router.go('/app/planear'));
    await ir(() => unawaited(router.push('/app/metas/meta-secreta')));
    await ir(() => unawaited(router.push('/app/metas/otra-meta'))); // otra meta: otra pantalla
    await ir(router.pop);
    await ir(() => unawaited(router.push('/app/lecciones/L05')));
    await ir(router.refresh); // la sesión cambió, la pantalla no
    await ir(() => router.go('/app/guardar'));
    await ir(() => router.go('/app/no-existe'));
    await ir(() => router.go('/app/vacas/unirse/K7M2QX'));
    await ir(() => router.go('/login'));

    expect(_vistas(sink), [
      'inicio', 'cuentas', 'planear', 'metas_detalle', 'metas_detalle', 'metas_detalle', //
      'lecciones_detalle', 'vacas_unirse',
    ]);
    for (final (nombre, parametros) in sink.events) {
      expect(nombre, 'screen_view');
      expect(parametros.keys, unorderedEquals(['ambiente', 'plataforma', 'version_app', 'pantalla']));
    }
    final todo = sink.events.toString();
    for (final privado in ['secreta', 'otra-meta', 'L05', 'K7M2QX', 'lado', 'debo']) {
      expect(todo, isNot(contains(privado)));
    }
  });

  testWidgets('otro id, o la misma ruta encima, es otra pantalla', (tester) async {
    final sink = FakeSink();
    final analytics = layer(sink, strict: true);
    await analytics.setEnabled(true);
    final router = await _pump(tester, analytics);
    router.go('/app/metas/1');
    await tester.pumpAndSettle();
    router.go('/app/metas/2');
    await tester.pumpAndSettle();
    expect(_vistas(sink), ['metas_detalle', 'metas_detalle']);
    unawaited(router.push('/app/metas/2'));
    await tester.pumpAndSettle();
    expect(_vistas(sink), hasLength(3));
  });

  testWidgets('al dejar de escuchar no registra más', (tester) async {
    final sink = FakeSink();
    final analytics = layer(sink, strict: true);
    await analytics.setEnabled(true);
    final (router, stop) = await _pumpConCierre(tester, analytics);
    router.go('/app');
    await tester.pumpAndSettle();
    stop();
    router.go('/app/planear');
    await tester.pumpAndSettle();
    expect(_vistas(sink), ['inicio']);
  });

  testWidgets('apagada no llega nada a Firebase, ni después al encenderla', (tester) async {
    final sink = FakeSink();
    final analytics = layer(sink);
    final router = await _pump(tester, analytics);
    router.go('/app');
    await tester.pumpAndSettle();
    router.go('/app/planear');
    await tester.pumpAndSettle();
    expect(sink.events, isEmpty);

    await analytics.setEnabled(true);
    await tester.pumpAndSettle();
    expect(sink.events, isEmpty);
  });
}
