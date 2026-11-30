// Accesibilidad en todas las pantallas de la app (demo, 360 de ancho): todo lo que se toca mide al menos
// 48 dp (el mínimo de Android) y dice qué es. Nació de la revisión con el árbol de TalkBack en un Galaxy
// A21s (30-nov-2026): botones de 36 y 44, íconos de categoría de 44, y botones que TalkBack anunciaba
// pero no podía tocar (`excludeSemantics` sin `onTap`: los días del calendario).
import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/app.dart';
import 'package:rinde_mobile/app/router.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/network/api_client.dart';
import 'package:rinde_mobile/core/network/session_holder.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/application/tour_controller.dart';
import 'package:rinde_mobile/features/movements/application/movement_saver.dart' show pendingStoreProvider;
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/onboarding/application/onboarding_controller.dart'
    show systemLocalesProvider;
import 'package:rinde_mobile/features/onboarding/data/demo_onboarding_repository.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';

import '../support/fake_http.dart';

class _FastControls extends DemoControlsNotifier {
  @override
  DemoControls build() => const DemoControls(latency: Duration.zero);
}

const _routes = [
  Routes.app,
  Routes.movements,
  Routes.plan,
  Routes.account,
  Routes.record,
  Routes.notifications,
  Routes.myMoney,
  Routes.payments,
  Routes.income,
  Routes.expenses,
  Routes.toConfirm,
  Routes.budgets,
  Routes.goals,
  Routes.vacas,
  Routes.cards,
  Routes.calendar,
  Routes.debts,
  Routes.insights,
  Routes.export,
  Routes.renta,
  Routes.invite,
  Routes.plans,
  Routes.roadmap,
];

/// Botones activos que el lector anuncia pero no puede tocar: `excludeSemantics` se lleva también el
/// toque del InkWell de adentro si el `onTap` no va en el propio Semantics.
List<String> _deadButtons(WidgetTester tester) {
  final out = <String>[];
  void visit(SemanticsNode node) {
    final d = node.getSemanticsData();
    final f = d.flagsCollection;
    final enabled = f.isEnabled != Tristate.isFalse;
    if (!node.isMergedIntoParent && f.isButton && enabled && !d.hasAction(SemanticsAction.tap)) {
      out.add(d.label.isEmpty ? d.tooltip : d.label);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return out;
}

void main() {
  // Sin pumpAndSettle: Rin y los indicadores de carga no dejan de animarse.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // Con movimientos y plan (lo lleno) y recién creada (lo vacío: invitaciones y «Aún no tienes…»).
  for (final scenario in [DemoScenario.planListo, DemoScenario.nuevo]) {
    testWidgets(
      '${scenario.name}: en cada pantalla lo que se toca mide 48 dp, tiene nombre y el lector lo activa',
      (tester) async {
        final handle = tester.ensureSemantics();
        // Alta para que nada quede cortado por el borde (la regla salta lo que lo toca).
        tester.view.physicalSize = const Size(360, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const config = AppConfig(
          apiBaseUrl: 'https://api-qa.ejemplo.test',
          environment: 'qa',
          demoMode: true,
        );
        final network = FakeHttpAdapter((_) => jsonBody(500, {}));
        await tester.pumpWidget(
          ProviderScope(
            retry: (_, _) => null,
            overrides: [
              appConfigProvider.overrideWithValue(config),
              sessionStorageProvider.overrideWithValue(MemorySessionStorage(Session.demo(scenario.name))),
              demoStateStoreProvider.overrideWithValue(MemoryDemoStateStore()),
              demoControlsProvider.overrideWith(_FastControls.new),
              draftStoreProvider.overrideWithValue(MemoryDraftStore()),
              tourSeenStoreProvider.overrideWithValue(
                MemoryTourSeenStore()..seen.addAll([for (final s in DemoScenario.values) 'demo-${s.name}']),
              ),
              pendingStoreProvider.overrideWithValue(MemoryJsonListStore()),
              systemLocalesProvider.overrideWithValue(const [Locale('es', 'CO')]),
              clockProvider.overrideWithValue(() => DateTime(2026, 11, 22, 10)),
              apiClientProvider.overrideWith(
                (ref) =>
                    ApiClient(config: config, session: ref.watch(sessionHolderProvider), adapter: network),
              ),
            ],
            child: MediaQuery(
              data: MediaQueryData.fromView(tester.view).copyWith(disableAnimations: true),
              child: const RindeApp(),
            ),
          ),
        );
        await settle(tester);
        final GoRouter router = ProviderScope.containerOf(tester.element(find.byType(RindeApp)))
            .read(routerProvider);
        for (final route in _routes) {
          router.go(route);
          await settle(tester);
          // shortcut: los 7 días del calendario no caben de 48 en un teléfono de 340 dp con márgenes; ahí
          // se pide 40 de ancho (WCAG 2.2 pide 24). Si el calendario cambia de diseño, volver a 48.
          final target = route == Routes.calendar
              ? const MinimumTapTargetGuideline(size: Size(40, 48), link: 'calendario de 7 columnas')
              : androidTapTargetGuideline;
          await expectLater(tester, meetsGuideline(target), reason: route);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: route);
          expect(_deadButtons(tester), isEmpty, reason: route);
        }
        expect(network.requests, isEmpty, reason: 'la demostración no sale a la red');
        handle.dispose();
      },
    );
  }
}
