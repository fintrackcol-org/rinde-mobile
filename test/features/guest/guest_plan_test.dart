import 'dart:convert';

import 'package:dio/dio.dart' show RequestOptions, ResponseBody;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/network/api_client.dart';
import 'package:rinde_mobile/core/network/session_holder.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/guest/data/guest_repository.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart' show clockProvider;
import 'package:rinde_mobile/features/movements/application/movement_saver.dart';
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/onboarding/application/onboarding_controller.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_draft.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_flow.dart';
import 'package:rinde_mobile/features/onboarding/presentation/onboarding_screen.dart';

import '../../support/fake_http.dart';

const _config = AppConfig(apiBaseUrl: 'https://api-qa.ejemplo.test', environment: 'qa', guestPlan: true);
const _path = '/liquidity/free/guest';
const _minute = 60 * 1000;

/// 16 de diciembre de 2026, 10:00 en Bogotá.
final _now = DateTime.utc(2026, 12, 16, 15);

final _full = <String, Object?>{
  'v': 2,
  'country': 'CO',
  'language': 'es',
  'position': 'resumen',
  'improveFirst': 'deudas',
  'usuallyEnoughChoice': 'justo',
  'sources': [
    {'kind': 'sueldo'},
  ],
  'nextIncomeOn': '2026-12-30',
  'balance': '300000',
  'balanceSaidAt': '2026-12-16T13:30:00Z',
  'items': [_payment()],
  'paymentsReviewed': true,
};

Map<String, Object?> _payment({String amount = '180000', String? createdOn = '2026-12-16'}) => {
  'key': 'k1',
  'name': 'Cuota del celular',
  'amount': amount,
  'dayOfMonth': '18',
  'type': 'cuota',
  'createdOn': ?createdOn,
};

final _answer = <String, Object?>{
  'status': 'ok',
  'money': 300000,
  'free': 120000,
  'shortfall': 0,
  'horizonEnd': '2026-12-29',
  'deducted': {'total': 180000},
  'missing': <String>[],
  'firstStep': 'anotar',
};

OnboardingDraft _draft([Map<String, Object?> changes = const {}]) =>
    OnboardingDraft.fromJson(jsonDecode(jsonEncode({..._full, ...changes})), suggestedCountry: 'CO');

PendingMovement _expense(DateTime at, {String date = '2026-12-16', num amount = 8000}) => PendingMovement(
  localId: 'l-${at.millisecondsSinceEpoch}-$date',
  queuedAt: at,
  input: MovementInput(
    type: MovementType.expense,
    amount: amount,
    description: 'Almuerzo',
    date: date,
    category: 'Comida',
    card: 'tarjeta-1',
    emotion: 'feliz',
  ),
);

