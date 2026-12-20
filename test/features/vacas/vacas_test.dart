// Metas y Vacas (etapa 10): contrato de /vacas con el ApiClient real contra un adaptador falso, el aporte
// sin duplicados (dos toques, duda, borrador distinto), refrescos de Movimientos y Mi plata, bienvenida
// a medias, aislamiento por cuenta, y las pantallas a 320 de ancho con la letra al doble.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/core/network/api_client.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/network/session_holder.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/data/home_repository.dart';
import 'package:rinde_mobile/features/money/application/money_providers.dart';
import 'package:rinde_mobile/features/money/data/money_repository.dart';
import 'package:rinde_mobile/features/movements/application/movements_controller.dart';
import 'package:rinde_mobile/features/movements/data/movements_repository.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_draft.dart';
import 'package:rinde_mobile/features/vacas/application/vacas_providers.dart';
import 'package:rinde_mobile/features/vacas/application/vacas_writer.dart';
import 'package:rinde_mobile/features/vacas/data/vaca_models.dart';
import 'package:rinde_mobile/features/vacas/data/vacas_repository.dart';
import 'package:rinde_mobile/features/vacas/presentation/vaca_detail_screen.dart';
import 'package:rinde_mobile/features/vacas/presentation/vacas_screens.dart';
import 'package:rinde_mobile/features/vacas/presentation/widgets/contribution_sheet.dart';
import 'package:rinde_mobile/features/vacas/presentation/widgets/vaca_widgets.dart';
import 'package:rinde_mobile/features/home/presentation/widgets/home_money.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/region/region_provider.dart' show initialRegionProvider;
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart' show CategoryLists;
import 'package:rinde_mobile/features/vacas/domain/vaca_rules.dart'
    show
        contributionsOfMonth,
        cushion,
        isTooMuch,
        metaAdvice,
        projectionText,
        monthlyFixed,
        planRound,
        vacaCells,
        vacaInitialMonth,
        weeklyNeed,
        weeklyPlan;
import 'package:rinde_mobile/features/money/data/money_models.dart' show Commitment, MoneyProfile;
import 'package:rinde_mobile/features/vacas/presentation/widgets/vaca_calendar.dart';

import '../../support/fake_home_repository.dart';
import '../../support/fake_http.dart';
import '../../support/fake_money_repository.dart';
import '../../support/fake_movements_repository.dart';

import 'package:rinde_mobile/features/vacas/presentation/widgets/vaca_sheet.dart' show showVacaSheet;

const _qa = AppConfig(apiBaseUrl: 'https://api-qa.ejemplo.test', environment: 'qa');
const _ana = Session(
  user: AuthUser(id: 'a', email: 'ana@rinde.co'),
  accessToken: 'acceso',
  refreshToken: 'r',
);
const _beto = Session(
  user: AuthUser(id: 'b', email: 'beto@rinde.co'),
  accessToken: 'acceso-b',
  refreshToken: 'r',
);

class _Sessions extends SessionController {
  @override
  Future<SessionState> build() => SynchronousFuture(const SessionState(session: _ana));

  void enter(Session session) => state = AsyncData(SessionState(session: session));
}

const _id = '0b6a9c1e-5d0e-4f61-9a43-1f0c2e6b8d11';
const _path = '/vacas/$_id';

/// La forma de GET /vacas/:id (buildDetail de vacas.service.js).
Map<String, dynamic> _vaca({bool personal = false, bool admin = true, num total = 650000, String? name}) => {
  'id': _id,
  'name': name ?? (personal ? 'Moto' : 'Paseo de fin de año'),
  'description': personal ? null : 'Hotel y transporte',
  'goal': personal ? 3000000 : 1200000,
  'deadline': '2027-01-02',
  'split': 'igual',
  'code': personal ? null : 'K7M2QX',
  'personal': personal,
  'role': admin ? 'admin' : 'miembro',
  'total': total,
  'percentage': 54.2,
  'status': 'activa',
  'membersCount': personal ? 1 : 3,
  'myQuota': 400000,
  'myContributed': 250000,
  'myRemaining': 150000,
  'myStatus': 'al_dia',
  'projection': {
    'remaining': 550000,
    'averagePerDay': 30952,
    'estimatedDate': '2026-12-11',
    'daysLeft': 40,
    'neededPerDay': 13750,
    'neededPerWeek': 96250,
    'onTrack': true,
  },
  'members': [
    {
      'userId': 'a',
      'name': 'Ana',
      'isMe': true,
      'role': 'admin',
      'quota': 400000,
      'customQuota': null,
      'contributed': 250000,
      'remaining': 150000,
      'percentage': 62.5,
      'status': 'al_dia',
    },
    if (!personal)
      {
        'userId': 'c',
        'name': 'Laura Valentina de los Ríos',
        'isMe': false,
        'role': 'miembro',
        'quota': 400000,
        'customQuota': null,
        'contributed': 0,
        'remaining': 400000,
        'percentage': 0,
        'status': 'atrasado',
      },
  ],
  'contributions': [
    {
      'id': 'c1',
      'userId': 'a',
      'name': 'Ana',
      'isMe': true,
      'amount': 250000,
      'note': 'Mi parte',
      'date': '2026-11-20',
      'createdAt': '2026-11-20T10:00:00Z',
    },
  ],
  if (admin) 'invitations': const <Object>[],
  'updatedAt': '2026-11-23T10:00:00Z',
};

Map<String, dynamic> _contributed(num amount) => {
  'contribution': {
    'id': 'c2',
    'amount': amount,
    'note': null,
    'date': '2026-11-23',
    'isMe': true,
    'name': 'Ana',
  },
  'transaction': {'id': 'tx'},
  'vaca': _vaca(),
};

/// La lectura del borrador (bienvenida pendiente) espera hasta que se abra [gate].
class _SlowDrafts extends MemoryDraftStore {
  final gate = Completer<void>();

  @override
  Future<Object?> read(String userId) async {
    await gate.future;
    return super.read(userId);
  }
}

Never _timeout(RequestOptions options) =>
    throw DioException.receiveTimeout(timeout: const Duration(seconds: 45), requestOptions: options);

