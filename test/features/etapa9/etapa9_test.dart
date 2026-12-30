// Etapa 9: Notificaciones, Consejos, Exportar y Renta. El contrato con el servidor (bandeja y marcar
// leídos, chat con los últimos 10 mensajes, archivo en bytes con su nombre y errores en bytes), lo que
// se calcula en la app (hace cuánto, nombre del archivo) y las pantallas con los textos de la web,
// incluidos los límites del servidor y los periodos sin movimientos.
import 'package:flutter_riverpod/misc.dart' show Override;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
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
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/design/widgets/rinde_line.dart';
import 'package:rinde_mobile/features/account/application/account_providers.dart';
import 'package:rinde_mobile/features/account/data/account_models.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/export/data/export_repository.dart';
import 'package:rinde_mobile/features/export/presentation/export_screen.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/data/home_models.dart' show BudgetLevel, BudgetStatus;
import 'package:rinde_mobile/features/insights/application/insights_providers.dart';
import 'package:rinde_mobile/features/insights/data/month_analytics.dart';
import 'package:rinde_mobile/features/insights/data/insights_repository.dart';
import 'package:rinde_mobile/features/insights/presentation/insights_screen.dart';
import 'package:rinde_mobile/features/notifications/application/notifications_writer.dart';
import 'package:rinde_mobile/features/notifications/application/push_controller.dart';
import 'package:rinde_mobile/features/notifications/data/notification_settings.dart';
import 'package:rinde_mobile/features/notifications/data/notifications_repository.dart';
import 'package:rinde_mobile/features/notifications/data/push_messaging.dart';
import 'package:rinde_mobile/features/notifications/presentation/notifications_screen.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/period/application/period_providers.dart';
import 'package:rinde_mobile/features/period/data/period_models.dart';
import 'package:rinde_mobile/features/renta/presentation/renta_screen.dart';

import '../../support/fake_http.dart';

const _session = Session(
  user: AuthUser(id: 'u1', email: 'ana@rinde.co'),
  accessToken: 'acceso',
  refreshToken: 'refresh',
);
const _t = Tr('es', {});
final _now = DateTime(2026, 11, 24, 10);

Future<ApiClient> _api(FakeHttpAdapter http) async {
  final holder = SessionHolder(MemorySessionStorage(_session));
  await holder.load();
  addTearDown(holder.dispose);
  return ApiClient(
    config: const AppConfig(apiBaseUrl: 'https://api-qa.ejemplo.test', environment: 'qa'),
    session: holder,
    adapter: http,
  );
}

class _Sessions extends SessionController {
  @override
  Future<SessionState> build() async => const SessionState(session: _session);

  void leave() => state = const AsyncData(SessionState());
}

class _FakeNotifications implements NotificationsRepository {
  int marks = 0;
  List<AppNotification> items = [
    AppNotification(
      id: 'n1',
      title: 'Tu tarjeta vence mañana',
      body: 'Paga Mi Visa antes del 25.',
      read: false,
      createdAt: DateTime(2026, 11, 24, 9, 55),
      url: '/app/tarjetas/t1',
    ),
    AppNotification(
      id: 'n2',
      title: 'Presupuesto al 80 %',
      body: 'Alimentación va en 80 %.',
      read: true,
      createdAt: DateTime(2026, 11, 20),
    ),
  ];

  @override
  bool get isDemo => false;

  @override
  Future<List<AppNotification>> list() async => items;

  @override
  Future<void> markAllRead() async => marks++;
}

class _Asked extends PushAskedStore {
  const _Asked();

  @override
  Future<bool> read() async => true;
}

class _Push implements PushMessaging {
  bool allowed = false;