void main() {
  final said = DateTime.utc(2026, 12, 16, 13, 30);

  group('lo que se manda (contrato B04-1 §5.6)', () {
    Map<String, dynamic> body(
      Map<String, Object?> draft, [
      List<PendingMovement> movements = const [],
      DateTime? now,
    ]) => guestPlanBody(_draft(draft), movements, now ?? _now);
    List<Map<String, dynamic>> expenses(Map<String, dynamic> body) =>
        (body['expenses'] as List).cast<Map<String, dynamic>>();

    test('solo los campos de la tabla: nada más del borrador ni del gasto', () {
      final sent = body(
        {
          'guestPlan': {'savedAt': 'x'},
          'claim': {'email': 'ana@rinde.co'},
        },
        [_expense(_now.subtract(const Duration(minutes: 10)))],
      );
      expect(sent.keys, {
        'balance',
        'balancePendingMs',
        'commitments',
        'sources',
        'debts',
        'improveFirst',
        'usuallyEnough',
        'expenses',
      });
      expect((sent['balance'], sent['balancePendingMs']), (300000, 90 * _minute));
      expect(sent['debts'], ['cuotas']);
      expect((sent['improveFirst'], sent['usuallyEnough']), ('deudas', 'a_veces'));
      expect((sent['commitments'] as List).single, containsPair('createdOn', '2026-12-16'));
      expect((sent['sources'] as List).single, containsPair('payDays', [30]));
      expect(expenses(sent), [
        {
          'type': 'gasto',
          'amount': 8000,
          'date': '2026-12-16',
          'description': 'Almuerzo',
          'category': 'Comida',
          'pendingMs': 10 * _minute,
        },
      ]);
    });

    test('un gasto pegado al saldo queda del lado correcto por 2 minutos', () {
      final sent = body({}, [
        _expense(said.subtract(const Duration(seconds: 2))),
        _expense(said.add(const Duration(seconds: 2))),
      ]);
      expect(expenses(sent).map((e) => e['pendingMs']), [92 * _minute, 88 * _minute]);

      // Recién dicho el saldo: el de después no baja de 0 y sigue siendo más nuevo.
      final fresh = body({}, [
        _expense(said.add(const Duration(seconds: 1))),
      ], said.add(const Duration(seconds: 30)));
      expect((fresh['balancePendingMs'], expenses(fresh).single['pendingMs']), (30000, 0));
    });

    test('van los de después del saldo y los que tienen fecha desde el día 1 del mes anterior', () {
      final before = said.subtract(const Duration(days: 1));
      final sent = body({}, [
        _expense(before, date: '2026-10-31'),
        _expense(before, date: '2026-11-01'),
        _expense(said.add(const Duration(minutes: 5)), date: '2026-10-02'),
      ]);
      expect(expenses(sent).map((e) => e['date']), ['2026-11-01', '2026-10-02']);
    });

    test('el día en que se anotó un pago queda entre hoy y 31 días atrás', () {
      String on(String? createdOn, [DateTime? now]) =>
          ((body(
                            {
                              'items': [_payment(createdOn: createdOn)],
                            },
                            const [],
                            now,
                          )['commitments']
                          as List)
                      .single
                  as Map)['createdOn']
              as String;
      expect(on('2026-11-15'), '2026-11-15');
      expect(on('2026-11-14'), '2026-11-15');
      expect(on('2026-12-17'), '2026-12-16');
      expect(on(null), '2026-12-16');
      // A las 9 p. m. en Bogotá ya es el día siguiente en UTC.
      expect(on(null, DateTime.utc(2026, 12, 17, 2)), '2026-12-16');
    });

    test('sin saldo va null, sin hora y sin gastos: nunca 0', () {
      final sent = body({'balance': '', 'balanceSaidAt': null}, [_expense(_now)]);
      expect(sent, containsPair('balance', null));
      expect(sent.keys, isNot(anyOf(contains('balancePendingMs'), contains('expenses'))));
      expect(body({'balance': '0'})['balance'], 0);
    });
  });

  group('en pantalla', () {
    late MemoryDraftStore drafts;
    late MemoryJsonListStore queue;
    late ResponseBody Function(RequestOptions) reply;
    late FakeHttpAdapter server;

    setUp(() {
      drafts = MemoryDraftStore();
      queue = MemoryJsonListStore();
      reply = (_) => jsonBody(200, _answer);
      server = FakeHttpAdapter((options) => reply(options));
    });

    Future<OnboardingState Function()> open(
      WidgetTester tester, [
      Map<String, Object?> draft = const {},
      Session? session,
    ]) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      drafts.data['anon'] = jsonEncode({..._full, ...draft});
      final container = ProviderContainer(
        overrides: [
          appConfigProvider.overrideWithValue(_config),
          sessionStorageProvider.overrideWithValue(MemorySessionStorage(session)),
          draftStoreProvider.overrideWithValue(drafts),
          pendingStoreProvider.overrideWithValue(queue),
          systemLocalesProvider.overrideWithValue(const [Locale('es', 'CO')]),
          clockProvider.overrideWithValue(() => _now),
          apiClientProvider.overrideWith(
            (ref) => ApiClient(config: _config, session: ref.watch(sessionHolderProvider), adapter: server),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.future);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const OnboardingScreen(mode: OnboardingMode.guest),
          ),
          GoRoute(path: Routes.register, builder: (_, _) => const Text('registro falso')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: RindeTheme.light,
            routerConfig: router,
            builder: (context, child) =>
                MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return () => container.read(onboardingControllerProvider(OnboardingMode.guest));
    }

    Future<void> tap(WidgetTester tester, String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
      await tester.pump(draftWriteDelay);
    }

    Map<String, dynamic> saved() => jsonDecode(drafts.data['anon']!) as Map<String, dynamic>;
    final figure = find.text('\$\u00A0120.000');

    testWidgets('«Ver mi plan» muestra la cifra del servidor, sin sesión, y la deja en el celular', (
      tester,
    ) async {
      queue.data['anon'] = jsonEncode([_expense(_now.subtract(const Duration(minutes: 10))).toJson()]);
      await open(tester, const {}, Session.guest());
      expect(server.requests, isEmpty);
      await tap(tester, 'Ver mi plan');
      expect(figure, findsWidgets);
      final request = server.requests.single;
      expect((request.method, request.path), ('POST', _path));
      expect(request.headers.keys.map((k) => k.toLowerCase()), isNot(contains('authorization')));
      expect(((request.data as Map)['expenses'] as List).single, containsPair('amount', 8000));
      expect((saved()['guestPlan'] as Map)['savedAt'], '2026-12-16T15:00:00.000Z');
      expect(saved()['updatedAt'], '2026-12-16T15:00:00.000Z');
    });

    testWidgets('si lo guardado no se puede abrir, lo dice y «Empezar de nuevo» abre las preguntas', (
      tester,
    ) async {
      final state = await open(tester, {'v': 3});
      expect(find.text('No pudimos abrir lo que tenías guardado'), findsOneWidget);
      expect(find.text('Ver mi plan'), findsNothing);
      await tap(tester, 'Empezar de nuevo');
      expect((state().position, state().draft.balance), (OnboardingSteps.enough, ''));
      expect(find.text('No pudimos abrir lo que tenías guardado'), findsNothing);
      expect(drafts.data.containsKey('anon.danado'), isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('«Guardar en mi cuenta» lleva al registro y las respuestas siguen en el celular', (
      tester,
    ) async {
      await open(tester, {'position': 'resultado'});
      await tap(tester, 'Guardar en mi cuenta');
      expect(find.text('registro falso'), findsOneWidget);
      expect(saved()['balance'], '300000');
    });

    testWidgets('sin red: la última cifra, marcada; con otras respuestas o ya vencida, ninguna', (
      tester,
    ) async {
      await open(tester, {'position': 'resultado'});
      await tester.pump(draftWriteDelay);
      final kept = saved();
      reply = networkFailure;
      await tester.pumpWidget(const SizedBox());
      await open(tester, kept);
      expect(figure, findsWidgets);
      expect(find.text('Pendiente de actualizar'), findsOneWidget);
      // Vuelve la red.
      reply = (_) => jsonBody(200, _answer);
      await tap(tester, 'Intentar de nuevo');
      expect(figure, findsWidgets);
      expect(find.text('Pendiente de actualizar'), findsNothing);

      reply = networkFailure;
      final expired = jsonDecode(jsonEncode(kept)) as Map<String, dynamic>;
      ((expired['guestPlan'] as Map)['plan'] as Map)['horizonEnd'] = '2026-12-15';
      for (final other in [
        {...kept, 'balance': '900000'},
        {
          ...kept,
          'items': [
            {..._payment(amount: '500000'), 'name': 'Arriendo'},
          ],
        },
        expired,
      ]) {
        await tester.pumpWidget(const SizedBox());
        await open(tester, other);
        expect(find.text('No pudimos calcular tu plan'), findsOneWidget);
        expect(find.textContaining(r'$'), findsNothing);
        expect(find.text('Guardar en mi cuenta'), findsOneWidget);
      }
    });

    testWidgets('si no se puede leer lo anotado no hay cifra: saldría más alta', (tester) async {
      queue.failReads = true;
      await open(tester, {'position': 'resultado'});
      expect(find.text('No pudimos calcular tu plan'), findsOneWidget);
      expect(server.requests, isEmpty);
    });

    testWidgets('sin haber dicho cómo entra la plata, primero la pregunta y vuelve al resumen', (
      tester,
    ) async {
      final state = await open(tester, {'sources': <Object>[]});
      await tap(tester, 'Ver mi plan');
      expect(state().position, OnboardingSteps.income);
      expect(server.requests, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(state().position, OnboardingSteps.summary);
    });

    testWidgets('sin haber pasado por los pagos no se calcula: saldría de más', (tester) async {
      final state = await open(tester, {'items': <Object>[], 'paymentsReviewed': null});
      await tap(tester, 'Ver mi plan');
      expect((state().position, server.requests.length), (OnboardingSteps.payments, 0));
      await tap(tester, 'Lo reviso después');
      expect(state().position, OnboardingSteps.summary);
      await tap(tester, 'Ver mi plan');
      expect((server.requests.single.data as Map)['commitments'], isEmpty);
    });

    testWidgets('un pago sin monto se corrige antes de calcular', (tester) async {
      final state = await open(tester, {
        'items': [_payment(amount: '')],
      });
      await tap(tester, 'Ver mi plan');
      expect((state().position, state().returnTo), (OnboardingSteps.payments, OnboardingSteps.summary));
      expect(state().errorItemKey, 'k1');
      expect(server.requests, isEmpty);
    });

    testWidgets('si el servidor no acepta una respuesta abre su paso, y Atrás vuelve al resumen', (
      tester,
    ) async {
      reply = (_) => errorBody(
        422,
        'VALIDATION_ERROR',
        'Datos inválidos',
        details: [
          {'field': 'commitments[0].createdOn', 'problem': 'Revisa la fecha'},
        ],
      );
      final state = await open(tester);
      await tap(tester, 'Ver mi plan');
      expect(state().position, OnboardingSteps.payments);
      expect(find.text('Revisa la fecha'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(state().position, OnboardingSteps.summary);
      expect(server.requests, hasLength(1));
    });

    testWidgets('con un saldo de más de 150 días pide el de hoy; dejarlo igual vale', (tester) async {
      String daysAgo(int days) => _now.subtract(Duration(days: days)).toIso8601String();
      await open(tester, {'position': 'resultado', 'balanceSaidAt': daysAgo(149)});
      expect(server.requests, hasLength(1));

      await tester.pumpWidget(const SizedBox());
      await open(tester, {'position': 'resultado', 'balanceSaidAt': daysAgo(151)});
      expect(server.requests, hasLength(1));
      expect(find.text('Tu saldo es de hace más de 5 meses. ¿Cuánto tienes hoy?'), findsOneWidget);
      expect(find.textContaining(r'$'), findsNothing);
      await tap(tester, 'Completar mi saldo');
      await tap(tester, 'Continuar');
      expect(figure, findsWidgets);
      expect((server.requests.last.data as Map)['balancePendingMs'], 0);
    });
  });
}