void main() {
  late SessionHolder holder;
  late FakeHomeRepository home;
  late FakeMoneyRepository money;
  late FakeMovementsRepository movements;

  setUp(() async {
    holder = SessionHolder(MemorySessionStorage(_ana));
    await holder.load();
    home = FakeHomeRepository();
    money = FakeMoneyRepository();
    movements = FakeMovementsRepository();
  });

  tearDown(() => holder.dispose());

  Future<(ProviderContainer, FakeHttpAdapter)> open(FakeHandler handler, {DraftStore? drafts}) async {
    final adapter = FakeHttpAdapter(handler);
    final c = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        sessionControllerProvider.overrideWith(_Sessions.new),
        vacasRepositoryProvider.overrideWithValue(
          ApiVacasRepository(ApiClient(config: _qa, session: holder, adapter: adapter)),
        ),
        moneyRepositoryProvider.overrideWithValue(money),
        homeRepositoryProvider.overrideWithValue(home),
        movementsRepositoryProvider.overrideWithValue(movements),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 23, 10)),
        draftStoreProvider.overrideWithValue(drafts ?? MemoryDraftStore()),
      ],
    );
    await c.read(sessionControllerProvider.future);
    return (c, adapter);
  }

  List<RequestOptions> posts(FakeHttpAdapter a) => a.requests.where((r) => r.method == 'POST').toList();
  final body = {'amount': 100000, 'date': '2026-11-23', 'note': null, 'category': 'ahorro_inversion'};

  group('contrato', () {
    test('GET /vacas y /vacas/:id con los modelos; una vaca ilegible falla la lista', () async {
      final (c, _) = await open(
        (o) => o.path == '/vacas' ? jsonBody(200, [_vaca(personal: true), _vaca()]) : jsonBody(200, _vaca()),
      );
      final account = c.read(accountProvider);
      final list = await c.read(vacasProvider(account).future);
      expect([for (final v in list) v.personal], [true, false]);
      final detail = await c.read(vacaDetailProvider((account, _id)).future);
      expect((detail.admin, detail.members.length, detail.contributions.single.note), (true, 2, 'Mi parte'));

      final (bad, _) = await open((o) => jsonBody(200, [_vaca()..remove('projection')]));
      await expectLater(
        bad.read(vacasProvider(bad.read(accountProvider)).future),
        throwsA(isA<ContractException>()),
      );
    });

    test('aportar: POST con monto, fecha, categoría y localId; devuelve lo registrado', () async {
      final (c, adapter) = await open((o) => jsonBody(201, _contributed(100000)));
      expect(await c.read(vacasWriterProvider).contribute(_id, body, localId: 'm-1'), 100000);
      final post = posts(adapter).single;
      expect(post.path, '$_path/contributions');
      expect({...post.data as Map}..remove('localId'), body);
      expect((post.data as Map)['localId'], 'm-1');
    });

    test('unirse, sacar, salir, invitar y pasar a Metas usan los endpoints de la web', () async {
      final (c, adapter) = await open(
        (o) => switch ((o.method, o.path)) {
          ('POST', '/vacas/join') => jsonBody(201, _vaca()),
          ('POST', '$_path/invitations') => jsonBody(201, {'email': 'x@y.co', 'sent': false}),
          ('POST', '$_path/personal') => jsonBody(200, _vaca(personal: true)),
          ('DELETE', _) => errorBody(404, 'NOT_FOUND', 'Miembro no encontrado'),
          _ => jsonBody(200, _vaca()),
        },
      );
      final writer = c.read(vacasWriterProvider);
      await writer.join('K7M2QX');
      // Un 404 al sacar a alguien es que ya no estaba: cuenta como hecho.
      await writer.removeMember(_id, 'c');
      await writer.leave(_id);
      expect(await writer.invite(_id, 'x@y.co'), isFalse);
      expect((await writer.makePersonal(_id)).personal, isTrue);
      expect(
        [for (final r in adapter.requests) '${r.method} ${r.path}'],
        [
          'POST /vacas/join',
          'DELETE $_path/members/c',
          'DELETE $_path/members/a',
          'POST $_path/invitations',
          'POST $_path/personal',
        ],
      );
      expect(posts(adapter).first.data, {'code': 'K7M2QX'});
    });
  });

  test('allocation: se lee con y sin el campo (servidor viejo = 0), int o num', () {
    final sin = Vaca.fromJson(_vaca());
    expect((sin.unassigned, sin.overAssigned), (0, 0));
    final con = Vaca.fromJson({..._vaca(), 'allocation': {'unassigned': 150000, 'overAssigned': 0}});
    expect((con.unassigned, con.overAssigned), (150000, 0));
    final num_ = Vaca.fromJson({..._vaca(), 'allocation': {'unassigned': 0, 'overAssigned': 80000.0}});
    expect((num_.unassigned, num_.overAssigned), (0, 80000));
    expect(Vaca.fromJson({..._vaca(), 'allocation': 'x'}).unassigned, 0);
    // Monedas con decimales: 0,40 sigue siendo «falta» y 10,40 no se redondea.
    final dec = Vaca.fromJson({..._vaca(), 'allocation': {'unassigned': 0.4, 'overAssigned': 10.4}});
    expect((dec.unassigned, dec.overAssigned), (0.4, 10.4));
  });

  group('el aporte no se duplica', () {
    test('dos toques en «Aportar»: un solo POST y los dos reciben el monto', () async {
      final answer = Completer<void>();
      final (c, adapter) = await open((o) async {
        await answer.future;
        return jsonBody(201, _contributed(100000));
      });
      final writer = c.read(vacasWriterProvider);
      final first = writer.contribute(_id, body, localId: 'm-1');
      final second = writer.contribute(_id, body, localId: 'm-1');
      await pumpEventQueue();
      answer.complete();
      expect(await Future.wait([first, second]), [100000, 100000]);
      expect(posts(adapter), hasLength(1));
    });

    test('en duda: UNCONFIRMED (no «sin conexión») y el mismo aporte, aunque se reabra la hoja, lleva el localId de la duda', () async {
      var calls = 0;
      final (c, adapter) = await open((o) {
        if (o.method != 'POST') return jsonBody(200, _vaca());
        calls++;
        // La primera respuesta se pierde (el aporte sí llegó); la segunda es la del servidor con ese localId.
        return calls == 1 ? _timeout(o) : jsonBody(201, _contributed(100000));
      });
      final writer = c.read(vacasWriterProvider);
      await expectLater(
        writer.contribute(_id, body, localId: 'm-1'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.unconfirmed)),
      );
      expect(posts(adapter), hasLength(1), reason: 'nada de reintentos solos');
      // La hoja se cerró y se abrió otra (localId nuevo), con el mismo aporte: va con el de la duda.
      await writer.contribute(_id, body, localId: 'm-2');
      // Ya confirmado: otro aporte igual es uno nuevo, con el localId de su hoja.
      await writer.contribute(_id, body, localId: 'm-3');
      final ids = [for (final p in posts(adapter)) (p.data as Map)['localId']];
      expect(ids, ['m-1', 'm-1', 'm-3']);
    });

    test(
      'en duda y la vaca ya muestra un aporte NUEVO mío igual: hecho, y otro igual después es otro aporte',
      () async {
        var posted = 0;
        final (c, adapter) = await open((o) {
          if (o.method == 'POST') {
            posted++;
            return posted == 1 ? _timeout(o) : jsonBody(201, _contributed(100000));
          }
          final vaca = _vaca();
          if (posted > 0) {
            vaca['contributions'] = [
              ...vaca['contributions'] as List,
              {
                'id': 'c2',
                'userId': 'a',
                'name': 'Ana',
                'isMe': true,
                'amount': 100000,
                'note': null,
                'date': '2026-11-23',
                'createdAt': '2026-11-23T10:00:00Z',
              },
            ];
          }
          return jsonBody(200, vaca);
        });
        final writer = c.read(vacasWriterProvider);
        expect(await writer.contribute(_id, body, localId: 'm-1'), 100000);
        await writer.contribute(_id, body, localId: 'm-2');
        expect([for (final p in posts(adapter)) (p.data as Map)['localId']], ['m-1', 'm-2']);
      },
    );

    test(
      'una duda sigue abierta aunque el reintento salga sin conexión: el siguiente va con su llave',
      () async {
        var step = 0;
        final (c, adapter) = await open((o) {
          if (o.method != 'POST') return jsonBody(200, _vaca());
          step++;
          return switch (step) {
            1 => _timeout(o),
            2 => throw DioException(
              type: DioExceptionType.connectionError,
              error: const SocketException('x'),
              requestOptions: o,
            ),
            _ => jsonBody(201, _contributed(100000)),
          };
        });
        final writer = c.read(vacasWriterProvider);
        await expectLater(
          writer.contribute(_id, body, localId: 'm-1'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.unconfirmed)),
        );
        await expectLater(
          writer.contribute(_id, body, localId: 'm-2'),
          throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.network)),
        );
        await writer.contribute(_id, body, localId: 'm-3');
        expect([for (final p in posts(adapter)) (p.data as Map)['localId']], ['m-1', 'm-1', 'm-1']);
      },
    );

    test(
      'crear una vaca en duda: si aparece una NUEVA con ese nombre y meta, es esa; si no, UNCONFIRMED',
      () async {
        for (final arrives in [true, false]) {
          var posted = false;
          final (c, adapter) = await open((o) {
            if (o.method == 'POST') {
              posted = true;
              return _timeout(o);
            }
            return jsonBody(200, posted && arrives ? [_vaca()] : const <Object>[]);
          });
          final creating = c.read(vacasWriterProvider).create({
            'name': 'Paseo de fin de año',
            'goal': 1200000,
          });
          if (arrives) {
            expect((await creating).id, _id);
          } else {
            await expectLater(
              creating,
              throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.unconfirmed)),
            );
          }
          expect(posts(adapter), hasLength(1), reason: '$arrives');
        }
      },
    );
  });

  group('editar y borrar en duda: se confirma volviendo a leer, sin reintentar', () {
    List<String> calls(FakeHttpAdapter a) => [for (final r in a.requests) '${r.method} ${r.path}'];
    final edit = {'name': 'Paseo a Santa Marta', 'goal': 899.99};

    test('editar en duda: si la vaca releída ya tiene lo enviado (en centavos), cuenta como hecho', () async {
      final (c, adapter) = await open(
        (o) => o.method == 'PATCH' ? _timeout(o) : jsonBody(200, {..._vaca(), ...edit}),
      );
      await c.read(vacasWriterProvider).update(_id, edit);
      expect(calls(adapter), ['PATCH $_path', 'GET $_path'], reason: 'un solo PATCH');
    });

    test('editar en duda: si la vaca releída no tiene lo enviado, sigue el error', () async {
      final (c, adapter) = await open((o) => o.method == 'PATCH' ? _timeout(o) : jsonBody(200, _vaca()));
      await expectLater(
        c.read(vacasWriterProvider).update(_id, edit),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.timeout)),
      );
      expect(calls(adapter), ['PATCH $_path', 'GET $_path']);
    });

    test('borrar en duda (5xx): si la vaca ya no está en la lista, quedó borrada', () async {
      final (c, adapter) = await open(
        (o) => o.method == 'DELETE'
            ? errorBody(503, 'UNAVAILABLE', 'Servidor ocupado')
            : jsonBody(200, const <Object>[]),
      );
      await c.read(vacasWriterProvider).delete(_id);
      expect(calls(adapter), ['DELETE $_path', 'GET /vacas']);
    });

    test('borrar en duda (5xx): si la vaca sigue en la lista, sigue el error', () async {
      final (c, adapter) = await open(
        (o) => o.method == 'DELETE'
            ? errorBody(503, 'UNAVAILABLE', 'Servidor ocupado')
            : jsonBody(200, [_vaca()]),
      );
      await expectLater(
        c.read(vacasWriterProvider).delete(_id),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 503)),
      );
      expect(calls(adapter), ['DELETE $_path', 'GET /vacas']);
    });

    test('un 404 al borrar cuenta como borrada, sin releer', () async {
      final (c, adapter) = await open((o) => errorBody(404, 'NOT_FOUND', 'Vaca no encontrada'));
      await c.read(vacasWriterProvider).delete(_id);
      expect(calls(adapter), ['DELETE $_path']);
    });
  });

  group('plata y cuentas', () {
    test('aportar refresca Movimientos, Mi plata y el Inicio (el gasto lo crea el servidor)', () async {
      final (c, _) = await open((o) => jsonBody(201, _contributed(100000)));
      final account = c.read(accountProvider);
      c.listen(moneyProfileProvider(account), (_, _) {});
      c.listen(homePlanProvider(account), (_, _) {});
      c.listen(movementDetailProvider((account, 'm1')), (_, _) {});
      await c.read(moneyProfileProvider(account).future);
      await c.read(homePlanProvider(account).future);
      await c.read(movementDetailProvider((account, 'm1')).future);
      await c.read(vacasWriterProvider).contribute(_id, body, localId: 'm-1');
      await pumpEventQueue();
      expect((money.count('profile'), home.count('plan')), (2, 2));
      expect(movements.calls.where((call) => call == 'get m1'), hasLength(2));
    });

    test('con una bienvenida a medias no se aporta: al retomarla pisaría la plata', () async {
      final drafts = MemoryDraftStore();
      await drafts.write(
        'a',
        const OnboardingDraft(position: 9, country: 'CO', language: 'es', sentWelcome: 'llave').toJson(),
      );
      final (c, adapter) = await open((o) => jsonBody(201, _contributed(1)), drafts: drafts);
      await expectLater(
        c.read(vacasWriterProvider).contribute(_id, body, localId: 'm-1'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.welcomePending)),
      );
      expect(adapter.requests, isEmpty);
    });

    test('si otra cuenta entra antes de enviar, el aporte no sale; B no ve las vacas de A', () async {
      final drafts = _SlowDrafts();
      final (c, adapter) = await open((o) => jsonBody(200, [_vaca()]), drafts: drafts);
      final account = c.read(accountProvider);
      await c.read(vacasProvider(account).future);
      final sending = c.read(vacasWriterProvider).contribute(_id, body, localId: 'm-1');
      await pumpEventQueue();
      (c.read(sessionControllerProvider.notifier) as _Sessions).enter(_beto);
      drafts.gate.complete();
      await expectLater(sending, throwsA(isA<StateError>()));
      expect(posts(adapter), isEmpty);
      expect(c.read(vacasProvider(c.read(accountProvider))).hasValue, isFalse);
    });

    test('borrar un aporte: 404 cuenta como hecho solo si la vaca sigue a la vista', () async {
      final (c, adapter) = await open(
        (o) => o.method == 'DELETE'
            ? errorBody(404, 'NOT_FOUND', 'Aporte no encontrado')
            : jsonBody(200, _vaca()),
      );
      await c.read(vacasWriterProvider).deleteContribution(_id, 'c1');
      expect(
        [for (final r in adapter.requests) '${r.method} ${r.path}'],
        ['DELETE $_path/contributions/c1', 'GET $_path'],
      );

      final (gone, _) = await open((o) => errorBody(404, 'NOT_FOUND', 'Vaca no encontrada'));
      await expectLater(
        gone.read(vacasWriterProvider).deleteContribution(_id, 'c1'),
        throwsA(isA<ApiException>()),
      );
    });
  });

  group('pantallas', () {
    Translations translations() => Translations({
      for (final language in const ['en', 'pt'])
        language: (jsonDecode(File('assets/l10n/$language.json').readAsStringSync()) as Map).map(
          (k, v) => MapEntry('$k', '$v'),
        ),
    });

    var detailReads = 0;

    Future<void> pump(
      WidgetTester tester,
      String route, {
      ThemeData? theme,
      List<Vaca>? list,
      String language = 'es',
      double textScale = 2,
      VacasWriter Function(Ref ref)? writer,
      FakeMoneyRepository? money,
      Map<String, dynamic>? detail,
    }) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final router = GoRouter(
        initialLocation: route,
        routes: [
          GoRoute(path: Routes.goals, builder: (_, _) => const MetasScreen()),
          GoRoute(path: Routes.vacas, builder: (_, _) => const VacasScreen()),
          GoRoute(
            path: '${Routes.vacas}/:id',
            builder: (_, state) => VacaDetailScreen(vacaId: state.pathParameters['id']!, inMetas: false),
          ),
          GoRoute(path: Routes.payments, builder: (_, _) => const Text('Pantalla de pagos fijos')),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          retry: (_, _) => null,
          overrides: [
            sessionControllerProvider.overrideWith(_Sessions.new),
            vacasProvider.overrideWith(
              (ref, _) async => list ?? [Vaca.fromJson(_vaca(personal: true)), Vaca.fromJson(_vaca())],
            ),
            vacaDetailProvider.overrideWith((ref, _) async {
              detailReads++;
              return Vaca.fromJson(detail ?? _vaca());
            }),
            vacaAdviceProvider.overrideWith((ref, _) => Completer<VacaAdvice>().future),
            moneyRepositoryProvider.overrideWithValue(money ?? FakeMoneyRepository()),
            homeRepositoryProvider.overrideWithValue(FakeHomeRepository()),
            movementsRepositoryProvider.overrideWithValue(FakeMovementsRepository()),
            clockProvider.overrideWithValue(() => DateTime(2026, 11, 23, 10)),
            translationsProvider.overrideWithValue(translations()),
            draftStoreProvider.overrideWithValue(MemoryDraftStore()),
            initialRegionProvider.overrideWithValue(
              Region(country: 'CO', currency: 'COP', language: language),
            ),
            if (writer != null) vacasWriterProvider.overrideWith(writer),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: theme ?? RindeTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: true),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    Map<String, dynamic> custom([Object? allocation]) => {
      ..._vaca(),
      'split': 'personalizado',
      'allocation': ?allocation,
    };

    Future<void> tall(WidgetTester tester, Map<String, dynamic> detail) async {
      await pump(tester, Routes.vaca(_id), textScale: 1, detail: detail);
      tester.view.physicalSize = const Size(320, 3000); // la lista es perezosa: todo a la vista
      await tester.pump();
    }

    testWidgets('cuotas a medida: una línea si faltan pesos, otra si sobran, ninguna si cuadra', (tester) async {
      await tall(tester, custom({'unassigned': 150000, 'overAssigned': 0}));
      expect(find.textContaining(RegExp(r'Faltan \$\s150\.000 sin asignar')), findsOneWidget);
      expect(find.textContaining('más de lo que falta'), findsNothing);

      await tall(tester, custom({'unassigned': 0, 'overAssigned': 80000}));
      expect(find.textContaining(RegExp(r'Las cuotas piden \$\s80\.000 más de lo que falta')), findsOneWidget);
      expect(find.textContaining('sin asignar'), findsNothing);

      for (final d in [custom({'unassigned': 0, 'overAssigned': 0}), custom(), {..._vaca(), 'allocation': {'unassigned': 5}}]) {
        await tall(tester, d);
        expect(find.textContaining('sin asignar'), findsNothing);
        expect(find.textContaining('más de lo que falta'), findsNothing);
      }
    });

    testWidgets('al volver a la app el detalle se pide otra vez (los demás pudieron aportar)', (
      tester,
    ) async {
      await pump(tester, Routes.vaca(_id));
      final before = detailReads;
      // Como el teléfono: se pasa por los estados de en medio al salir y al volver.
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(detailReads, before);
      for (final state in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      await tester.pump();
      expect(detailReads, before + 1);
    });

    testWidgets('editar la vaca desde sus opciones confirma «Cambios guardados.» en violeta (Punto 9)', (
      tester,
    ) async {
      final bodies = <Map<String, dynamic>>[];
      await pump(tester, Routes.vaca(_id), textScale: 1, writer: (ref) => _Recorder(ref, bodies));
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('Opciones de la vaca'));
      await tap(find.text('Editar nombre, meta y reparto'));
      await tap(find.text('Guardar cambios'));
      expect(bodies, hasLength(1));
      // El detalle sigue a la vista: la confirmación va dentro de la pantalla (nivel 2).
      expect(
        tester.widget<RindeBanner>(find.widgetWithText(RindeBanner, 'Cambios guardados.')).tone,
        RindeBannerTone.confirm,
      );
    });

    testWidgets('sin pagos fijos, la meta del colchón sigue en Metas para poder abrirla', (tester) async {
      await pump(
        tester,
        Routes.goals,
        list: [Vaca.fromJson(_vaca(personal: true, name: 'Fondo de emergencia'))],
      );
      // El colchón es solo una fila que lleva a Pagos fijos (decisión del 8-dic), y la meta con su plata
      // se ve aparte.
      expect(find.text('Anota tus pagos fijos para calcularlo'), findsOneWidget);
      expect(find.text('Fondo de emergencia'), findsNWidgets(2));
      expect(find.text('Mis metas'), findsNothing, reason: 'la lista va sin título');
      await tester.ensureVisible(find.text('Anota tus pagos fijos para calcularlo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Anota tus pagos fijos para calcularlo'));
      await tester.pumpAndSettle();
      expect(find.text('Pantalla de pagos fijos'), findsOneWidget);
    });

    testWidgets(
      'con pagos fijos, el colchón es compacto: cifra de 20 y una sola línea (decisión del 8-dic)',
      (tester) async {
        final money = FakeMoneyRepository()
          ..onProfile = () async => const MoneyProfile(
            welcomeDone: true,
            commitments: [Commitment(id: '1', name: 'Arriendo', amount: 900000, dayOfMonth: 5)],
          );
        await pump(
          tester,
          Routes.goals,
          textScale: 1,
          money: money,
          list: [Vaca.fromJson(_vaca(personal: true, name: 'Fondo de emergencia', total: 300000))],
        );
        expect(find.text('Hoy aguantas 10 días · meta: 3 meses de fijos'), findsOneWidget);
        expect(find.text('Meta: 3 meses'), findsNothing, reason: 'la línea ya lo dice');
        final amount = tester.widget<VacaAmount>(find.byType(VacaAmount).first);
        expect(amount.size, 20);

        // Con letra grande baja de línea sin desbordarse.
        for (final scale in [1.3, 2.0]) {
          await pump(
            tester,
            Routes.goals,
            textScale: scale,
            money: money,
            list: [Vaca.fromJson(_vaca(personal: true, name: 'Fondo de emergencia', total: 300000))],
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '×$scale');
          expect(
            find.text('Hoy aguantas 10 días · meta: 3 meses de fijos'),
            findsOneWidget,
            reason: '×$scale',
          );
        }
      },
    );

    testWidgets('mientras Mi plata no ha llegado, el colchón no pide pagos fijos', (tester) async {
      final money = FakeMoneyRepository()..onProfile = () => Completer<MoneyProfile>().future;
      await pump(tester, Routes.goals, textScale: 1, money: money);
      expect(find.text('Anota tus pagos fijos para calcularlo'), findsNothing);
      expect(find.text('Tu colchón'), findsNothing);
      expect(find.text('Moto'), findsOneWidget, reason: 'las metas sí se ven');
    });

    testWidgets(
      'Metas abre en Personales y el selector deja ver las vacas sin bajar al final (UI/UX fase 1)',
      (tester) async {
        await pump(tester, Routes.goals, textScale: 1);
        expect(find.text('Personales (1)'), findsOneWidget);
        expect(find.text('Grupales (1)'), findsOneWidget);
        expect(find.text('Moto'), findsOneWidget);
        expect(find.text('Paseo de fin de año'), findsNothing);
        expect(find.text('En grupo'), findsNothing, reason: 'la tarjeta del final ya no hace falta');
        // La acción principal va antes de la lista, y cada meta dice cuánto le falta.
        expect(
          tester.getTopLeft(find.text('Nueva meta')).dy,
          lessThan(tester.getTopLeft(find.text('Moto')).dy),
        );
        expect(find.textContaining(RegExp(r'^Te faltan .*550\.000$'), findRichText: true), findsOneWidget);

        await tester.tap(find.text('Grupales (1)'));
        await tester.pump();
        expect(find.text('Paseo de fin de año'), findsOneWidget);
        expect(find.text('Moto'), findsNothing);
        expect(find.text('Nueva vaca'), findsOneWidget);
        expect(find.text('Tengo un código'), findsOneWidget);
        expect(find.text('Nueva meta'), findsNothing);
        expect(find.textContaining('Rinde no guarda la plata'), findsOneWidget);

        // Deslizar de lado es un atajo del selector, en los dos sentidos.
        await tester.fling(find.text('¿Para qué estás ahorrando?'), const Offset(300, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.text('Moto'), findsOneWidget);
        await tester.fling(find.text('¿Para qué estás ahorrando?'), const Offset(-300, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.text('Paseo de fin de año'), findsOneWidget);
      },
    );

    testWidgets('/app/vacas abre la misma pantalla en Grupales', (tester) async {
      await pump(tester, Routes.vacas, textScale: 1);
      expect(find.text('¿Para qué estás ahorrando?'), findsOneWidget);
      expect(find.text('Paseo de fin de año'), findsOneWidget);
      expect(find.text('Nueva vaca'), findsOneWidget);
      expect(find.text('Moto'), findsNothing);
      // Una vaca es en grupo: el formulario abre directo, sin «Solo para mí».
      await tester.ensureVisible(find.text('Nueva vaca'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nueva vaca'));
      await tester.pumpAndSettle();
      expect(find.text('Solo para mí'), findsNothing);
      expect(find.text('Cómo se reparte'), findsOneWidget);
    });

    testWidgets('las metas y vacas cumplidas van al final, aparte, sin «Te faltan» ni contarse', (
      tester,
    ) async {
      Vaca done(Map<String, dynamic> json) => Vaca.fromJson({...json, 'status': 'completada'});
      await pump(
        tester,
        Routes.goals,
        textScale: 1,
        list: [
          done(_vaca(personal: true, name: 'Viaje')),
          Vaca.fromJson(_vaca(personal: true)),
          done(_vaca(name: 'Regalo de Laura')),
          Vaca.fromJson(_vaca()),
        ],
      );
      expect(find.text('Personales (1)'), findsOneWidget);
      expect(find.text('Grupales (1)'), findsOneWidget);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Moto'), lessThan(top('Cumplidas')));
      expect(top('Cumplidas'), lessThan(top('Viaje')));
      expect(find.textContaining('Te faltan', findRichText: true), findsOneWidget, reason: 'solo la activa');

      await tester.tap(find.text('Grupales (1)'));
      await tester.pump();
      expect(top('Paseo de fin de año'), lessThan(top('Cumplidas')));
      expect(top('Cumplidas'), lessThan(top('Regalo de Laura')));

      // Con solo vacas cumplidas no se dice «Aún no tienes vacas» encima de ellas.
      await pump(tester, Routes.vacas, textScale: 1, list: [done(_vaca(name: 'Regalo de Laura'))]);
      expect(find.text('Aún no tienes vacas'), findsNothing);
      expect(find.text('Regalo de Laura'), findsOneWidget);
      // Y sin ninguna, sí.
      await pump(tester, Routes.vacas, textScale: 1, list: const []);
      expect(find.text('Aún no tienes vacas'), findsOneWidget);
    });

    testWidgets('el detalle pide por semana lo mismo que la tarjeta: redondeado, no la cifra cruda', (
      tester,
    ) async {
      await pump(tester, Routes.vaca(_id), textScale: 1);
      expect(
        find.textContaining(RegExp(r'Hacen falta .*97\.000 por semana'), findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('96.250', findRichText: true), findsNothing);
    });

    testWidgets('la pestaña Calendario: aportes del mes, la fecha límite y cuánto le falta a cada uno', (
      tester,
    ) async {
      await pump(tester, Routes.vaca(_id));
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
      }

      await tap(find.text('Calendario'));
      expect(tester.takeException(), isNull);
      expect(find.text('Noviembre 2026'), findsOneWidget);
      // El 20 aportó Ana: el lector oye el día y lo aportado.
      expect(find.bySemanticsLabel(RegExp(r'^20 nov, \+')), findsOneWidget);
      expect(find.textContaining('Faltan 40 días ·'), findsOneWidget);
      expect(find.text('Cuánto le falta a cada uno'), findsOneWidget);
      expect(find.text('Laura Valentina de los Ríos'), findsOneWidget);
      expect(find.text('Aportes de noviembre 2026'), findsOneWidget);
      // Enero de 2027 tiene la fecha límite y nadie ha aportado.
      await tap(find.byTooltip('Mes siguiente'));
      await tap(find.byTooltip('Mes siguiente'));
      expect(find.text('Enero 2027'), findsOneWidget);
      expect(find.text('Meta'), findsOneWidget);
      expect(find.bySemanticsLabel('2 ene, Fecha límite'), findsOneWidget);
      expect(find.text('Nadie aportó este mes.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    // «Você está devagar» es más largo que «Vas lento»: al lado del nombre no cabía desde el 115 %.
    testWidgets(
      'Metas en portugués a 320 con la letra del 115 % al 130 %: el chip del ritmo no se desborda',
      (tester) async {
        final slow = _vaca(personal: true)
          ..update('projection', (p) => {...(p as Map<String, dynamic>), 'onTrack': false});
        for (final scale in [1.15, 1.25, 1.3]) {
          await pump(tester, Routes.goals, list: [Vaca.fromJson(slow)], language: 'pt', textScale: scale);
          expect(tester.takeException(), isNull, reason: '×$scale');
          expect(find.text('Você está devagar'), findsOneWidget, reason: '×$scale');
        }
      },
    );

    for (final (name, theme) in [('claro', RindeTheme.light), ('oscuro', RindeTheme.dark)]) {
      testWidgets('Metas, Vacas y el detalle a 320 con la letra al doble, tema $name: nada se desborda', (
        tester,
      ) async {
        for (final (route, text) in [
          (Routes.goals, '¿Para qué estás ahorrando?'),
          (Routes.vacas, 'Paseo de fin de año'),
          (Routes.vaca(_id), 'Laura Valentina de los Ríos'),
        ]) {
          await pump(tester, route, theme: theme);
          expect(tester.takeException(), isNull, reason: route);
          expect(find.text(text), findsWidgets, reason: route);
        }
      });
    }
  });

  test('lo de cada semana (tarjeta y detalle): redondeado según la moneda y sin pasarse de lo que falta', () {
    Vaca v(num remaining, num? perWeek) => Vaca.fromJson({
      ..._vaca(personal: true),
      'projection': {
        ...(_vaca(personal: true)['projection'] as Map<String, dynamic>),
        'remaining': remaining,
        'neededPerWeek': perWeek,
      },
    });
    expect(weeklyNeed(v(550000, 96250), 'COP'), 97000);
    // Faltan $30.000 a 3 días: el servidor pide 70.000 «por semana»; se piden los 30.000.
    expect(weeklyNeed(v(30000, 70000), 'COP'), 30000);
    expect(weeklyNeed(v(550000, null), 'COP'), isNull);
    expect(weeklyNeed(v(550000, 0), 'COP'), isNull);
  });

  test('el plan por semana se redondea según la moneda: a miles en COP, a la unidad en dólares', () {
    expect(planRound(96250, 'COP'), 97000);
    expect(planRound(49.2, 'USD'), 50);
    // 300 dólares en 6 semanas: 50 por semana, no 1.000.
    expect(weeklyPlan(goal: 300, deadline: '2027-01-04', today: '2026-11-23', currency: 'USD')!.perWeek, 50);
  });

  group('las cuentas del plan de metas (goalPlan.js)', () {
    const today = '2026-11-23';

    test('plan por semana: sin fecha, con la fecha pasada o con la de hoy no hay plan', () {
      for (final deadline in [null, '', '2026-11-22', today]) {
        expect(
          weeklyPlan(goal: 1200000, deadline: deadline, today: today, currency: 'COP'),
          isNull,
          reason: '$deadline',
        );
      }
    });

    test('plan por semana: de 1 a 8 semanas con lo que falta, redondeado según la moneda', () {
      // Mañana: una semana con todo lo que falta.
      expect(
        weeklyPlan(goal: 1200000, saved: 650000, deadline: '2026-11-24', today: today, currency: 'COP'),
        (perWeek: 550000, weeks: 1),
      );
      // 50 días son 8 semanas: 68.750 por semana, a miles en pesos y a la unidad en dólares.
      expect(
        weeklyPlan(goal: 1200000, saved: 650000, deadline: '2027-01-12', today: today, currency: 'COP'),
        (perWeek: 69000, weeks: 8),
      );
      expect(
        weeklyPlan(goal: 1200000, saved: 650000, deadline: '2027-01-12', today: today, currency: 'USD'),
        (perWeek: 68750, weeks: 8),
      );
    });

    test('gastos fijos del mes: los anuales cuentan una doceava parte y se redondea', () {
      expect(monthlyFixed(const []), 0);
      expect(
        monthlyFixed(const [
          Commitment(id: '1', name: 'Arriendo', amount: 800000, dayOfMonth: 5),
          Commitment(id: '2', name: 'Seguro', amount: 100000, dayOfMonth: 1, frequency: 'yearly', month: 3),
        ]),
        808333,
      );
    });

    test('colchón: sin fijos no hay; la meta son 3 meses y los días se cuentan hacia abajo', () {
      expect(cushion(fixed: 0, saved: 500000), isNull);
      // 900.000 al mes son 30.000 al día: 1.000.000 alcanza para 33 días (33,3).
      expect(cushion(fixed: 900000, saved: 1000000), (goal: 2700000, days: 33));
    });

    test('es demasiado si pasa del 30 % de lo que entra por semana', () {
      expect(isTooMuch(30000, 100000), isFalse);
      expect(isTooMuch(30001, 100000), isTrue);
      expect(isTooMuch(30001, null), isFalse);
      expect(isTooMuch(30001, 0), isFalse);
    });

    test('el consejo de la meta pide lo de cada semana sin pasarse de lo que falta', () {
      const t = Tr('es', {});
      final money = HomeMoney(format: formatFor(kDefaultRegion), hidden: false, hiddenLabel: 'Monto oculto');
      Vaca meta(num remaining, num neededPerWeek) => Vaca.fromJson({
        ..._vaca(personal: true),
        'projection': {
          ...(_vaca(personal: true)['projection'] as Map<String, dynamic>),
          'remaining': remaining,
          'neededPerWeek': neededPerWeek,
        },
      });

      expect(
        metaAdvice(t, meta(550000, 96250), money, today, kDefaultRegion),
        'Si apartas ${money(97000)} cada semana, llegas a tiempo.',
      );
      // Con 500 por juntar no se piden 1.000 por semana.
      expect(
        metaAdvice(t, meta(500, 300), money, today, kDefaultRegion),
        'Si apartas ${money(500)} cada semana, llegas a tiempo.',
      );
    });

    test(
      '«A este ritmo no llegas» pide la misma cifra que la tarjeta y el Plazo (revisión de la fase 1)',
      () {
        const t = Tr('es', {});
        final money = HomeMoney(
          format: formatFor(kDefaultRegion),
          hidden: false,
          hiddenLabel: 'Monto oculto',
        );
        final late = Vaca.fromJson({
          ..._vaca(personal: true),
          'projection': {...(_vaca(personal: true)['projection'] as Map<String, dynamic>), 'onTrack': false},
        });
        final text = projectionText(t, late, money, today, kDefaultRegion).text;
        expect(text, contains(money(97000)));
        expect(text, isNot(contains(money(96250))));
      },
    );

    test('con un solo aporte no promete fecha de cierre: dice cuánto falta', () {
      const t = Tr('es', {});
      final money = HomeMoney(format: formatFor(kDefaultRegion), hidden: false, hiddenLabel: 'Monto oculto');
      final one = Vaca.fromJson(_vaca(personal: true));
      final text = projectionText(t, one, money, today, kDefaultRegion).text;
      expect(text, contains('Faltan ${money(550000)}'));
      expect(text, isNot(contains('hacia el')));
    });
  });

  group('pestaña Calendario (vacaCalendarData.js)', () {
    List<VacaContribution> contributions(List<(String, num)> list) => [
      for (final (i, (date, amount)) in list.indexed)
        VacaContribution(id: 'c$i', name: 'Ana', isMe: true, amount: amount, date: date),
    ];

    test('abre en el mes actual; si ya venció, en el de la fecha límite', () {
      expect(vacaInitialMonth('2026-11-23', '2027-01-02'), '2026-11');
      expect(vacaInitialMonth('2026-11-23', null), '2026-11');
      expect(vacaInitialMonth('2026-11-23', '2026-09-30'), '2026-09');
    });

    test('cada día con lo aportado (sumado) y la fecha límite; empieza en lunes', () {
      final cells = vacaCells(
        '2026-11',
        '2026-11-23',
        contributions([('2026-11-20', 0.1), ('2026-11-20', 0.2)]),
        '2026-11-30',
      );
      // Noviembre de 2026 empieza en domingo: seis celdas vacías antes del 1.
      expect(cells.take(6), everyElement(isNull));
      final twenty = cells.firstWhere((c) => c?.cell.date == '2026-11-20')!;
      expect(twenty.contributed, 0.3);
      expect(cells.where((c) => c?.isDeadline ?? false).single!.cell.date, '2026-11-30');
      expect(cells.firstWhere((c) => c?.cell.isToday ?? false)!.cell.day, 23);
    });

    test('los aportes del mes por día, del más reciente al más antiguo', () {
      final groups = contributionsOfMonth(
        contributions([('2026-11-05', 1), ('2026-10-30', 2), ('2026-11-20', 3), ('2026-11-05', 4)]),
        '2026-11',
      );
      expect(
        [for (final (date, items) in groups) (date, items.length)],
        [('2026-11-20', 1), ('2026-11-05', 2)],
      );
    });

    testWidgets('con los montos ocultos, el día con aportes se lee «Monto oculto» y no la máscara', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final money = HomeMoney(format: formatFor(kDefaultRegion), hidden: true, hiddenLabel: 'Monto oculto');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 11, 23, 10))],
          child: MaterialApp(
            theme: RindeTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: VacaCalendar(vaca: Vaca.fromJson(_vaca()), money: money),
              ),
            ),
          ),
        ),
      );
      // El 20 de noviembre aportó Ana.
      expect(find.bySemanticsLabel('20 nov, +Monto oculto'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('••')), findsNothing);
      semantics.dispose();
    });
  });

  group('la hoja de aporte', () {
    Future<List<String>> pump(
      WidgetTester tester,
      Widget Function(BuildContext) home, {
      bool hidden = false,
      VacasWriter Function(Ref ref)? writer,
    }) async {
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final sent = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            sessionControllerProvider.overrideWith(_Sessions.new),
            clockProvider.overrideWithValue(() => DateTime(2026, 11, 23, 10)),
            initialHiddenAmountsProvider.overrideWithValue(hidden),
            draftStoreProvider.overrideWithValue(MemoryDraftStore()),
            movementCategoriesProvider.overrideWith(
              (ref, _) async => const CategoryLists(expense: [], income: []),
            ),
            vacasWriterProvider.overrideWith((ref) => writer?.call(ref) ?? _Writer(ref, sent)),
          ],
          child: MaterialApp(
            theme: RindeTheme.light,
            home: Scaffold(body: Builder(builder: home)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return sent;
    }

    Widget opener(BuildContext context, {bool quick = true}) => TextButton(
      onPressed: () =>
          showContributionSheet(context, vaca: Vaca.fromJson(_vaca(personal: true)), quick: quick),
      child: const Text('abrir'),
    );

    testWidgets('«Poner lo que me falta» llena la cuota con centavos: 33.333,33 completa la vaca justa', (
      tester,
    ) async {
      final bodies = <Map<String, dynamic>>[];
      await pump(
        tester,
        (context) => TextButton(
          onPressed: () => showContributionSheet(
            context,
            vaca: Vaca.fromJson({..._vaca(), 'myRemaining': 33333.33}),
            quick: false,
          ),
          child: const Text('abrir'),
        ),
        writer: (ref) => _Recorder(ref, bodies),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Poner lo que me falta'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(RindeButton).last);
      await tester.pumpAndSettle();
      expect(bodies.single['amount'], 33333.33);
    });

    testWidgets('editar solo el nombre no manda la meta: una meta con centavos no se redondea sola', (
      tester,
    ) async {
      final bodies = <Map<String, dynamic>>[];
      await pump(
        tester,
        (context) => TextButton(
          onPressed: () =>
              showVacaSheet(context, initial: Vaca.fromJson({..._vaca(personal: true), 'goal': 899.99})),
          child: const Text('abrir'),
        ),
        writer: (ref) => _Recorder(ref, bodies),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('899,99'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Moto nueva');
      await tester.tap(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(bodies.single['name'], 'Moto nueva');
      expect(bodies.single.containsKey('goal'), isFalse);
    });

    testWidgets(
      'el localId es de la hoja: el reintento lo reusa; otra hoja, aunque sea igual, es otro aporte',
      (tester) async {
        final sent = await pump(tester, opener);
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        // La primera respuesta se pierde (en duda); el reintento en la misma hoja sí llega.
        await tester.tap(find.byType(RindeButton));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(RindeButton));
        await tester.pumpAndSettle();
        expect(find.text('abrir'), findsOneWidget);

        // Otra hoja con el mismo monto y la misma fecha: un aporte nuevo.
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(RindeButton));
        await tester.pumpAndSettle();

        expect(sent, hasLength(3));
        expect(sent[1], sent[0]);
        expect(sent[2], isNot(sent[0]));
      },
    );

    testWidgets(
      'con los montos ocultos, el plan, «Apartar», «Poner lo que me falta» y «Borrar aporte» se leen «Monto oculto»',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final money = HomeMoney(format: formatFor(kDefaultRegion), hidden: true, hiddenLabel: 'Monto oculto');
        await pump(
          tester,
          (context) => Column(
            children: [
              opener(context),
              opener(context, quick: false),
              VacaContributionList(
                vaca: Vaca.fromJson(_vaca(personal: true)),
                money: money,
                onDelete: (_) async {},
              ),
            ],
          ),
          hidden: true,
        );
        expect(find.bySemanticsLabel(RegExp('Borrar aporte de Monto oculto')), findsOneWidget);
        await tester.tap(find.text('abrir').first);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(RegExp('Monto oculto · tu plan')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('Apartar Monto oculto')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('••')), findsNothing);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('abrir').last);
        await tester.pumpAndSettle();
        expect(find.bySemanticsLabel(RegExp(r'Poner lo que me falta \(Monto oculto\)')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('••')), findsNothing);
        semantics.dispose();
      },
    );
  });
}

/// Aportes a la medida: guarda el localId de cada envío; el primero queda en duda.
/// Anota el cuerpo de cada aporte y de cada edición, sin servidor.
class _Recorder extends VacasWriter {
  _Recorder(super.ref, this.bodies);
  final List<Map<String, dynamic>> bodies;

  @override
  Future<num> contribute(String id, Map<String, dynamic> body, {required String localId}) async {
    bodies.add(body);
    return body['amount'] as num;
  }

  @override
  Future<void> update(String id, Map<String, dynamic> body) async => bodies.add(body);
}

class _Writer extends VacasWriter {
  _Writer(super.ref, this.sent);
  final List<String> sent;

  @override
  Future<num> contribute(String id, Map<String, dynamic> body, {required String localId}) async {
    sent.add(localId);
    if (sent.length == 1) {
      throw const ApiException(code: ApiCodes.timeout, serverMessage: 'Se venció la espera');
    }
    return body['amount'] as num;
  }
}