  @override
  bool get available => true;

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<void> _pump(WidgetTester tester, String initial, List<Override> overrides) async {
  // Alto de sobra: las listas construyen todo lo que se revisa.
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(path: Routes.notifications, builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: Routes.insights, builder: (_, _) => const InsightsScreen()),
      GoRoute(path: Routes.export, builder: (_, _) => const ExportScreen()),
      GoRoute(path: Routes.renta, builder: (_, _) => const RentaScreen()),
      for (final path in [Routes.app, Routes.record, Routes.myMoney, Routes.account, '/app/tarjetas/:id'])
        GoRoute(
          path: path,
          builder: (_, s) => Scaffold(body: Text('DESTINO ${s.uri}')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      // Como main.dart: sin reintentos automáticos, el error se ve enseguida.
      retry: (_, _) => null,
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig(apiBaseUrl: '', environment: 'local')),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage()),
        draftStoreProvider.overrideWithValue(MemoryDraftStore()),
        clockProvider.overrideWithValue(() => _now),
        ...overrides,
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: RindeTheme.light,
        builder: (context, child) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('contrato', () {
    test('la bandeja descarta avisos rotos y marcar leídos es POST /notifications/read', () async {
      final http = FakeHttpAdapter(
        (o) => o.method == 'POST'
            ? ResponseBody.fromString('', 204)
            : jsonBody(200, {
                'unread': 1,
                'items': [
                  {
                    'id': 'n1',
                    'title': 'Hola',
                    'body': 'Cuerpo',
                    'url': null,
                    'read': false,
                    'createdAt': '2026-11-24T14:00:00.000Z',
                  },
                  {'id': 'roto'},
                ],
              }),
      );
      final repo = ApiNotificationsRepository(await _api(http));
      final [n] = await repo.list();
      expect((n.id, n.title, n.read, n.url), ('n1', 'Hola', false, null));
      await repo.markAllRead();
      expect(
        [for (final r in http.requests) '${r.method} ${r.path}'],
        ['GET /notifications', 'POST /notifications/read'],
      );
    });

    test('el chat manda los últimos 10 mensajes empezando por una pregunta y lee las fuentes', () async {
      final http = FakeHttpAdapter(
        (_) => jsonBody(200, {
          'reply': 'Gastas más en comida.',
          'toolsUsed': ['resumen_de_movimientos', 42],
        }),
      );
      final messages = <ChatMessage>[
        for (var i = 0; i < 11; i++) (fromUser: i.isEven, text: 'm$i'),
        (fromUser: true, text: '¿En qué gasto más?'),
      ];
      final answer = await InsightsRepository(await _api(http)).ask(messages);
      expect(answer.reply, 'Gastas más en comida.');
      expect(answer.toolsUsed, ['resumen_de_movimientos']);
      final sent = (jsonDecode(jsonEncode(http.requests.single.data)) as Map)['messages'] as List;
      // De los últimos 10 (m2…m10 y la pregunta) se quita la respuesta inicial: arranca en m2.
      expect(sent.first, {'role': 'user', 'text': 'm2'});
      expect(sent.length, 10);
      expect(sent.last, {'role': 'user', 'text': '¿En qué gasto más?'});
      expect(toConversation([(fromUser: false, text: 'hola')]), isEmpty);
    });

    test(
      'una respuesta larga de la IA se reenvía recortada: la API rechaza más de 500 por mensaje',
      () async {
        final http = FakeHttpAdapter((_) => jsonBody(200, {'reply': 'A seis meses, 9 %.', 'toolsUsed': []}));
        await InsightsRepository(await _api(http)).ask([
          (fromUser: true, text: '¿Cuánto paga un CDT a un año?'),
          (fromUser: false, text: 'x' * 620),
          (fromUser: true, text: '¿y a seis meses?'),
        ]);
        final sent = (jsonDecode(jsonEncode(http.requests.single.data)) as Map)['messages'] as List;
        expect([for (final m in sent) ((m as Map)['text'] as String).length], [29, 500, 16]);
      },
    );

    test('exportar baja los bytes con el nombre del servidor; un 422 en bytes conserva NO_DATA', () async {
      final bytes = Uint8List.fromList([1, 2, 3]);
      var fail = false;
      final http = FakeHttpAdapter(
        (o) => fail
            ? ResponseBody.fromBytes(
                utf8.encode(
                  jsonEncode({
                    'error': {'code': 'NO_DATA', 'message': 'No hay movimientos'},
                  }),
                ),
                422,
                headers: {
                  Headers.contentTypeHeader: [Headers.jsonContentType],
                },
              )
            : ResponseBody.fromBytes(
                bytes,
                200,
                headers: {
                  'content-disposition': ['attachment; filename="rinde_2026-11.pdf"'],
                },
              ),
      );
      final repo = ExportRepository(await _api(http));
      final file = await repo.export(ExportFormat.pdf, '2026-11-01', '2026-11-30', detail: false);
      expect(file.bytes, bytes);
      expect(file.filename, 'rinde_2026-11.pdf');
      expect(http.requests.single.uri.query, 'format=pdf&from=2026-11-01&to=2026-11-30&detail=false');

      fail = true;
      await expectLater(
        repo.export(ExportFormat.csv, '2026-11-01', '2026-11-30'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.noData)),
      );
    });

    test('exportar con el acceso vencido: el 401 en bytes renueva la sesión y repite la descarga', () async {
      final bytes = Uint8List.fromList([7, 8, 9]);
      var downloads = 0;
      final http = FakeHttpAdapter((o) {
        if (o.path == '/auth/refresh') {
          return jsonBody(200, {'accessToken': 'acceso-2', 'refreshToken': 'refresh-2'});
        }
        if (downloads++ == 0) {
          return ResponseBody.fromBytes(
            utf8.encode(
              jsonEncode({
                'error': {'code': 'TOKEN_EXPIRED', 'message': 'Token expirado'},
              }),
            ),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        return ResponseBody.fromBytes(bytes, 200);
      });
      final file = await ExportRepository(await _api(http))
          .export(ExportFormat.xlsx, '2026-11-01', '2026-11-30');
      expect(file.bytes, bytes);
      expect(http.to('/auth/refresh'), hasLength(1));
      expect(http.requests.last.headers['Authorization'], 'Bearer acceso-2');
    });

    test('el nombre del archivo nunca trae barras; sin encabezado, el de respaldo', () {
      expect(filenameFrom('attachment; filename="../../x.csv"', 'r.csv'), '.._.._x.csv');
      expect(filenameFrom(null, 'rinde_2026-11-01_2026-11-15.csv'), 'rinde_2026-11-01_2026-11-15.csv');
    });
  });

  test('hace cuánto: ahora, minutos, horas, ayer, días y la fecha pasada una semana', () {
    String ago(DateTime d) => timeAgo(d, _now, kDefaultRegion, _t);
    expect(ago(_now), 'ahora');
    expect(ago(_now.subtract(const Duration(minutes: 5))), 'hace 5 min');
    expect(ago(_now.subtract(const Duration(hours: 3))), 'hace 3 h');
    expect(ago(_now.subtract(const Duration(days: 1))), 'ayer');
    expect(ago(_now.subtract(const Duration(days: 4))), 'hace 4 días');
    expect(ago(DateTime(2026, 10, 12, 10)), '12 oct');
  });

  testWidgets('Notificaciones: las sin leer van en «Nuevas», se marcan leídas una vez y abren su pantalla', (
    tester,
  ) async {
    final repo = _FakeNotifications();
    await _pump(tester, Routes.notifications, [notificationsRepositoryProvider.overrideWithValue(repo)]);
    expect(find.text('Nuevas'), findsOneWidget);
    expect(find.text('Anteriores'), findsOneWidget);
    expect(find.text('hace 5 min'), findsOneWidget);
    expect(repo.marks, 1);

    // Al recargar ya llegan leídos: siguen en «Nuevas» esta visita y no se vuelve a marcar.
    repo.items = [
      for (final n in repo.items)
        AppNotification(
          id: n.id,
          title: n.title,
          body: n.body,
          read: true,
          createdAt: n.createdAt,
          url: n.url,
        ),
    ];
    final container = ProviderScope.containerOf(tester.element(find.byType(NotificationsScreen)));
    container.invalidate(notificationsListProvider);
    await tester.pumpAndSettle();
    expect(find.text('Nuevas'), findsOneWidget);
    expect(repo.marks, 1);

    await tester.tap(find.text('Tu tarjeta vence mañana'));
    await tester.pumpAndSettle();
    expect(find.text('DESTINO /app/tarjetas/t1'), findsOneWidget);
  });

  testWidgets('Notificaciones con avisos: se pueden configurar y dice si el celular los tiene apagados', (
    tester,
  ) async {
    const off = 'Los avisos del celular están apagados: actívalos en los ajustes del teléfono.';
    final push = _Push();
    await _pump(tester, Routes.notifications, [
      notificationsRepositoryProvider.overrideWithValue(_FakeNotifications()),
      pushMessagingProvider.overrideWithValue(push),
      pushAskedStoreProvider.overrideWithValue(const _Asked()),
      reminderSettingsProvider.overrideWith(
        (ref, _) async => const ReminderSettings(times: [], timezone: 'America/Bogota', cardReminders: true),
      ),
    ]);
    expect(find.text(off), findsOneWidget);
    // Ya se había preguntado: el sistema no repite la pregunta y se abren sus ajustes.
    final opened = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(notificationSettingsChannel, (call) async {
      opened.add(call.method);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(notificationSettingsChannel, null));
    await tester.tap(find.text('Activar avisos'));
    await tester.pumpAndSettle();
    expect(opened, ['avisos']);

    // Vuelve de los ajustes con los avisos encendidos: el mensaje se quita solo.
    push.allowed = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text(off), findsNothing);

    await tester.tap(find.text('Configurar avisos'));
    await tester.pumpAndSettle();
    expect(find.text('Recordatorios diarios'), findsOneWidget);
  });

  testWidgets('Notificaciones vacías: el estado de la web', (tester) async {
    await _pump(tester, Routes.notifications, [
      notificationsRepositoryProvider.overrideWithValue(_FakeNotifications()..items = []),
    ]);
    expect(find.text('No tienes notificaciones'), findsOneWidget);
    expect(find.text('Aquí verás tus pagos, tarjetas y presupuestos.'), findsOneWidget);
  });

  group('Consejos', () {
    final reflection = WeekReflection.fromJson({
      'from': '2026-11-23',
      'to': '2026-11-29',
      'expenses': {'count': 2, 'total': 50000},
      'withEmotion': 1,
      'emotions': [
        {'key': 'me_arrepiento', 'count': 1, 'total': 30000},
      ],
      'kakeibo': [
        {'key': 'deseo', 'count': 1, 'total': 30000},
      ],
      'withoutKakeibo': {'count': 1, 'total': 20000},
      'regrets': [
        {'id': 'm9', 'description': 'Domicilio', 'amount': 30000, 'emotion': 'me_arrepiento'},
      ],
      'questions': ['¿Lo volverías a pedir?'],
    });

    testWidgets('los consejos de la IA del servidor y la semana en Kakeibo', (tester) async {
      await _pump(tester, Routes.insights, [
        insightsProvider.overrideWith(
          (ref, _) async => InsightsResult.fromJson({
            'period': 'week',
            'month': '2026-11',
            'from': '2026-11-23',
            'insights': [
              {'type': 'general_tip', 'title': 'Vas bien', 'detail': 'Gastaste 10 % menos.'},
            ],
          }),
        ),
        reflectionProvider.overrideWith((ref, _) async => reflection),
      ]);
      expect(find.text('Esta semana'), findsOneWidget);
      expect(find.text('Vas bien'), findsOneWidget);
      // Título y explicación juntos, como los lee TalkBack.
      expect(tester.getSemantics(find.text('Vas bien')).label, contains('Gastaste 10 % menos.'));
      expect(find.text('Del 23 al 29 de noviembre · cómo gastaste y cómo te sentiste'), findsOneWidget);
      expect(
        find.text('1 de 2 gastos tienen emoción. Puedes ponerla desde el detalle de cada gasto.'),
        findsOneWidget,
      );
      expect(find.text('Sin grupo'), findsOneWidget);
      expect(find.text('¿Lo volverías a pedir?'), findsOneWidget);
      expect(find.text('Renta y DIAN'), findsOneWidget);
      expect(find.text('Pregunta sobre tu plata'), findsOneWidget);
    });

    // B18-15: el servidor deja los abonos y aportes por fuera de «Sin grupo», pero no de `expenses`.
    WeekReflection week({required num need, required num pending, required num expenses}) =>
        WeekReflection.fromJson({
          'from': '2026-11-23',
          'to': '2026-11-29',
          'expenses': {'count': 3, 'total': expenses},
          'kakeibo': [
            {'key': 'necesidad', 'count': need > 0 ? 1 : 0, 'total': need},
          ],
          'withoutKakeibo': {'count': pending > 0 ? 1 : 0, 'total': pending},
          'emotions': const [],
          'regrets': const [],
          'questions': const [],
        });

    Future<void> pumpWeek(WidgetTester tester, WeekReflection data) => _pump(tester, Routes.insights, [
      insightsProvider.overrideWith(
        (ref, _) async => const InsightsResult(period: 'week', month: '2026-11', insights: []),
      ),
      reflectionProvider.overrideWith((ref, _) async => data),
    ]);

    testWidgets('los porcentajes suman 100 aunque la semana traiga un abono', (tester) async {
      await pumpWeek(tester, week(need: 30000, pending: 10000, expenses: 100000));
      expect(
        find.bySemanticsLabel(RegExp('Gastos de la semana por grupo: Necesidad 75 %, Sin grupo 25 %')),
        findsOneWidget,
      );
      expect(find.text('75 %'), findsOneWidget);
      expect(find.text('25 %'), findsOneWidget);
    });

    testWidgets('una semana con solo un abono no muestra una barra vacía', (tester) async {
      await pumpWeek(tester, week(need: 0, pending: 0, expenses: 60000));
      expect(find.text('Tu semana en Kakeibo'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Gastos de la semana por grupo')), findsNothing);
      expect(find.text('Sin grupo'), findsNothing);
    });

    for (final (name, error, expected) in [
      (
        'sin historial',
        const ApiException(code: ApiCodes.insufficientHistory, serverMessage: 'Necesitas una semana.'),
        'Necesitas una semana.',
      ),
      (
        'la IA no responde',
        const ApiException(code: ApiCodes.aiUnavailable, serverMessage: 'x'),
        'Nuestro asistente no está disponible ahora mismo. Inténtalo de nuevo en unos minutos.',
      ),
      (
        'límite del servidor',
        const ApiException(code: ApiCodes.rateLimited, serverMessage: 'Llegaste al límite de hoy.'),
        'Llegaste al límite de hoy.',
      ),
    ]) {
      testWidgets('error: $name', (tester) async {
        await _pump(tester, Routes.insights, [
          insightsProvider.overrideWith((ref, _) => Future<InsightsResult>.error(error)),
          reflectionProvider.overrideWith((ref, _) async => reflection),
          // Sin historial y sin poder leer el mes: queda el aviso del servidor y el botón de anotar.
          periodSummaryProvider.overrideWith(
            (ref, _) => Future<PeriodSummary>.error(const ApiException(code: ApiCodes.network)),
          ),
          homeBudgetsProvider.overrideWith((ref, _) async => const <BudgetStatus>[]),
          homeCategoryNamesProvider.overrideWith((ref, _) async => const <String, String>{}),
        ]);
        expect(find.text(expected), findsOneWidget);
        if (error.code == ApiCodes.insufficientHistory) {
          expect(find.text('Todavía no hay suficiente historial'), findsOneWidget);
          await tester.tap(find.text('Registrar un movimiento'));
          await tester.pumpAndSettle();
          expect(find.text('DESTINO ${Routes.record}'), findsOneWidget);
        }
      });
    }

    testWidgets('«Tu mes en números» con los montos ocultos: ninguna cifra a la vista', (tester) async {
      await _pump(tester, Routes.insights, [
        insightsProvider.overrideWith(
          (ref, _) => Future<InsightsResult>.error(const ApiException(code: ApiCodes.aiUnavailable)),
        ),
        reflectionProvider.overrideWith((ref, _) async => reflection),
        analyticsProvider.overrideWith((ref, _) async => MonthAnalytics.fromJson(_analytics())),
        initialHiddenAmountsProvider.overrideWithValue(true),
      ]);
      await tester.tap(find.text('Salud financiera'));
      await tester.pumpAndSettle();
      expect(find.text('Tu mes en números'), findsOneWidget);
      for (final amount in ['2.310.000', '1.860.000', '142.000', '33.000', '490.000']) {
        expect(find.textContaining(amount), findsNothing, reason: amount);
      }
      expect(find.textContaining('••••••'), findsWidgets);
    });

    testWidgets('Salud financiera: el puntaje abre «Tu mes en números» con la acción y las fórmulas', (
      tester,
    ) async {
      await _pump(tester, Routes.insights, [
        insightsProvider.overrideWith(
          (ref, _) => Future<InsightsResult>.error(const ApiException(code: ApiCodes.aiUnavailable)),
        ),
        reflectionProvider.overrideWith((ref, _) async => reflection),
        analyticsProvider.overrideWith((ref, _) async => MonthAnalytics.fromJson(_analytics())),
      ]);
      expect(find.text('68'), findsOneWidget);
      expect(find.text('Bien'), findsOneWidget);
      expect(find.bySemanticsLabel('Salud financiera: 68 de 100, Bien'), findsOneWidget);
      await tester.tap(find.text('Salud financiera'));
      await tester.pumpAndSettle();
      expect(find.text('Tu mes en números'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Salud financiera: 68 de 100, Bien. Subió 8 puntos frente a octubre'),
        findsOneWidget,
      );
      expect(find.text('Subió 8 puntos frente a octubre'), findsOneWidget);
      expect(find.text('Vuelve a tu ritmo normal'), findsOneWidget);
      expect(find.text('Hasta +12 puntos'), findsOneWidget);
      expect(find.textContaining('te sobrarían'), findsOneWidget);
      expect(find.textContaining('Café', findRichText: true), findsOneWidget);
      expect(find.text('Ahorras el 17,5 % de tus ingresos'), findsOneWidget);
      expect(find.textContaining('promedio de tus 3 meses'), findsNothing);
      await tester.ensureVisible(find.text('Estabilidad'));
      await tester.tap(find.text('Estabilidad'));
      await tester.pumpAndSettle();
      expect(find.textContaining('promedio de tus 3 meses'), findsOneWidget);
      // Con movimiento reducido la flecha gira sin animar; las barras son RindeLine sin moneda.
      expect(
        tester.widgetList<AnimatedRotation>(find.byType(AnimatedRotation)).map((r) => r.duration),
        everyElement(Duration.zero),
      );
      final bars = tester.widgetList<RindeLine>(find.byType(RindeLine));
      expect(bars, isNotEmpty);
      expect(bars.map((l) => (l.height, l.showCoin)), everyElement((6.0, false)));
    });

    testWidgets('sin una semana de historial muestra «tu mes hasta hoy» con el resumen y los presupuestos', (
      tester,
    ) async {
      await _pump(tester, Routes.insights, [
        insightsProvider.overrideWith(
          (ref, _) => Future<InsightsResult>.error(
            const ApiException(code: ApiCodes.insufficientHistory, serverMessage: 'Necesitas una semana.'),
          ),
        ),
        reflectionProvider.overrideWith((ref, _) async => reflection),
        periodSummaryProvider.overrideWith(
          (ref, _) async => PeriodSummary.fromJson({
            'from': '2026-11-01',
            'to': '2026-11-30',
            'income': {'total': 1500000, 'byCategory': const <Object>[]},
            'expense': {
              'total': 425000,
              'byCategory': [
                {'category': 'alimentacion', 'total': 425000, 'percentage': 100},
              ],
            },
            'savings': {'total': 0},
          }),
        ),
        homeBudgetsProvider.overrideWith(
          (ref, _) async => const [
            BudgetStatus(
              category: 'alimentacion',
              amount: 500000,
              consumed: 425000,
              percentage: 85,
              level: BudgetLevel.warning,
            ),
          ],
        ),
        homeCategoryNamesProvider.overrideWith((ref, _) async => {'alimentacion': 'Alimentación'}),
      ]);
      expect(find.text('Alimentación va al 85 %'), findsOneWidget);
      expect(find.text('Tu mayor gasto: Alimentación'), findsOneWidget);
      expect(find.textContaining('Te quedan'), findsNWidgets(2));
      expect(find.text('Necesitas una semana.'), findsNothing);
      expect(find.textContaining('Los consejos con IA llegan'), findsOneWidget);
    });
  });

  testWidgets('Exportar: sin movimientos en el periodo lo dice y no deja descargar', (tester) async {
    final http = FakeHttpAdapter((_) => errorBody(422, 'NO_DATA', 'No hay movimientos'));
    final api = await _api(http);
    await _pump(tester, Routes.export, [exportRepositoryProvider.overrideWithValue(ExportRepository(api))]);
    expect(find.text('rinde_2026-11.xlsx'), findsOneWidget);
    expect(find.text('No hay movimientos en este periodo'), findsOneWidget);
    expect(
      find.text(
        'No tienes movimientos del 1 de noviembre de 2026 al 30 de noviembre de 2026. Prueba con otro periodo.',
      ),
      findsOneWidget,
    );
    final download = tester.widget<RindeButton>(find.widgetWithText(RindeButton, 'Descargar Excel'));
    expect(download.onPressed, isNull);
    expect(http.requests.single.uri.query, 'from=2026-11-01&to=2026-11-30');
  });

  testWidgets('Exportar: la vista previa muestra las cifras del servidor y el PDF su casilla', (
    tester,
  ) async {
    final http = FakeHttpAdapter(
      (_) => jsonBody(200, {
        'totals': {'income': 700000, 'expense': 220000, 'balance': 480000, 'count': 3},
        'expenseByCategory': [
          {'name': 'Alimentación', 'amount': 172000, 'count': 2, 'share': 0.78},
        ],
        'insights': [
          {'kind': 'balance', 'title': 'Te sobró plata', 'detail': 'Ingresaste más de lo que gastaste.'},
        ],
      }),
    );
    final api = await _api(http);
    await _pump(tester, Routes.export, [exportRepositoryProvider.overrideWithValue(ExportRepository(api))]);
    expect(find.text('Alimentación'), findsOneWidget);
    expect(find.text('Incluir el detalle de movimientos'), findsNothing);
    await tester.tap(find.text('Entiende y comparte'));
    await tester.pumpAndSettle();
    expect(find.text('Incluir el detalle de movimientos'), findsOneWidget);
    expect(find.text('Te sobró plata'), findsOneWidget);
    expect(find.text('rinde_2026-11.pdf'), findsOneWidget);
    // Cambiar el formato no vuelve a pedir la vista previa: las cifras son las mismas.
    expect(http.requests.length, 1);
  });

  test('Exportar: el ahorro de la vista previa se lee con y sin los campos nuevos', () {
    final con = ReportPreviewData.fromJson({
      'totals': {'income': 0, 'expense': 80000, 'saving': 1000000.0, 'balance': -1080000, 'count': 2},
      'expenseByCategory': [],
      'insights': [],
      'series': {
        'granularity': 'month',
        'points': [
          {'label': 'dic', 'income': 0, 'expense': 80000, 'saving': 1000000},
        ],
      },
    });
    expect(con.saving, 1000000);
    expect(con.points.single.saving, 1000000);
    final sin = ReportPreviewData.fromJson({
      'totals': {'income': 1, 'expense': 2, 'balance': -1, 'count': 1},
      'expenseByCategory': [],
      'insights': [],
      'series': {
        'points': [
          {'label': 'dic', 'income': 1, 'expense': 2},
        ],
      },
    });
    expect(sin.saving, 0);
    expect(sin.points.single.saving, 0);
  });

  for (final saving in [1000000, 0]) {
    testWidgets('Exportar: la tarjeta Ahorro ${saving > 0 ? 'aparece' : 'no aparece sin ahorro'}', (
      tester,
    ) async {
      final http = FakeHttpAdapter(
        (_) => jsonBody(200, {
          'totals': {'income': 0, 'expense': 80000, 'saving': saving, 'balance': -80000 - saving, 'count': 2},
          'expenseByCategory': [
            {'name': 'Alimentación', 'amount': 80000, 'count': 2, 'share': 1},
          ],
          'insights': [],
        }),
      );
      final api = await _api(http);
      await _pump(tester, Routes.export, [exportRepositoryProvider.overrideWithValue(ExportRepository(api))]);
      expect(find.text('Alimentación'), findsOneWidget);
      expect(find.text('Ahorro'), saving > 0 ? findsOneWidget : findsNothing);
      if (saving > 0) {
        expect(find.textContaining('1.000.000'), findsOneWidget);
        expect(find.textContaining('1.080.000'), findsOneWidget);
      }
    });
  }

  testWidgets(
    'Exportar: cada formato con su vista previa (Excel con sus hojas, PDF su página, CSV tabla y texto)',
    (tester) async {
      final http = FakeHttpAdapter(
        (_) => jsonBody(200, {
          'totals': {'income': 700000, 'expense': 220000, 'balance': 480000, 'count': 3},
          'expenseByCategory': [
            {'name': 'Alimentación', 'amount': 172000, 'count': 2, 'share': 0.78},
          ],
          'series': {
            'granularity': 'day',
            'points': [
              {'label': '1 nov', 'income': 700000, 'expense': 0},
              {'label': '30 nov', 'income': 0, 'expense': 220000},
            ],
          },
          'insights': const <Object>[],
          'hasBudgets': true,
          'csv': {
            'columns': ['Fecha', 'Tipo', 'Categoría', 'Descripción', 'Monto', 'Origen'],
            'rows': [
              ['2026-11-05', 'Gasto', 'Alimentación', 'Almuerzo', 45000, 'Manual'],
              ['2026-11-01', 'Ingreso', 'Salario', 'Pago', 700000, 'Manual'],
            ],
            'text': 'Fecha;Tipo;Categoría;Descripción;Monto;Origen\n2026-11-05;Gasto;Alimentación;Almuerzo;45000;Manual',
          },
        }),
      );
      final api = await _api(http);
      await _pump(tester, Routes.export, [exportRepositoryProvider.overrideWithValue(ExportRepository(api))]);
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      // Excel: el tablero con el periodo, la serie y las hojas del libro (Presupuestos, porque hay).
      expect(find.text('Reporte financiero'), findsOneWidget);
      expect(find.text('Noviembre de 2026'), findsOneWidget);
      expect(find.text('Ingresos y gastos por día'), findsOneWidget);
      expect(find.bySemanticsLabel('Ingresos y gastos por día, del 1 nov al 30 nov'), findsOneWidget);
      for (final sheet in ['Resumen', 'Categorías', 'Evolución', 'Presupuestos']) {
        expect(find.text(sheet), findsOneWidget, reason: sheet);
      }

      // PDF: la primera página, y abajo qué más trae.
      await tap('Entiende y comparte');
      expect(find.text('Tu dinero, en perspectiva'), findsOneWidget);
      expect(find.text('Reporte financiero'), findsNothing);
      expect(
        find.text('Después: movimiento del dinero, gastos destacados y el detalle de tus 3 movimientos.'),
        findsOneWidget,
      );

      // CSV: la tabla con las primeras filas (el monto sin símbolos) y, al cambiar, el texto del archivo.
      await tap('Lleva tus datos');
      expect(find.text('registros'), findsOneWidget);
      expect(find.text('columnas'), findsOneWidget);
      expect(find.text('2026-11-05'), findsOneWidget);
      expect(find.text('45000'), findsOneWidget);
      expect(find.textContaining('Se muestran 2 de 3 filas.'), findsOneWidget);
      await tap('Texto');
      expect(find.textContaining('2026-11-05;Gasto;Alimentación;Almuerzo;45000;Manual'), findsOneWidget);
      expect(find.text('2026-11-05'), findsNothing);
      expect(http.requests.length, 1);
    },
  );

  testWidgets(
    'Exportar con los montos ocultos: el CSV tapa el monto y el texto, el PDF no muestra el detalle',
    (tester) async {
      final http = FakeHttpAdapter(
        (_) => jsonBody(200, {
          'totals': {'income': 700000, 'expense': 390000, 'balance': 310000, 'count': 3},
          'expenseByCategory': [
            {'name': 'Alimentación', 'amount': 390000, 'count': 2, 'share': 1},
          ],
          'insights': [
            {
              'kind': 'balance',
              'title': 'Te sobró plata',
              'detail': 'Ingresaste 310.000 más de lo que gastaste.',
            },
          ],
          'csv': {
            'columns': ['Fecha', 'Tipo', 'Categoría', 'Descripción', 'Monto', 'Origen'],
            'rows': [
              ['2026-11-05', 'Gasto', 'Alimentación', 'Almuerzo', 45000, 'Manual'],
              ['2026-11-06', 'Gasto', 'Alimentación', 'Mercado', 345000, 'Manual'],
            ],
            'text': 'Fecha;Tipo;Categoría;Descripción;Monto;Origen\n2026-11-05;Gasto;Alimentación;Almuerzo;45000;Manual',
          },
        }),
      );
      final api = await _api(http);
      await _pump(tester, Routes.export, [
        exportRepositoryProvider.overrideWithValue(ExportRepository(api)),
        initialHiddenAmountsProvider.overrideWithValue(true),
      ]);
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      // PDF: el título del hallazgo se ve; su detalle (con montos del servidor) no.
      await tap('Entiende y comparte');
      expect(find.text('Te sobró plata'), findsOneWidget);
      expect(find.textContaining('Ingresaste 310.000'), findsNothing);

      // CSV: la columna del monto con la máscara, y el texto del archivo no se muestra.
      await tap('Lleva tus datos');
      expect(find.text('2026-11-05'), findsOneWidget);
      for (final amount in ['45000', '345000']) {
        expect(find.textContaining(amount), findsNothing, reason: amount);
      }
      expect(find.textContaining('••••••'), findsNWidgets(2));
      await tap('Texto');
      expect(find.text('Con los montos ocultos, el texto del archivo no se muestra.'), findsOneWidget);
      expect(find.textContaining('Almuerzo;45000'), findsNothing);
    },
  );

  testWidgets('Exportar: las tres vistas previas caben a 320 de ancho', (tester) async {
    final http = FakeHttpAdapter(
      (_) => jsonBody(200, {
        'totals': {'income': 12500000, 'expense': 9870000, 'balance': 2630000, 'count': 248},
        'expenseByCategory': [
          for (final (i, name) in [
            'Alimentación y mercado del mes',
            'Transporte',
            'Vivienda',
            'Salud',
            'Ocio',
            'Otros',
          ].indexed)
            {'name': name, 'amount': 2000000 - i * 200000, 'count': 3, 'share': 0.2},
        ],
        'series': {
          'granularity': 'day',
          'points': [
            for (var d = 1; d <= 30; d++)
              {'label': '$d nov', 'income': d.isEven ? 400000 : 0, 'expense': 330000},
          ],
        },
        'insights': [
          {
            'kind': 'balance',
            'title': 'Te sobró plata',
            'detail': 'Ingresaste más de lo que gastaste este mes.',
          },
        ],
        'hasBudgets': true,
        'csv': {
          'columns': ['Fecha', 'Tipo', 'Categoría', 'Descripción', 'Monto', 'Origen'],
          'rows': [
            for (var i = 0; i < 5; i++)
              [
                '2026-11-0${i + 1}',
                'Gasto',
                'Alimentación',
                'Mercado grande del mes en el supermercado',
                345000,
                'Manual',
              ],
          ],
          'text': 'Fecha;Tipo;Categoría;Descripción;Monto;Origen\n2026-11-01;Gasto;Alimentación;Mercado;345000;Manual',
        },
      }),
    );
    final api = await _api(http);
    await _pump(tester, Routes.export, [exportRepositoryProvider.overrideWithValue(ExportRepository(api))]);
    tester.view.physicalSize = const Size(320, 2400);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Excel');
    for (final hint in ['Entiende y comparte', 'Lleva tus datos']) {
      await tester.ensureVisible(find.text(hint));
      await tester.tap(find.text(hint));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: hint);
    }
    await tester.ensureVisible(find.text('Texto'));
    await tester.tap(find.text('Texto'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'CSV como texto');
  });

  group('Exportar: compartir', () {
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    late Directory temp;
    late List<String> shared;
    late bool existed;
    late Completer<void> answer;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('rinde-prueba-');
      shared = [];
      existed = false;
      answer = Completer<void>()..complete();
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
      messenger.setMockMethodCallHandler(share, (call) async {
        final path = ((call.arguments as Map)['paths'] as List).single as String;
        shared.add(path);
        existed = File(path).existsSync();
        return 'dev.fluttercommunity.plus/share/success';
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(share, null);
        temp.deleteSync(recursive: true);
      });
    });

    Future<FakeHttpAdapter> open(WidgetTester tester, [List<Override> extra = const []]) async {
      final http = FakeHttpAdapter((o) async {
        if (o.path != '/reports/export') {
          return jsonBody(200, {
            'totals': {'income': 700000, 'expense': 220000, 'balance': 480000, 'count': 3},
            'expenseByCategory': const <Object>[],
            'insights': const <Object>[],
          });
        }
        await answer.future;
        return ResponseBody.fromBytes(
          [1, 2, 3],
          200,
          headers: {
            'content-disposition': ['attachment; filename="rinde_2026-11.xlsx"'],
          },
        );
      });
      final api = await tester.runAsync(() => _api(http));
      await _pump(tester, Routes.export, [
        exportRepositoryProvider.overrideWithValue(ExportRepository(api!)),
        ...extra,
      ]);
      return http;
    }

    /// La descarga y el archivo son E/S real: se esperan fuera del tiempo simulado, hasta que el botón
    /// deja de cargar.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        final button = find.widgetWithText(RindeButton, 'Descargar Excel');
        if (button.evaluate().isNotEmpty && !tester.widget<RindeButton>(button).loading && i > 2) break;
      }
      await tester.pumpAndSettle();
    }

    testWidgets('el archivo sale de una carpeta propia, con su nombre, y se borra al terminar', (
      tester,
    ) async {
      await open(tester);
      await tester.runAsync(() async => tester.tap(find.text('Descargar Excel')));
      await settle(tester);

      expect(shared.single, endsWith('${Platform.pathSeparator}rinde_2026-11.xlsx'));
      expect(existed, isTrue);
      expect(File(shared.single).existsSync(), isFalse);
      expect(File(shared.single).parent.existsSync(), isFalse);
      expect(find.text('Descargado rinde_2026-11.xlsx'), findsOneWidget);
    });

    testWidgets('si la sesión termina mientras baja, el reporte no se abre en la hoja de compartir', (
      tester,
    ) async {
      answer = Completer<void>();
      await open(tester, [sessionControllerProvider.overrideWith(_Sessions.new)]);
      await settle(tester);
      expect(
        tester.widget<RindeButton>(find.widgetWithText(RindeButton, 'Descargar Excel')).onPressed,
        isNotNull,
      );
      await tester.runAsync(() async => tester.tap(find.text('Descargar Excel')));
      await tester.pump();
      final container = ProviderScope.containerOf(tester.element(find.byType(ExportScreen)));
      (container.read(sessionControllerProvider.notifier) as _Sessions).leave();
      await tester.pump();
      answer.complete();
      // El Completer es del tiempo simulado: se suelta con un pump y lo demás es E/S real.
      await tester.pump();
      await settle(tester);

      expect(shared, isEmpty);
    });
  });

  testWidgets('Renta y DIAN: los dos servicios oficiales y la nota de privacidad', (tester) async {
    await _pump(tester, Routes.renta, const []);
    expect(find.text('¿Debo declarar renta?'), findsOneWidget);
    expect(find.text('Ver el calendario tributario'), findsOneWidget);
    expect(
      find.text(
        'Tu documento lo escribes en la página de la DIAN, nunca en Rinde. Esta guía no reemplaza a un contador.',
      ),
      findsOneWidget,
    );
  });
}

/// GET /analytics de un mes con todo: proyección, gastos hormiga y salud financiera.
Map<String, dynamic> _analytics() => {
  'month': '2026-11',
  'day': 24,
  'daysInMonth': 30,
  'empty': false,
  'daily': [
    for (var d = 1; d <= 24; d++) {'day': d, 'total': 900000 + 40000 * d},
  ],
  'previousScore': 60,
  'projection': {
    'available': true,
    'spent': 1860000,
    'projected': 2310000,
    'income': 2800000,
    'balance': 490000,
  },
  'smallExpenses': {
    'threshold': 20000,
    'count': 14,
    'total': 142000,
    'share': 7.7,
    'yearly': 1704000,
    'flagged': true,
    'top': [
      {'description': 'Café', 'count': 6, 'total': 33000},
    ],
  },
  'health': {
    'score': 68,
    'level': 'good',
    'parts': [
      {'key': 'savings', 'points': 21.9, 'value': 17.5},
      {'key': 'budgets', 'points': 16.7, 'value': 2},
      {'key': 'stability', 'points': 13.3, 'value': 14},
      {'key': 'small_expenses', 'points': 15.5, 'value': 7.7},
    ],
  },
};
