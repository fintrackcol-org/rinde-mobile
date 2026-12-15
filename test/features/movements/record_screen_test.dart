import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/features/movements/application/movements_controller.dart'
    show movementDetailProvider, movementsControllerProvider;
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';
import 'package:rinde_mobile/design/widgets/rinde_money_field.dart';
import 'package:rinde_mobile/design/widgets/rinde_skeleton.dart';
import 'package:rinde_mobile/design/widgets/rinde_text_field.dart';
import 'package:rinde_mobile/features/account/data/account_repository.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/cards/application/cards_providers.dart';
import 'package:rinde_mobile/features/cards/data/card_models.dart';
import 'package:rinde_mobile/features/cards/data/cards_repository.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/data/home_models.dart';
import 'package:rinde_mobile/features/home/data/home_repository.dart';
import 'package:rinde_mobile/features/money/data/money_models.dart';
import 'package:rinde_mobile/features/money/data/money_repository.dart';
import 'package:rinde_mobile/features/movements/application/movement_saver.dart';
import 'package:rinde_mobile/features/movements/presentation/record/saved_view.dart'
    show reflectionTurnProvider;
import 'package:rinde_mobile/features/onboarding/data/onboarding_repository.dart'
    show WelcomeStatus, welcomeStatusProvider;
import 'package:rinde_mobile/features/movements/application/recent_categories.dart';
import 'package:rinde_mobile/features/movements/application/voice_capture.dart';
import 'package:rinde_mobile/features/movements/data/voice_repository.dart';
import 'package:rinde_mobile/features/movements/data/attachments_repository.dart';
import 'package:rinde_mobile/features/movements/presentation/widgets/attachments_panel.dart';
import 'package:rinde_mobile/features/movements/data/json_list_store.dart';
import 'package:rinde_mobile/features/movements/data/movements_repository.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/movements/presentation/widgets/category_grid.dart';
import 'package:rinde_mobile/features/movements/presentation/record/movement_form.dart' show ChoiceChipButton;
import 'package:rinde_mobile/features/movements/presentation/record/record_screen.dart';
import 'package:rinde_mobile/features/movements/presentation/record/voice_sheet.dart';
import 'package:rinde_mobile/features/plan/application/plan_providers.dart' show budgetsMonthProvider;
import 'package:rinde_mobile/features/onboarding/presentation/widgets/onboarding_shell.dart';
import 'package:rinde_mobile/core/region/region_provider.dart' show initialRegionProvider;
import 'package:rinde_mobile/features/movements/data/exchange_rates_repository.dart';

import '../../support/card_fixtures.dart';
import '../../support/fake_cards_repository.dart';
import '../../support/fake_home_repository.dart';
import '../../support/fake_money_repository.dart';
import '../../support/fake_movements_repository.dart';
import '../../support/home_fixtures.dart';

import 'package:flutter/semantics.dart' show SemanticsAction;

const _ana = Session(
  user: AuthUser(id: 'a', email: 'ana@rinde.co', name: 'Ana'),
  accessToken: 'a',
  refreshToken: 'r',
);

class _Sessions extends SessionController {
  _Sessions(this.session);
  final Session session;

  @override
  Future<SessionState> build() => SynchronousFuture(SessionState(session: session));

  /// Otra cuenta entra en el mismo proceso (cerrar sesión y entrar con otra).
  void become(Session other) => state = AsyncData(SessionState(session: other));
}

const _categories = CategoryLists(
  expense: [
    CategoryOption(key: 'alimentacion', name: 'Alimentación'),
    CategoryOption(key: 'transporte', name: 'Transporte'),
    CategoryOption(key: 'vivienda', name: 'Vivienda'),
    CategoryOption(key: 'salud', name: 'Salud'),
    CategoryOption(key: 'ocio', name: 'Ocio'),
    // Siete a la vista en Anotar: «Educación» queda detrás de «Ver todas».
    CategoryOption(key: 'ropa_accesorios', name: 'Ropa'),
    CategoryOption(key: 'tecnologia', name: 'Tecnología'),
    CategoryOption(key: 'educacion', name: 'Educación'),
    CategoryOption(key: 'otros', name: 'Otros'),
  ],
  income: [CategoryOption(key: 'salario', name: 'Salario')],
);

late FakeMovementsRepository repo;
late FakeCardsRepository cards;
late MemoryJsonListStore store;
late MemoryJsonListStore recentStore;
final inputs = <MovementInput>[];

/// Solo crear categoría: devuelve la clave que el servidor le puso.
class _Accounts implements AccountRepository {
  final created = <(String, String, String, String)>[];

  @override
  bool get isDemo => false;

  @override
  Future<String> createCategory({
    required String name,
    required String type,
    required String icon,
    required String color,
  }) async {
    created.add((name, type, icon, color));
    return 'mascotas';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Lo que devolvería el servidor tras guardar la reflexión: el gasto con la emoción y el Kakeibo pedidos.
Movement _reflected(String id, MovementInput input) => Movement(
  id: id,
  type: MovementType.expense,
  amount: 1000,
  description: 'Café',
  source: 'manual',
  date: '2026-11-20',
  emotion: input.emotion,
  kakeibo: input.kakeibo,
);

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  String initial = '/app/anotar',
  Session session = _ana,
  Size size = const Size(390, 844),
  double textScale = 1,
  ThemeData? theme,
  FakeHomeRepository? home,
  AccountRepository? accounts,
  VoiceCapture? mic,
  VoiceRepository? whisper,
  AttachmentsRepository? attachments,
  PickPhoto? pick,
  Region? region,
  ExchangeRatesRepository? rates,
  FakeMoneyRepository? money,
  DateTime Function()? clock,
  List<Override> extraOverrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/app',
    routes: [
      GoRoute(
        path: '/app',
        builder: (_, _) => const Scaffold(body: Text('INICIO')),
        routes: [
          GoRoute(
            path: 'anotar',
            builder: (_, state) => RecordScreen(
              initialType: state.uri.queryParameters['tipo'] == 'ingreso'
                  ? MovementType.income
                  : MovementType.expense,
              initialCard: state.uri.queryParameters['tarjeta'],
              typeChosen: state.uri.queryParameters.containsKey('tipo'),
            ),
          ),
          GoRoute(
            path: 'transacciones/:id/editar',
            builder: (_, state) => EditMovementScreen(movementId: state.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        sessionControllerProvider.overrideWith(() => _Sessions(session)),
        movementsRepositoryProvider.overrideWithValue(repo),
        cardsRepositoryProvider.overrideWithValue(cards),
        pendingStoreProvider.overrideWithValue(store),
        recentCategoriesStoreProvider.overrideWithValue(recentStore),
        clockProvider.overrideWithValue(clock ?? () => DateTime(2026, 11, 22, 10)),
        homeRepositoryProvider.overrideWithValue(home ?? FakeHomeRepository()),
        if (accounts != null) accountRepositoryProvider.overrideWithValue(accounts),
        if (mic != null) voiceCaptureProvider.overrideWithValue(mic),
        if (whisper != null) voiceRepositoryProvider.overrideWithValue(whisper),
        if (attachments != null) attachmentsRepositoryProvider.overrideWithValue(attachments),
        if (pick != null) pickPhotoProvider.overrideWithValue(pick),
        if (region != null) initialRegionProvider.overrideWithValue(region),
        if (rates != null) exchangeRatesRepositoryProvider.overrideWithValue(rates),
        moneyRepositoryProvider.overrideWithValue(money ?? FakeMoneyRepository()),
        ...extraOverrides,
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: theme ?? RindeTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(router.push(initial));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.text('INICIO', skipOffstage: false)));
}

String _m(num v) => formatFor(kDefaultRegion).money(v);

/// Un PNG de 1×1 de verdad: la miniatura lo dibuja.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

/// Soportes en memoria que anotan qué se subió.
class _Uploads extends DemoAttachmentsRepository {
  final names = <String>[];

  @override
  Future<Attachment> upload(String movementId, Uint8List bytes, String name) {
    names.add(name);
    return super.upload(movementId, bytes, name);
  }
}

/// Micrófono de mentira: el volumen lo manda la prueba.
class _Mic implements VoiceCapture {
  _Mic({this.allowed = true});
  final bool allowed;
  final levels = StreamController<double>();
  var cancelled = false;

  @override
  Future<bool> permission() async => allowed;

  @override
  Future<Stream<double>> start() async => levels.stream;

  @override
  Future<(Uint8List, String)?> stop() async => (Uint8List.fromList([1, 2, 3]), 'audio/mp4');

  @override
  Future<void> cancel() async => cancelled = true;

  /// Sin esperar: si nunca se grabó, nadie escuchó el flujo y close() no terminaría.
  void close() => unawaited(levels.close());
}

/// Un micrófono que se abre más de una vez (dos dictados en el mismo formulario); se detiene con «Listo».
class _MicAgain extends _Mic {
  @override
  Future<Stream<double>> start() async => const Stream.empty();
}

/// Tasas de cambio de mentira: anota qué se pidió y responde lo que diga la prueba.
class _Rates implements ExchangeRatesRepository {
  _Rates(this.answer);
  final Future<ExchangeRate> Function(String from, String to, String date) answer;
  final asked = <(String, String, String)>[];

  @override
  Future<ExchangeRate> rate(String from, String to, String date) {
    asked.add((from, to, date));
    return answer(from, to, date);
  }
}

class _Whisper implements VoiceRepository {
  _Whisper(this.reply);
  final FutureOr<String> Function() reply;

  @override
  Future<String> transcribe(Uint8List audio, String mimeType) async => reply();
}

Finder get _amount => find.byType(TextField).at(0);
Finder get _description => find.byType(TextField).at(1);
Finder get _cuotas =>
    find.descendant(of: find.widgetWithText(RindeTextField, 'Cuotas'), matching: find.byType(TextField));
Finder _save([String label = 'Guardar gasto']) => find.textContaining(label);

Future<void> _fill(WidgetTester tester, {String amount = '12500', String description = 'Almuerzo'}) async {
  await tester.enterText(_amount, amount);
  await tester.enterText(_description, description);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Las vibraciones pedidas en la prueba (HapticFeedback va por el canal de la plataforma).
List<Object?> _haptics(WidgetTester tester) {
  final calls = <Object?>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments);
    return null;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return calls;
}

void main() {
  setUp(() {
    repo = FakeMovementsRepository()..onCategories = () async => _categories;
    cards = FakeCardsRepository();
    store = MemoryJsonListStore();
    recentStore = MemoryJsonListStore();
    inputs.clear();
    repo.onCreate = (input, localId) async {
      inputs.add(input);
      return Movement(
        id: 'srv-1',
        type: input.type,
        amount: input.amount,
        description: input.description,
        source: input.category == null ? 'ia' : 'manual',
        date: input.date,
        category: input.category ?? 'alimentacion',
      );
    };
  });

  testWidgets('Guardar sin datos marca el monto y luego la descripción, sin llamar al servidor', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Anotar un gasto'), findsOneWidget);
    await _tap(tester, _save());
    expect(find.text('Escribe cuánto gastaste.'), findsOneWidget);
    await tester.enterText(_amount, '12500');
    await _tap(tester, _save());
    expect(find.text('Escribe en qué fue, p. ej. «almuerzo».'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('create')), isEmpty);
  });

  testWidgets('guarda con la IA por defecto, hoy, y abre el cierre «Gasto guardado»', (tester) async {
    await _pump(tester);
    await _fill(tester);
    expect(_save('Guardar gasto · '), findsOneWidget);
    await _tap(tester, _save());
    final input = inputs.single;
    expect(input.type, MovementType.expense);
    expect(input.amount, 12500);
    expect(input.description, 'Almuerzo');
    expect(input.date, '2026-11-22');
    expect(input.category, isNull);
    expect(find.text('Gasto guardado'), findsOneWidget);
    expect(find.textContaining('Almuerzo · '), findsOneWidget);
    // Sin presupuesto de la categoría: la que eligió la IA.
    expect(find.text('Categoría (sugerida por IA)'), findsOneWidget);
    expect(find.text('Alimentación'), findsOneWidget);
    expect(find.text('¿Cómo te sentiste?'), findsOneWidget);
    await _tap(tester, find.text('Volver al inicio'));
    expect(find.text('INICIO'), findsOneWidget);
  });

  testWidgets('«Cambiar» en el cierre abre la edición en su lugar', (tester) async {
    repo.onGet = (_) async => const Movement(
      id: 'srv-1',
      type: MovementType.expense,
      amount: 12500,
      description: 'Almuerzo',
      source: 'ia',
      date: '2026-11-22',
      category: 'alimentacion',
    );
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Cambiar'));
    expect(find.text('Gasto guardado'), findsNothing);
    expect(find.text('Guardar cambios'), findsOneWidget);
    expect(repo.calls, contains('get srv-1'));
  });

  testWidgets('editar: sin cambios atrás no pregunta; con un cambio pregunta «¿Salir sin guardar?»', (
    tester,
  ) async {
    repo.onGet = (_) async => const Movement(
      id: 'srv-1',
      type: MovementType.expense,
      amount: 12500,
      description: 'Almuerzo',
      source: 'ia',
      date: '2026-11-22',
      category: 'alimentacion',
    );
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Cambiar'));
    await tester.enterText(find.widgetWithText(TextField, 'Almuerzo'), 'Almuerzo y jugo');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    await _tap(tester, find.text('Seguir editando'));
    expect(find.text('Guardar cambios'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Almuerzo y jugo'), 'Almuerzo');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Salir sin guardar?'), findsNothing);
    expect(find.text('Guardar cambios'), findsNothing);
  });

  testWidgets('editar: mientras guarda, atrás no sale ni dice que se perderá', (tester) async {
    repo.onGet = (_) async => const Movement(
      id: 'srv-1',
      type: MovementType.expense,
      amount: 12500,
      description: 'Almuerzo',
      source: 'ia',
      date: '2026-11-22',
      category: 'alimentacion',
    );
    final done = Completer<Movement>();
    repo.onUpdate = (id, input) => done.future;
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Cambiar'));
    await tester.enterText(find.widgetWithText(TextField, 'Almuerzo'), 'Almuerzo y jugo');
    await tester.pump();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('¿Salir sin guardar?'), findsNothing);
    expect(find.text('Editar movimiento'), findsWidgets);
    done.complete(movementOf('srv-1'));
    await tester.pumpAndSettle();
    expect(find.text('Cambios guardados.'), findsOneWidget);
  });

  testWidgets('un gasto de antes del día del saldo: el saldo de ahora y por qué puede no cambiar', (
    tester,
  ) async {
    final money = FakeMoneyRepository()
      ..onProfile = () async =>
          const MoneyProfile(welcomeDone: true, balance: 500000, balanceAt: '2026-11-22T12:00:00Z');
    final home = FakeHomeRepository()..onPlan = (() async => planOf(money: 500000));
    await _pump(tester, money: money, home: home);
    await _fill(tester, description: 'ayer taxi');
    await _tap(tester, _save());
    expect(inputs.single.date, '2026-11-21');
    expect(
      find.text(
        'Si tu saldo no cambió, es porque este movimiento es de antes del 22 de noviembre, cuando nos dijiste cuánto tenías.',
      ),
      findsOneWidget,
    );
    expect(find.text('Tu saldo ahora'), findsOneWidget);
  });

  testWidgets('el cierre: saldo de ahora, lo que queda del presupuesto y la alerta del servidor', (
    tester,
  ) async {
    final home = FakeHomeRepository()
      ..onPlan = (() async => planOf(money: 400000))
      ..onBudgets = () async => [
        budgetOf(
          BudgetLevel.warning,
          category: 'alimentacion',
          amount: 450000,
          consumed: 400000,
          percentage: 88.89,
        ),
      ];
    await _pump(tester, home: home);
    await _fill(tester);
    await _tap(tester, _save());
    expect(home.calls, contains('budgets 2026-11'));
    expect(find.text('Tu saldo ahora'), findsOneWidget);
    expect(find.textContaining('400.000'), findsOneWidget);
    expect(find.text('Te quedan en Alimentación'), findsOneWidget);
    expect(find.textContaining('50.000'), findsOneWidget);
    expect(
      find.textContaining(
        'Cerca del límite. Llevas el 88,89 % del presupuesto de Alimentación',
        findRichText: true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('el cierre vibra una sola vez cuando el servidor confirma', (tester) async {
    final haptics = _haptics(tester);
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Gasto guardado'), findsOneWidget);
    expect(haptics, ['HapticFeedbackType.lightImpact']);
  });

  testWidgets('con el presupuesto superado el cierre no vibra: pasarse no se celebra', (tester) async {
    final haptics = _haptics(tester);
    final home = FakeHomeRepository()
      ..onBudgets = () async => [budgetOf(BudgetLevel.exceeded, category: 'alimentacion', percentage: 104)];
    await _pump(tester, home: home);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.textContaining('Presupuesto superado', findRichText: true), findsOneWidget);
    expect(haptics, isEmpty);
  });

  testWidgets('mientras llegan las cifras nuevas se ve el bloque de carga, nunca las de antes', (
    tester,
  ) async {
    final plan = Completer<MoneyPlan>();
    final budgets = Completer<List<BudgetStatus>>();
    final home = FakeHomeRepository()
      ..onPlan = (() async => planOf(money: 300000))
      ..onBudgets = () async => [
        budgetOf(BudgetLevel.none, category: 'alimentacion', amount: 450000, consumed: 100000),
      ];
    final container = await _pump(tester, home: home);
    // Antes de guardar ya estaban en memoria el saldo y el presupuesto viejos.
    await container.read(homePlanProvider(container.read(accountProvider)).future);
    // Planear abierto detrás mantiene vivos los presupuestos del mes.
    final month = budgetsMonthProvider((container.read(accountProvider), '2026-11'));
    container.listen(month, (_, _) {});
    await container.read(month.future);
    home
      ..onPlan = (() => plan.future)
      ..onBudgets = () => budgets.future;
    await _fill(tester);
    await tester.ensureVisible(_save());
    await tester.tap(_save());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Gasto guardado'), findsOneWidget);
    expect(find.byType(RindeSkeleton), findsOneWidget);
    expect(find.textContaining('300.000'), findsNothing);
    expect(find.text('Te quedan en Alimentación'), findsNothing);
    plan.complete(planOf(money: 287500));
    budgets.complete([
      budgetOf(BudgetLevel.none, category: 'alimentacion', amount: 450000, consumed: 112500),
    ]);
    await tester.pumpAndSettle();
    expect(find.byType(RindeSkeleton), findsNothing);
    expect(find.textContaining('287.500'), findsOneWidget);
    expect(find.text('Te quedan en Alimentación'), findsOneWidget);
    expect(find.textContaining('337.500'), findsOneWidget);
  });

  testWidgets('al tocar una cara las cifras ya confirmadas se quedan mientras se vuelven a pedir', (
    tester,
  ) async {
    final home = FakeHomeRepository()
      ..onPlan = (() async => planOf(money: 400000))
      ..onBudgets = () async => [
        budgetOf(
          BudgetLevel.warning,
          category: 'alimentacion',
          amount: 450000,
          consumed: 400000,
          percentage: 88.89,
        ),
      ];
    await _pump(tester, home: home);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Te quedan en Alimentación'), findsOneWidget);
    // Guardar la cara vuelve a pedir el saldo y los presupuestos; esta vez no responden.
    home
      ..onPlan = (() => Completer<MoneyPlan>().future)
      ..onBudgets = () => Completer<List<BudgetStatus>>().future;
    await tester.tap(find.text('Normal'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Anotado como «Normal»'), findsOneWidget);
    expect(find.byType(RindeSkeleton), findsNothing);
    expect(find.textContaining('400.000'), findsOneWidget);
    expect(find.text('Te quedan en Alimentación'), findsOneWidget);
    expect(find.textContaining('Cerca del límite', findRichText: true), findsOneWidget);
  });

  testWidgets('si los presupuestos venían de un error, espera la cifra nueva para decidir si vibra', (
    tester,
  ) async {
    final haptics = _haptics(tester);
    final home = FakeHomeRepository()
      ..onBudgets = () async => throw const ApiException(code: ApiCodes.network);
    final container = await _pump(tester, home: home);
    // Planear abierto detrás se quedó con el error de cuando no había señal.
    final month = budgetsMonthProvider((container.read(accountProvider), '2026-11'));
    container.listen(month, (_, _) {});
    await expectLater(container.read(month.future), throwsA(isA<ApiException>()));
    final fresh = Completer<List<BudgetStatus>>();
    home.onBudgets = () => fresh.future;
    await _fill(tester);
    await tester.ensureVisible(_save());
    await tester.tap(_save());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Gasto guardado'), findsOneWidget);
    expect(haptics, isEmpty);
    fresh.complete([budgetOf(BudgetLevel.exceeded, category: 'alimentacion', percentage: 104)]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Presupuesto superado', findRichText: true), findsOneWidget);
    expect(haptics, isEmpty);
  });

  testWidgets('si el saldo nuevo no llega, el cierre no muestra esa fila', (tester) async {
    final home = FakeHomeRepository()
      ..onPlan = (() async => throw const ApiException(code: ApiCodes.network));
    await _pump(tester, home: home);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Gasto guardado'), findsOneWidget);
    expect(find.text('Tu saldo ahora'), findsNothing);
    expect(find.byType(RindeSkeleton), findsNothing);
  });

  testWidgets('«¿Cómo te sentiste?» del cierre guarda solo la emoción; «Ahora no» lo quita', (tester) async {
    Map<String, dynamic>? body;
    repo.onUpdate = (id, input) async {
      body = input.changesFrom(repo.froms.last!);
      return movementOf(id);
    };
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Valió la pena'));
    expect(body, {'emotion': 'valio_la_pena'});
    expect(find.textContaining('Anotado como «Valió la pena»'), findsOneWidget);
    await _tap(tester, find.text('Ahora no'));
    expect(find.text('¿Cómo te sentiste?'), findsNothing);
  });

  testWidgets('«Anotar otro» abre el formulario en blanco con un borrador nuevo', (tester) async {
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Anotar otro'));
    expect(find.text('Anotar un gasto'), findsOneWidget);
    expect(find.text('Almuerzo'), findsNothing);
    await _fill(tester);
    await _tap(tester, _save());
    expect(repo.localIds, hasLength(2));
    expect(repo.localIds.toSet(), hasLength(2));
  });

  testWidgets('soportes: la foto elegida en «Más detalles» se sube al guardar y el cierre lo dice', (
    tester,
  ) async {
    final files = _Uploads();
    await _pump(
      tester,
      attachments: files,
      pick: ({required camera}) async => (bytes: _png, name: 'recibo.png'),
    );
    await _tap(tester, find.textContaining('Más detalles'));
    await _tap(tester, find.text('Tomar foto'));
    expect(find.text('recibo.png'), findsOneWidget);
    expect(find.textContaining('1 soporte'), findsOneWidget);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('1 soporte adjunto.'), findsOneWidget);
    expect(files.names, ['recibo.png']);
    // Deshacer borraría también el soporte subido: no se ofrece.
    expect(find.text('Deshacer'), findsNothing);
  });

  group('dictar (FT-0013, VoiceEntryPanel.jsx)', () {
    Future<_Mic> dictate(
      WidgetTester tester, {
      _Mic? mic,
      FutureOr<String> Function()? reply,
      String initial = '/app/anotar',
      Region? region,
    }) async {
      mic ??= _Mic();
      addTearDown(mic.close);
      await _pump(
        tester,
        initial: initial,
        region: region,
        mic: mic,
        whisper: _Whisper(reply ?? () => 'almuerzo 15 mil'),
      );
      await _tap(tester, find.byTooltip('Dictarlo'));
      return mic;
    }

    /// Un botón de la hoja (el formulario de atrás tiene otro «Guardar gasto»).
    Finder inSheet(String text) => find.descendant(of: find.byType(VoiceSheet), matching: find.text(text));

    testWidgets('con movimiento reducido la onda queda quieta aunque la voz suba', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final mic = await dictate(tester);
      List<double> heights() => [
        for (final e
            in find
                .descendant(of: find.byType(VoiceSheet), matching: find.byType(AnimatedContainer))
                .evaluate())
          if (tester.getSize(find.byWidget(e.widget)).width == 4)
            tester.getSize(find.byWidget(e.widget)).height,
      ];
      final still = heights();
      expect(still, hasLength(7));
      for (var i = 0; i < 5; i++) {
        mic.levels.add(0.8);
        await tester.pump(const Duration(milliseconds: 80));
      }
      expect(find.text('Habla ahora…'), findsOneWidget);
      expect(heights(), still);
    });

    testWidgets('se detiene sola tras 1,5 s de silencio y «Editar antes de guardar» llena el formulario', (
      tester,
    ) async {
      final mic = await dictate(tester);
      expect(find.text('Habla ahora…'), findsOneWidget);
      // Fondo, voz y silencio (el primer volumen callado todavía arrastra la voz por el suavizado).
      for (final level in [
        0.0,
        0.0,
        0.05,
        0.05,
        0.05,
        0.6,
        0.6,
        0.6,
        0.6,
        0.6,
        for (var i = 0; i < 15; i++) 0.05,
      ]) {
        mic.levels.add(level);
      }
      await tester.pump();
      expect(find.text('Habla ahora…'), findsOneWidget, reason: 'todavía escucha');
      mic.levels.add(0.05);
      await tester.pumpAndSettle();
      expect(find.text('“almuerzo 15 mil”'), findsOneWidget);
      expect(find.text(_m(15000)), findsOneWidget);
      // Sin fecha dicha, el día con que se guardaría: el del formulario.
      expect(find.text('Almuerzo · hoy', findRichText: true), findsOneWidget);
      expect(find.text('La IA elige la categoría al guardar.'), findsOneWidget);
      await _tap(tester, find.text('Editar antes de guardar'));
      expect(find.text('15.000'), findsOneWidget);
      expect(inputs, isEmpty, reason: 'editar no guarda');
      await _tap(tester, _save());
      expect((inputs.single.amount, inputs.single.description), (15000, 'Almuerzo'));
    });

    testWidgets('«Guardar gasto» de la hoja guarda un solo movimiento con lo dictado y abre el cierre', (
      tester,
    ) async {
      await dictate(tester, reply: () => 'ayer taxi 9 mil');
      await _tap(tester, find.text('Listo'));
      await _tap(tester, inSheet('Guardar gasto'));
      final input = inputs.single;
      expect(
        (input.type, input.amount, input.description, input.date, input.category),
        (MovementType.expense, 9000, 'Taxi', '2026-11-21', null),
      );
      expect(repo.localIds, hasLength(1));
      expect(find.byType(VoiceSheet), findsNothing);
      expect(find.text('Gasto guardado'), findsOneWidget);
    });

    testWidgets('dos toques seguidos en «Guardar gasto» guardan uno y no cierran Anotar', (tester) async {
      await dictate(tester);
      await _tap(tester, find.text('Listo'));
      await tester.tap(inSheet('Guardar gasto'));
      await tester.tap(inSheet('Guardar gasto'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(inputs, hasLength(1));
      expect(find.text('Gasto guardado'), findsOneWidget);
      expect(find.text('INICIO'), findsNothing);
    });

    testWidgets('sin conexión lo dictado queda en la cola con el mismo cierre', (tester) async {
      await dictate(tester);
      repo.onCreate = (_, _) async => throw const ApiException(code: ApiCodes.network);
      await _tap(tester, find.text('Listo'));
      await _tap(tester, inSheet('Guardar gasto'));
      expect(find.text('Gasto guardado en tu celular'), findsOneWidget);
      expect(find.text('Guardado sin conexión. Se sincronizará cuando vuelva internet.'), findsOneWidget);
      expect(store.data['a'], contains('Almuerzo'));
    });

    testWidgets('sin monto no se guarda directo: «Completar» lleva al formulario', (tester) async {
      await dictate(tester, reply: () => 'almuerzo');
      await _tap(tester, find.text('Listo'));
      expect(find.text('No escuchamos el monto: repítelo o escríbelo en el formulario.'), findsOneWidget);
      expect(inSheet('Guardar gasto'), findsNothing);
      expect(find.text('Editar antes de guardar'), findsNothing);
      await _tap(tester, find.text('Completar'));
      expect(find.byType(VoiceSheet), findsNothing);
      expect(find.text('Almuerzo'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('create')), isEmpty);
    });

    testWidgets('con dos montos se elige uno antes de guardar; «me pagaron» guarda un ingreso', (
      tester,
    ) async {
      await dictate(tester, reply: () => 'me pagaron 2 turnos de 50 mil');
      await _tap(tester, find.text('Listo'));
      expect(find.text('Dijiste más de un número. ¿Cuánto fue?'), findsOneWidget);
      expect(inSheet('Ingreso'), findsOneWidget);
      await _tap(tester, inSheet('Guardar ingreso'));
      expect(inSheet('Guardar ingreso'), findsOneWidget, reason: 'sin elegir no se guarda');
      await _tap(tester, find.textContaining(_m(100000)));
      await _tap(tester, inSheet('Guardar ingreso'));
      expect((inputs.single.type, inputs.single.amount), (MovementType.income, 100000));
      expect(find.text('Ingreso guardado'), findsOneWidget);
    });

    testWidgets('con ?tipo=ingreso lo dictado se guarda como ingreso aunque no diga «me pagaron»', (
      tester,
    ) async {
      await dictate(tester, initial: '/app/anotar?tipo=ingreso', reply: () => 'freelance 900 mil');
      await _tap(tester, find.text('Listo'));
      expect(inSheet('Ingreso'), findsOneWidget);
      await _tap(tester, inSheet('Guardar ingreso'));
      expect((inputs.single.type, inputs.single.amount), (MovementType.income, 900000));
    });

    testWidgets('con ?tipo=gasto (el primer gasto del inicio) «me pagaron 50 mil» se guarda como ingreso', (
      tester,
    ) async {
      await dictate(tester, initial: '/app/anotar?tipo=gasto', reply: () => 'me pagaron 50 mil');
      await _tap(tester, find.text('Listo'));
      expect(inSheet('Ingreso'), findsOneWidget);
      await _tap(tester, inSheet('Guardar ingreso'));
      expect(
        (inputs.single.type, inputs.single.description, inputs.single.amount),
        (MovementType.income, 'Pago recibido', 50000),
      );
    });

    testWidgets('el tipo de un dictado no amarra al siguiente: lo que se dice manda', (tester) async {
      var n = 0;
      await dictate(tester, mic: _MicAgain(), reply: () => n++ == 0 ? 'me pagaron' : 'almuerzo 15 mil');
      await _tap(tester, find.text('Listo'));
      expect(inSheet('Ingreso'), findsOneWidget);
      await _tap(tester, find.text('Completar'));
      await _tap(tester, find.byTooltip('Dictarlo'));
      await _tap(tester, find.text('Listo'));
      expect(inSheet('Gasto'), findsOneWidget);
      await _tap(tester, inSheet('Guardar gasto'));
      expect((inputs.single.type, inputs.single.amount), (MovementType.expense, 15000));
    });

    testWidgets('con una categoría ya elegida la hoja no dice que la elige la IA y se guarda con ella', (
      tester,
    ) async {
      final mic = _Mic();
      addTearDown(mic.close);
      await _pump(tester, mic: mic, whisper: _Whisper(() => 'almuerzo 15 mil'));
      await _tap(tester, find.text('Transporte'));
      await _tap(tester, find.byTooltip('Dictarlo'));
      await _tap(tester, find.text('Listo'));
      expect(find.text('La IA elige la categoría al guardar.'), findsNothing);
      await _tap(tester, inSheet('Guardar gasto'));
      expect(inputs.single.category, 'transporte');
    });

    testWidgets('un monto grande pide el segundo toque en la hoja y no vuelve a preguntar', (tester) async {
      await dictate(tester, reply: () => 'arriendo 6 millones');
      await _tap(tester, find.text('Listo'));
      await _tap(tester, inSheet('Guardar gasto'));
      expect(find.textContaining('¿Seguro que son'), findsOneWidget);
      expect(inputs, isEmpty);
      await _tap(tester, inSheet('Sí, guardar'));
      expect(inputs.single.amount, 6000000);
      expect(find.text('Gasto guardado'), findsOneWidget);
    });

    testWidgets('con ?tarjeta= el gasto dictado va con esa tarjeta, como al tocar «Guardar gasto»', (
      tester,
    ) async {
      cards.onList = () async => [creditCard(id: 't1', name: 'Mi Visa', last4: '4242')];
      await dictate(tester, initial: '/app/anotar?tarjeta=t1');
      await _tap(tester, find.text('Listo'));
      await _tap(tester, inSheet('Guardar gasto'));
      expect((inputs.single.card, inputs.single.installments), ('t1', 1));
    });

    testWidgets('de viaje no se guarda directo: se completa en el formulario para elegir la moneda', (
      tester,
    ) async {
      await dictate(
        tester,
        region: const Region(country: 'MX', currency: 'COP', language: 'es'),
      );
      await _tap(tester, find.text('Listo'));
      expect(inSheet('Guardar gasto'), findsNothing);
      await _tap(tester, find.text('Completar'));
      expect(find.text('MXN'), findsOneWidget);
      expect(inputs, isEmpty);
    });

    testWidgets('sin permiso del micrófono lo explica y deja escribir', (tester) async {
      await dictate(tester, mic: _Mic(allowed: false));
      expect(find.text('Rinde no puede usar el micrófono'), findsOneWidget);
      await _tap(tester, find.text('Escribir en vez de hablar'));
      expect(find.text('Rinde no puede usar el micrófono'), findsNothing);
      expect(find.byTooltip('Dictarlo'), findsOneWidget);
    });

    testWidgets('sin internet no ofrece repetir; con 429 sí', (tester) async {
      await dictate(tester, reply: () => throw const ApiException(code: ApiCodes.network));
      await _tap(tester, find.text('Listo'));
      expect(find.text('Dictar necesita internet'), findsOneWidget);
      expect(find.text('Intentar de nuevo'), findsNothing);
      await dictate(tester, reply: () => throw const ApiException(code: ApiCodes.rateLimited, status: 429));
      await _tap(tester, find.text('Listo'));
      expect(find.text('El dictado está muy ocupado'), findsOneWidget);
      expect(find.text('Intentar de nuevo'), findsOneWidget);
    });

    testWidgets('«Cancelar» descarta lo grabado', (tester) async {
      final mic = await dictate(tester);
      await _tap(tester, find.text('Cancelar'));
      expect(mic.cancelled, isTrue);
      expect(find.text('Habla ahora…'), findsNothing);
    });

    testWidgets('320 × 568 con letra al 130 %: la hoja y la elección del monto no se desbordan', (
      tester,
    ) async {
      final mic = _Mic();
      addTearDown(mic.close);
      await _pump(
        tester,
        size: const Size(320, 568),
        textScale: 1.3,
        mic: mic,
        whisper: _Whisper(() => 'me pagaron 2 turnos de 50 mil'),
      );
      await _tap(tester, find.byTooltip('Dictarlo'));
      expect(tester.takeException(), isNull, reason: 'escuchando');
      await _tap(tester, find.text('Listo'));
      expect(find.text('Dijiste más de un número. ¿Cuánto fue?'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'elegir el monto');
      // Sin lugar para los dos lado a lado, «Guardar ingreso» va arriba a todo lo ancho y se puede tocar.
      await _tap(tester, find.textContaining(_m(100000)));
      await _tap(tester, inSheet('Guardar ingreso'));
      expect((inputs.single.type, inputs.single.amount), (MovementType.income, 100000));
      expect(tester.takeException(), isNull, reason: 'guardar');
    });
  });

  group('lo escrito se entiende como al dictar (readDescription de Anotar.jsx)', () {
    Future<void> write(WidgetTester tester, String text) async {
      await tester.enterText(_description, text);
      await tester.pump();
    }

    testWidgets('«almuerzo 15 mil» llena el monto y guarda «Almuerzo»', (tester) async {
      await _pump(tester);
      await write(tester, 'almuerzo 15 mil');
      expect(find.text('15.000'), findsOneWidget);
      await _tap(tester, _save());
      expect((inputs.single.amount, inputs.single.description), (15000, 'Almuerzo'));
    });

    testWidgets('«ayer taxi 9.000» cambia la fecha; sin fecha dicha, la elegida no se pisa', (tester) async {
      await _pump(tester);
      await write(tester, 'ayer taxi 9.000');
      await _tap(tester, _save());
      expect(
        (inputs.single.date, inputs.single.description, inputs.single.amount),
        ('2026-11-21', 'Taxi', 9000),
      );
    });

    testWidgets('«me pagaron 300 mil» pasa a ingreso con «Pago recibido»', (tester) async {
      await _pump(tester);
      await write(tester, 'me pagaron 300 mil');
      expect(find.text('Anotar un ingreso'), findsOneWidget);
      await _tap(tester, _save('Guardar ingreso'));
      expect(
        (inputs.single.type, inputs.single.amount, inputs.single.description),
        (MovementType.income, 300000, 'Pago recibido'),
      );
    });

    testWidgets('lo avisa al volverlo ingreso solo; «Era un gasto» lo regresa y ya no cambia', (
      tester,
    ) async {
      await _pump(tester);
      await write(tester, 'me pagaron 300 mil');
      expect(find.text('Lo marcamos como ingreso por «me pagaron».'), findsOneWidget);
      await _tap(tester, find.text('Era un gasto'));
      expect(find.text('Anotar un gasto'), findsOneWidget);
      expect(find.text('Lo marcamos como ingreso por «me pagaron».'), findsNothing);
      await write(tester, 'me pagaron 300 mil por la venta');
      expect(find.text('Anotar un gasto'), findsOneWidget);
    });

    testWidgets('«Prima del seguro» y «primaria» siguen siendo gasto y no borran la categoría', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Alimentación'));
      for (final text in ['prima', 'primaria', 'Prima del seguro 80 mil']) {
        await write(tester, text);
        expect(find.text('Anotar un gasto'), findsOneWidget, reason: text);
      }
      await _tap(tester, _save());
      expect((inputs.single.type, inputs.single.category), (MovementType.expense, 'alimentacion'));
    });

    testWidgets('con ?tipo= el tipo elegido en el enlace no cambia solo', (tester) async {
      await _pump(tester, initial: '/app/anotar?tipo=gasto');
      await write(tester, 'me pagaron 300 mil');
      expect(find.text('Anotar un gasto'), findsOneWidget);
    });

    testWidgets('«2 almuerzos de 12 mil» pregunta el monto; el total deja «2 almuerzos»', (tester) async {
      await _pump(tester);
      await write(tester, '2 almuerzos de 12 mil');
      expect(find.text('¿Cuál es el monto?'), findsOneWidget);
      await _tap(tester, find.text(_m(24000)));
      await _tap(tester, _save());
      expect((inputs.single.amount, inputs.single.description), (24000, '2 almuerzos'));
    });

    testWidgets('con el monto ya escrito, un número en la descripción es parte del nombre', (tester) async {
      await _pump(tester);
      await tester.enterText(_amount, '3500000');
      await write(tester, 'iPhone 15');
      await _tap(tester, _save());
      expect((inputs.single.amount, inputs.single.description), (3500000, 'iPhone 15'));
    });

    testWidgets('el monto escrito después deja la descripción sin el número', (tester) async {
      await _pump(tester);
      await write(tester, 'almuerzo 15 mil');
      await tester.enterText(_amount, '18000');
      await tester.pump();
      expect(find.text('Almuerzo'), findsOneWidget);
      await _tap(tester, _save());
      expect((inputs.single.amount, inputs.single.description), (18000, 'Almuerzo'));
    });
  });

  group('de viaje: anotar en la moneda de allá (país México, cuentas en pesos colombianos)', () {
    const mexico = Region(country: 'MX', currency: 'COP', language: 'es');

    testWidgets('por defecto en MXN con la tasa del día; se guarda en COP y queda lo pagado allá', (
      tester,
    ) async {
      final rates = _Rates((from, to, date) async => (rate: 220, date: date, stale: false));
      await _pump(tester, region: mexico, rates: rates);
      expect(find.text('MXN'), findsOneWidget);
      expect(find.text('COP'), findsOneWidget);
      await _fill(tester, amount: '500', description: 'Tacos');
      expect(find.text('\u2248 ${_m(110000)} · 1 MXN = ${_m(220)}'), findsOneWidget);
      expect(_save('Guardar gasto · ${_m(110000)}'), findsOneWidget);
      await _tap(tester, _save());
      final input = inputs.single;
      expect(input.amount, 110000);
      expect(input.original, const OriginalAmount(currency: 'MXN', amount: 500, rate: 220));
      expect(rates.asked, [('MXN', 'COP', '2026-11-22')]);
    });

    testWidgets('sin la tasa del día la pide antes de guardar y usa la escrita', (tester) async {
      await _pump(
        tester,
        region: mexico,
        rates: _Rates((_, _, _) async => throw const ApiException(code: ApiCodes.network)),
      );
      expect(find.text('No pudimos traer la tasa. Escríbela abajo.'), findsOneWidget);
      // Monto, la tasa (a la vista por el error) y «¿En qué fue?».
      await tester.enterText(find.byType(TextField).at(0), '500');
      await tester.enterText(find.byType(TextField).at(2), 'Tacos');
      await tester.pump();
      await _tap(tester, _save());
      expect(inputs, isEmpty);
      expect(find.text('Escribe la tasa para poder convertir.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(1), '200');
      await tester.pump();
      await _tap(tester, _save('Guardar gasto · ${_m(100000)}'));
      expect(inputs.single.amount, 100000);
      expect(inputs.single.original, const OriginalAmount(currency: 'MXN', amount: 500, rate: 200));
    });

    testWidgets('la tasa a mano con los miles de Colombia: «4.150» son 4150, no 4,15', (tester) async {
      await _pump(
        tester,
        region: const Region(country: 'US', currency: 'COP', language: 'es'),
        rates: _Rates((_, _, date) async => (rate: 4000, date: date, stale: false)),
      );
      await _fill(tester, amount: '50', description: 'Cena');
      await _tap(tester, find.text('Corregir tasa'));
      await tester.enterText(find.byType(TextField).at(1), '4.150');
      await tester.pump();
      await _tap(tester, _save('Guardar gasto · ${_m(207500)}'));
      expect(inputs.single.amount, 207500);
      expect(inputs.single.original, const OriginalAmount(currency: 'USD', amount: 50, rate: 4150));
    });

    testWidgets('«Corregir tasa» deja escribir la del banco; pagado en COP no lleva conversión', (
      tester,
    ) async {
      await _pump(
        tester,
        region: mexico,
        rates: _Rates((_, _, date) async => (rate: 220, date: date, stale: false)),
      );
      await _fill(tester, amount: '500', description: 'Tacos');
      await _tap(tester, find.text('Corregir tasa'));
      await tester.enterText(find.byType(TextField).at(1), '210');
      await tester.pump();
      expect(find.textContaining('\u2248 ${_m(105000)} · 1 MXN = ${_m(210)}'), findsOneWidget);
      await _tap(tester, find.text('COP'));
      expect(find.textContaining('1 MXN'), findsNothing);
      await _tap(tester, _save('Guardar gasto · ${_m(500)}'));
      expect(inputs.single.amount, 500);
      expect(inputs.single.original, isNull);
    });

    testWidgets('«Deshacer» de lo pagado en COP vuelve en COP: no se convierte como si fuera en MXN', (
      tester,
    ) async {
      await _pump(
        tester,
        region: mexico,
        rates: _Rates((_, _, date) async => (rate: 220, date: date, stale: false)),
      );
      await _tap(tester, find.text('COP'));
      await _fill(tester, amount: '50000', description: 'Almuerzo');
      await _tap(tester, _save());
      await _tap(tester, find.text('Deshacer'));
      await _tap(tester, _save('Guardar gasto · ${_m(50000)}'));
      expect(inputs.last.amount, 50000);
      expect(inputs.last.original, isNull);
    });

    testWidgets('«Deshacer» de lo pagado en MXN vuelve con la tasa escrita, no con la del día', (
      tester,
    ) async {
      await _pump(
        tester,
        region: mexico,
        rates: _Rates((_, _, date) async => (rate: 220, date: date, stale: false)),
      );
      await _fill(tester, amount: '500', description: 'Tacos');
      await _tap(tester, find.text('Corregir tasa'));
      await tester.enterText(find.byType(TextField).at(1), '210');
      await tester.pump();
      await _tap(tester, _save());
      await _tap(tester, find.text('Deshacer'));
      await _tap(tester, _save('Guardar gasto · ${_m(105000)}'));
      expect(inputs.last.amount, 105000);
      expect(inputs.last.original, const OriginalAmount(currency: 'MXN', amount: 500, rate: 210));
    });
  });

  testWidgets(
    'categoría, «Ver todas» y «Ayer» viajan al servidor: la fecha está a la vista y el Kakeibo ya no va',
    (tester) async {
      await _pump(tester);
      await _fill(tester);
      expect(find.text('Educación'), findsNothing);
      await _tap(tester, find.text('Ver todas'));
      await _tap(tester, find.text('Educación'));
      // Sin abrir «Más detalles»: la fecha arranca en «Hoy» y se cambia ahí mismo.
      expect(find.text('Más detalles · Efectivo o débito', findRichText: true), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is ChoiceChipButton && w.label == 'Hoy' && w.selected),
        findsOneWidget,
      );
      await _tap(tester, find.text('Ayer'));
      expect(find.textContaining('¿Qué tipo de gasto fue?', findRichText: true), findsNothing);
      await _tap(tester, find.textContaining('Más detalles'));
      expect(find.text('Deseo'), findsNothing);
      expect(
        find.text('Fecha'),
        findsOneWidget,
        reason: 'una sola fecha: no se repite dentro de «Más detalles»',
      );
      await _tap(tester, _save());
      expect(inputs.single.category, 'educacion');
      expect(inputs.single.date, '2026-11-21');
      expect(inputs.single.kakeibo, isNull);
    },
  );

  testWidgets('el tipo de gasto (Kakeibo) es su propia pregunta: sin cara, en el mismo gasto', (
    tester,
  ) async {
    final bodies = <Map<String, dynamic>>[];
    repo.onUpdate = (id, input) async {
      bodies.add(input.changesFrom(repo.froms.last!));
      return _reflected(id, input);
    };
    final container = await _pump(tester);
    // Le toca el turno del Kakeibo.
    container.read(reflectionTurnProvider).taken = 2;
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('¿Qué representó esta compra para ti?'), findsOneWidget);
    expect(find.text('¿Cómo te sentiste?'), findsNothing);
    await _tap(tester, find.text('Deseo'));
    expect(bodies, [
      {'kakeibo': 'deseo'},
    ]);
    expect(inputs, hasLength(1));
    // Omitirlo no borra nada: el gasto sigue guardado.
    await _tap(tester, find.text('Ahora no'));
    expect(find.text('¿Qué representó esta compra para ti?'), findsNothing);
    expect(find.text('Gasto guardado'), findsOneWidget);
  });

  testWidgets('seis gastos seguidos: una sola pregunta por gasto y nunca en dos gastos consecutivos', (
    tester,
  ) async {
    await _pump(tester);
    final asked = <String>[];
    for (var i = 0; i < 6; i++) {
      await _fill(tester);
      await _tap(tester, _save());
      final feeling = find.text('¿Cómo te sentiste?').evaluate().isNotEmpty;
      final kakeibo = find.text('¿Qué representó esta compra para ti?').evaluate().isNotEmpty;
      expect(feeling && kakeibo, isFalse, reason: 'nunca las dos en el mismo gasto');
      asked.add(feeling ? 'cara' : (kakeibo ? 'kakeibo' : 'ninguna'));
      await _tap(tester, find.text('Anotar otro'));
    }
    expect(asked, ['cara', 'ninguna', 'kakeibo', 'ninguna', 'cara', 'ninguna']);
  });

  testWidgets('el rechazo no abre otra pregunta en el siguiente gasto y un ingreso nunca pregunta', (
    tester,
  ) async {
    await _pump(tester, initial: '/app/anotar?tipo=ingreso');
    await _fill(tester, description: 'Mesada');
    await _tap(tester, _save('Guardar ingreso'));
    expect(find.text('Ingreso guardado'), findsOneWidget);
    expect(find.text('¿Cómo te sentiste?'), findsNothing);
    expect(find.text('¿Qué representó esta compra para ti?'), findsNothing);
  });

  testWidgets('el primer gasto de la persona no lleva pregunta', (tester) async {
    final container = await _pump(
      tester,
      extraOverrides: [
        welcomeStatusProvider.overrideWith(
          (ref, _) => const WelcomeStatus(welcomeDone: true, tutorialDone: true, hasTransactions: false),
        ),
      ],
    );
    await container.read(welcomeStatusProvider(container.read(accountProvider)).future);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Gasto guardado'), findsOneWidget);
    expect(find.text('¿Cómo te sentiste?'), findsNothing);
    expect(find.text('¿Qué representó esta compra para ti?'), findsNothing);
  });

  testWidgets('«Ahora no» no vuelve a preguntar en los gastos de hoy; al otro día, sí', (tester) async {
    var now = DateTime(2026, 11, 22, 10);
    await _pump(tester, clock: () => now);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Ahora no'));
    await _tap(tester, find.text('Anotar otro'));
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Gasto guardado'), findsOneWidget);
    expect(find.text('¿Cómo te sentiste?'), findsNothing);
    now = DateTime(2026, 11, 23, 8);
    await _tap(tester, find.text('Anotar otro'));
    await _fill(tester);
    await _tap(tester, _save());
    // El segundo gasto no preguntó (turno de «ninguna»): este es el del Kakeibo.
    expect(find.text('¿Qué representó esta compra para ti?'), findsOneWidget);
    expect(inputs, hasLength(3));
  });

  testWidgets(
    '«Ahora no» con la cara ya elegida cierra solo ese gasto: el siguiente no pregunta y luego sí',
    (tester) async {
      await _pump(tester);
      await _fill(tester);
      await _tap(tester, _save());
      await _tap(tester, find.text('Normal'));
      await _tap(tester, find.text('Ahora no'));
      expect(find.text('¿Cómo te sentiste?'), findsNothing);
      // Nunca en dos gastos seguidos: el siguiente no pregunta, el que sigue sí.
      await _tap(tester, find.text('Anotar otro'));
      await _fill(tester);
      await _tap(tester, _save());
      expect(find.text('Gasto guardado'), findsOneWidget);
      expect(find.text('¿Cómo te sentiste?'), findsNothing);
      expect(find.text('¿Qué representó esta compra para ti?'), findsNothing);
      await _tap(tester, find.text('Anotar otro'));
      await _fill(tester);
      await _tap(tester, _save());
      expect(find.text('¿Qué representó esta compra para ti?'), findsOneWidget);
    },
  );

  testWidgets('«Ahora no» es de cada cuenta: si entra otra el mismo día, a ella sí se le pregunta', (
    tester,
  ) async {
    final container = await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Ahora no'));
    (container.read(sessionControllerProvider.notifier) as _Sessions).become(
      const Session(
        user: AuthUser(id: 'b', email: 'beto@rinde.co', name: 'Beto'),
        accessToken: 'b',
        refreshToken: 'r',
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Anotar otro'));
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('¿Cómo te sentiste?'), findsOneWidget);
  });

  testWidgets('si se cae la red al tocar la cara, dice que quedó sin conexión (no «Anotado»)', (
    tester,
  ) async {
    repo.onCreate = (input, localId) async => Movement(
      id: 'srv-$localId',
      type: MovementType.expense,
      amount: input.amount,
      description: input.description,
      source: 'manual',
      date: input.date,
      updatedAt: DateTime.utc(2026, 11, 22, 15),
    );
    repo.onUpdate = (_, _) async => throw const ApiException(code: ApiCodes.network);
    final container = await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Normal'));
    expect(find.text('Guardado sin conexión. Se sincronizará cuando vuelva internet.'), findsOneWidget);
    expect(find.textContaining('Anotado como'), findsNothing);
    final queued = (await container.read(pendingMovementsProvider.future)).changes.single;
    expect(queued.serverId, startsWith('srv-'), reason: 'sobre el gasto ya guardado, no uno nuevo');
    expect(queued.changes, {'emotion': 'normal'});
  });

  testWidgets('«+ Nueva» crea una categoría con su ícono y color sin salir y la deja elegida', (
    tester,
  ) async {
    final accounts = _Accounts();
    await _pump(tester, accounts: accounts);
    await _fill(tester);
    await _tap(tester, find.text('Nueva'));
    expect(find.text('Nueva categoría de gasto'), findsOneWidget);
    // El tipo lo pone Anotar: no se elige otra vez.
    expect(find.text('Ingreso'), findsOneWidget);
    // Lo que trae el catálogo cuando se vuelve a pedir tras crearla.
    repo.onCategories = () async => CategoryLists(
      expense: [
        ..._categories.expense,
        const CategoryOption(key: 'mascotas', name: 'Mascotas', custom: true),
      ],
      income: _categories.income,
    );
    // Vista previa con el nombre; el ícono y el color que la web propone primero, hasta cambiarlos.
    expect(find.text('Tu categoría'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Mascotas');
    await tester.pump();
    expect(find.text('Tu categoría'), findsNothing);
    await _tap(tester, find.byTooltip('Gimnasio'));
    await _tap(tester, find.byTooltip('Celeste'));
    await _tap(tester, find.text('Crear'));
    expect(accounts.created, [('Mascotas', 'gasto', 'dumbbell', 'sky')]);
    expect(find.text('Nueva categoría de gasto'), findsNothing);
    await _tap(tester, _save());
    expect(inputs.single.category, 'mascotas');
  });

  testWidgets('en un teléfono de 360 los 8 colores de la categoría nueva caben en un renglón', (
    tester,
  ) async {
    await _pump(tester, accounts: _Accounts(), size: const Size(360, 800));
    await _fill(tester);
    await _tap(tester, find.text('Nueva'));
    final first = tester.getCenter(find.byTooltip('Naranja'));
    final last = tester.getCenter(find.byTooltip('Esmeralda'));
    expect(last.dy, first.dy);
  });

  testWidgets('TalkBack: íconos y colores se eligen con doble toque; «¿En qué fue?» sin asterisco', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, accounts: _Accounts());
    final fields = [
      for (final e in find.byType(EditableText).evaluate())
        // El nombre y, en la línea siguiente, el texto de ejemplo.
        tester.getSemantics(find.byWidget(e.widget)).label.split('\n').first,
    ];
    expect(fields, ['Monto', '¿En qué fue?']);
    await _fill(tester);
    await _tap(tester, find.text('Nueva'));
    for (final label in ['Gimnasio', 'Celeste']) {
      final node = tester.getSemantics(find.bySemanticsLabel(label));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue, reason: label);
    }
    handle.dispose();
  });

  testWidgets('cambiar a ingreso cambia título y categorías y vuelve a la IA', (tester) async {
    await _pump(tester);
    await _tap(tester, find.text('Alimentación'));
    await _tap(tester, find.text('Ingreso'));
    expect(find.text('Anotar un ingreso'), findsOneWidget);
    expect(find.text('Alimentación'), findsNothing);
    expect(find.text('Salario'), findsOneWidget);
    await _fill(tester, description: 'Pago');
    await _tap(tester, _save('Guardar ingreso'));
    expect(inputs.single.type, MovementType.income);
    expect(inputs.single.category, isNull);
    expect(inputs.single.kakeibo, isNull);
  });

  testWidgets('tocar el tipo que ya está elegido no borra la categoría', (tester) async {
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, find.text('Transporte'));
    await _tap(tester, find.text('Gasto'));
    await _tap(tester, _save());
    expect(inputs.single.category, 'transporte');
  });

  testWidgets('?tipo=ingreso abre en ingreso', (tester) async {
    await _pump(tester, initial: '/app/anotar?tipo=ingreso');
    expect(find.text('Anotar un ingreso'), findsOneWidget);
    expect(find.text('¿De qué fue? *'), findsOneWidget);
  });

  testWidgets('un error del servidor se muestra y el reintento usa el mismo localId', (tester) async {
    await _pump(tester);
    final create = repo.onCreate;
    repo.onCreate = (_, _) async => throw const ApiException(code: 'INTERNAL_ERROR', status: 500);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Algo salió mal. Inténtalo de nuevo.'), findsOneWidget);
    expect(find.text('INICIO'), findsNothing);
    repo.onCreate = create;
    await _tap(tester, _save());
    expect(repo.localIds, hasLength(2));
    expect(repo.localIds.toSet(), hasLength(1));
    expect(find.text('Gasto guardado'), findsOneWidget);
  });

  testWidgets('422: el problema va en su campo y no se cierra', (tester) async {
    await _pump(tester);
    repo.onCreate = (_, _) async => throw const ApiException(
      code: ApiCodes.validation,
      status: 422,
      serverMessage: 'Datos inválidos',
      fields: {'description': 'Máximo 200 caracteres'},
    );
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Máximo 200 caracteres'), findsOneWidget);
    expect(find.text('Datos inválidos'), findsNothing);
    expect(find.text('Anotar un gasto'), findsOneWidget);
  });

  testWidgets('422 de la fecha: su error se ve sin abrir «Más detalles»', (tester) async {
    await _pump(tester);
    repo.onCreate = (_, _) async => throw const ApiException(
      code: ApiCodes.validation,
      status: 422,
      serverMessage: 'Datos inválidos',
      fields: {'date': 'La fecha no puede ser futura'},
    );
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('La fecha no puede ser futura'), findsOneWidget);
    expect(find.text('Soportes'), findsNothing, reason: '«Más detalles» sigue cerrado');
    // Al decir otra fecha, el error se va y el chip la sigue.
    await tester.enterText(_description, 'ayer almuerzo');
    await tester.pumpAndSettle();
    expect(find.text('La fecha no puede ser futura'), findsNothing);
    expect(
      find.byWidgetPredicate((w) => w is ChoiceChipButton && w.label == 'Ayer' && w.selected),
      findsOneWidget,
    );
  });

  testWidgets('ingreso: «Más detalles» cerrado dice que adentro van los soportes', (tester) async {
    await _pump(tester);
    await _tap(tester, find.text('Ingreso'));
    expect(find.text('Más detalles · Soportes', findRichText: true), findsOneWidget);
    expect(find.text('Pagado con'), findsNothing);
  });

  testWidgets('reflexión después de guardar: si el servidor falla, vuelve a como estaba y el gasto sigue', (
    tester,
  ) async {
    repo.onUpdate = (_, _) async => throw const ApiException(code: ApiCodes.network);
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Normal'));
    expect(find.text('Deseo'), findsNothing, reason: 'la cara no se guardó: no hay segundo paso');
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.selected == true && w.properties.button == true,
      ),
      findsNothing,
    );
    expect(inputs, hasLength(1));
    expect(find.text('Gasto guardado'), findsOneWidget);
  });

  testWidgets('sin conexión queda pendiente con un aviso honesto', (tester) async {
    await _pump(tester);
    repo.onCreate = (_, _) async => throw const ApiException(code: ApiCodes.network);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Gasto guardado en tu celular'), findsOneWidget);
    expect(find.text('Guardado sin conexión. Se sincronizará cuando vuelva internet.'), findsOneWidget);
    // Sin id del servidor no hay cómo guardar la emoción ni el Kakeibo: se ponen luego en el detalle.
    expect(find.text('¿Cómo te sentiste?'), findsNothing);
    expect(find.textContaining('¿Qué tipo de gasto fue?', findRichText: true), findsNothing);
    expect(store.data['a'], contains('Almuerzo'));
    // Sin id del servidor no hay qué borrar.
    expect(find.text('Deshacer'), findsNothing);
  });

  testWidgets('sin conexión y con la cola llena: error de red y lo escrito se queda', (tester) async {
    final container = await _pump(tester);
    for (var i = 0; i < kMaxPendingMovements; i++) {
      await container.read(pendingMovementsProvider.notifier).enqueue('m-$i', inputOf);
    }
    repo.onCreate = (_, _) async => throw const ApiException(code: ApiCodes.network);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('No pudimos conectar con el servidor. Revisa tu conexión.'), findsOneWidget);
    expect(find.text('Almuerzo'), findsOneWidget);
  });

  testWidgets('un monto grande pide un segundo toque', (tester) async {
    await _pump(tester);
    await _fill(tester, amount: '6000000');
    await _tap(tester, _save());
    expect(find.textContaining('¿Seguro que son'), findsOneWidget);
    expect(inputs, isEmpty);
    await _tap(tester, find.textContaining('Sí, guardar'));
    expect(inputs.single.amount, 6000000);
  });

  testWidgets('no guarda dos veces con dos toques seguidos', (tester) async {
    await _pump(tester);
    final done = Completer<Movement>();
    repo.onCreate = (input, _) {
      inputs.add(input);
      return done.future;
    };
    await _fill(tester);
    await tester.tap(_save());
    await tester.pump();
    await tester.tap(find.text('Guardando…'), warnIfMissed: false);
    await tester.pump();
    expect(inputs, hasLength(1));
    done.complete(movementOf('srv-1'));
    await tester.pumpAndSettle();
    expect(find.text('Gasto guardado'), findsOneWidget);
  });

  testWidgets('mientras guarda no se puede salir: la X queda apagada y atrás no saca', (tester) async {
    await _pump(tester);
    final done = Completer<Movement>();
    repo.onCreate = (input, _) {
      inputs.add(input);
      return done.future;
    };
    await _fill(tester);
    await tester.tap(_save());
    await tester.pump();
    final close = find.ancestor(of: find.byTooltip('Cerrar sin anotar'), matching: find.byType(IconButton));
    expect(tester.widget<IconButton>(close).onPressed, isNull);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Anotar un gasto'), findsOneWidget);
    expect(find.text('INICIO'), findsNothing);
    done.complete(movementOf('srv-1'));
    await tester.pumpAndSettle();
    expect(find.text('Gasto guardado'), findsOneWidget);
  });

  testWidgets('X cierra sin anotar', (tester) async {
    await _pump(tester);
    await _tap(tester, find.byTooltip('Cerrar sin anotar'));
    expect(find.text('INICIO'), findsOneWidget);
    expect(inputs, isEmpty);
  });

  testWidgets('con algo escrito, la X y atrás preguntan antes de perderlo', (tester) async {
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, find.byTooltip('Cerrar sin anotar'));
    expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    await _tap(tester, find.text('Seguir editando'));
    expect(find.text('Anotar un gasto'), findsOneWidget);
    expect(find.text('Almuerzo'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Salir sin guardar?'), findsOneWidget);
    await _tap(tester, find.text('Salir'));
    expect(find.text('INICIO'), findsOneWidget);
    expect(inputs, isEmpty);
  });

  testWidgets('la fecha va segunda: debajo de Gasto e Ingreso y antes del monto', (tester) async {
    await _pump(tester);
    final type = tester.getTopLeft(find.text('Ingreso')).dy;
    final date = tester.getTopLeft(find.text('Fecha')).dy;
    final amount = tester.getTopLeft(find.text('Monto *')).dy;
    expect(type < date && date < amount, isTrue, reason: 'tipo $type, fecha $date, monto $amount');
  });

  testWidgets('el cierre de lo de ayer lo dice; sin categoría de la IA dice «Sin clasificar»', (
    tester,
  ) async {
    repo.onCreate = (input, _) async {
      inputs.add(input);
      return Movement(
        id: 'srv-1',
        type: input.type,
        amount: input.amount,
        description: input.description,
        source: 'sin_clasificar',
        date: input.date,
      );
    };
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, find.text('Ayer'));
    await _tap(tester, _save());
    expect(find.text('Almuerzo · ${_m(12500)} · ayer'), findsOneWidget);
    expect(find.text('Sin clasificar'), findsOneWidget);
  });

  testWidgets('«Deshacer» borra el gasto y vuelve al formulario lleno; guardarlo de nuevo es otro borrador', (
    tester,
  ) async {
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, find.text('Ayer'));
    await _tap(tester, find.text('Transporte'));
    await _tap(tester, _save());
    await _tap(tester, find.text('Deshacer'));
    expect(repo.calls, contains('delete srv-1'));
    expect(find.text('Anotar un gasto'), findsOneWidget);
    expect(find.text('Almuerzo'), findsOneWidget);
    expect(find.text('12.500'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is ChoiceChipButton && w.label == 'Ayer' && w.selected),
      findsOneWidget,
    );
    // La categoría ya no es una pastilla: es la casilla elegida de la cuadrícula.
    expect(find.byWidgetPredicate((w) => w is CategoryGrid && w.value == 'transporte'), findsOneWidget);
    // Lo vuelto a llenar cuenta como escrito: salir pregunta.
    await _tap(tester, find.byTooltip('Cerrar sin anotar'));
    await _tap(tester, find.text('Seguir editando'));
    await _tap(tester, _save());
    expect(inputs, hasLength(2));
    expect(
      (inputs.last.amount, inputs.last.description, inputs.last.date, inputs.last.category),
      (12500, 'Almuerzo', '2026-11-21', 'transporte'),
    );
    expect(repo.localIds.toSet(), hasLength(2));
  });

  testWidgets('«Deshacer»: si el borrado falla, lo dice y el gasto sigue guardado', (tester) async {
    repo.onDelete = (_) async => throw const ApiException(code: 'INTERNAL_ERROR', status: 500);
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await _tap(tester, find.text('Deshacer'));
    expect(find.text('Gasto guardado'), findsOneWidget);
    expect(find.text('Deshacer'), findsOneWidget);
    expect(find.text('Algo salió mal. Inténtalo de nuevo.'), findsOneWidget);
  });

  testWidgets('mientras se deshace no se puede salir del cierre ni responder la reflexión', (tester) async {
    final done = Completer<void>();
    repo.onDelete = (_) => done.future;
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    await tester.tap(find.text('Deshacer'));
    await tester.pump();
    expect(find.text('Deshaciendo…'), findsOneWidget);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Anotar otro')).onPressed, isNull);
    await tester.tap(find.text('Volver al inicio'));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('INICIO'), findsNothing);
    done.complete();
    await tester.pumpAndSettle();
    expect(find.text('Anotar un gasto'), findsOneWidget);
    expect(find.text('Almuerzo'), findsOneWidget);
  });

  testWidgets('con la cara ya elegida, «Deshacer» avisa que también la borra', (tester) async {
    repo.onUpdate = (id, input) async => Movement(
      id: id,
      type: input.type,
      amount: input.amount,
      description: input.description,
      source: 'ia',
      date: input.date,
      category: 'alimentacion',
      emotion: input.emotion,
    );
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, _save());
    expect(find.text('Deshacer también borra cómo te sentiste.'), findsNothing);
    await _tap(tester, find.text('Valió la pena'));
    expect(find.text('Deshacer también borra cómo te sentiste.'), findsOneWidget);
  });

  testWidgets('«Anotar otro» después de uno de ayer sigue en ayer', (tester) async {
    await _pump(tester);
    await _fill(tester);
    await _tap(tester, find.text('Ayer'));
    await _tap(tester, _save());
    await _tap(tester, find.text('Anotar otro'));
    expect(
      find.byWidgetPredicate((w) => w is ChoiceChipButton && w.label == 'Ayer' && w.selected),
      findsOneWidget,
    );
    await _fill(tester);
    await _tap(tester, _save());
    expect(inputs.last.date, '2026-11-21');
    await _tap(tester, find.text('Anotar otro'));
    await _fill(tester);
    await _tap(tester, find.text('Hoy'));
    await _tap(tester, _save());
    await _tap(tester, find.text('Anotar otro'));
    expect(
      find.byWidgetPredicate((w) => w is ChoiceChipButton && w.label == 'Hoy' && w.selected),
      findsOneWidget,
    );
  });

  testWidgets('las categorías usadas hace poco salen primero, sin abrir «Ver todas»', (tester) async {
    await _pump(tester);
    await _fill(tester);
    expect(find.text('Educación'), findsNothing);
    await _tap(tester, find.text('Ver todas'));
    await _tap(tester, find.text('Educación'));
    await _tap(tester, _save());
    expect(recentStore.data['a'], contains('gasto:educacion'));
    await _tap(tester, find.text('Anotar otro'));
    final education = tester.getTopLeft(find.text('Educación'));
    final food = tester.getTopLeft(find.text('Alimentación'));
    expect(education.dy < food.dy || (education.dy == food.dy && education.dx < food.dx), isTrue);
  });

  testWidgets('demo: muestra la franja de demostración', (tester) async {
    await _pump(
      tester,
      session: const Session(
        user: AuthUser(id: 'd', email: 'demo@rinde.co', name: 'Demo'),
        accessToken: 'x',
        refreshToken: 'y',
        demo: true,
      ),
    );
    expect(find.byType(DemoStrip), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('320 px con letra al doble (${dark ? 'oscuro' : 'claro'}): sin desbordes', (tester) async {
      await _pump(
        tester,
        size: const Size(320, 640),
        textScale: 2,
        theme: dark ? RindeTheme.dark : RindeTheme.light,
      );
      await _tap(tester, find.textContaining('Más detalles'));
      await _tap(tester, _save());
      expect(tester.takeException(), isNull);
      expect(find.text('Escribe cuánto gastaste.'), findsOneWidget);
    });
  }

  group('«Pagado con» y «Cuotas» (pendiente de la etapa 3)', () {
    final visa = creditCard(id: 't1', name: 'Mi Visa', last4: '4242');
    final amex = creditCard(id: 't2', name: 'Amex Gold ••1005', network: 'amex', tier: 'gold', last4: '1005');

    setUp(() => cards.onList = () async => [visa, amex]);

    testWidgets('sin tarjetas la fila no aparece y el resumen dice «Efectivo o débito»', (tester) async {
      cards.onList = () async => const [];
      await _pump(tester);
      expect(find.textContaining('· Efectivo o débito'), findsOneWidget);
      await _tap(tester, find.textContaining('Más detalles'));
      expect(find.text('Pagado con'), findsNothing);
    });

    testWidgets('elige la tarjeta, aparecen las cuotas y viajan con el gasto', (tester) async {
      await _pump(tester);
      await _fill(tester);
      await _tap(tester, find.textContaining('Más detalles'));
      expect(find.text('Pagado con'), findsOneWidget);
      expect(find.text('Cuotas'), findsNothing, reason: 'en efectivo no hay cuotas');
      await _tap(tester, find.text('Amex ••1005'));
      expect(find.textContaining('· Tarjeta'), findsOneWidget);
      expect(find.text('De 1 a 48. A más de una cuota el banco suele cobrar intereses.'), findsOneWidget);
      await tester.enterText(_cuotas, '3');
      await _tap(tester, _save());
      expect(inputs.single.card, 't2');
      expect(inputs.single.installments, 3);
      expect(inputs.single.toJson(), containsPair('card', 't2'));
    });

    testWidgets('cuotas fuera de 1 a 48: el error en su campo y no se envía', (tester) async {
      await _pump(tester, initial: '/app/anotar?tarjeta=t1');
      await _fill(tester);
      await _tap(tester, find.textContaining('Más detalles'));
      // 3 cifras: «120» no queda «12» en silencio.
      await tester.enterText(_cuotas, '120');
      await _tap(tester, _save());
      expect(find.text('120'), findsOneWidget);
      expect(
        find.text('Las tarjetas van de 1 a 48 cuotas. Si es un crédito, anótalo en Deudas.'),
        findsOneWidget,
      );
      expect(inputs, isEmpty);
    });

    testWidgets('?tarjeta= llega elegida; a ingreso se quita y al volver a gasto regresa la del enlace', (
      tester,
    ) async {
      await _pump(tester, initial: '/app/anotar?tarjeta=t1');
      expect(find.textContaining('· Tarjeta'), findsOneWidget);
      await _tap(tester, find.textContaining('Más detalles'));
      await _tap(tester, find.text('Amex ••1005'));
      await _tap(tester, find.text('Ingreso'));
      expect(find.text('Pagado con'), findsNothing);
      await _tap(tester, find.text('Gasto'));
      await _fill(tester);
      await _tap(tester, _save());
      expect(inputs.single.card, 't1', reason: 'la del enlace, no la última que se tocó (Anotar.jsx:423)');
      expect(inputs.single.installments, 1);
    });

    testWidgets('?tarjeta= de una tarjeta que ya no está en la lista: va en efectivo, como la web', (
      tester,
    ) async {
      await _pump(tester, initial: '/app/anotar?tarjeta=vieja');
      expect(find.textContaining('· Efectivo o débito'), findsOneWidget);
      await _fill(tester);
      await _tap(tester, _save());
      expect(inputs.single.card, isNull);
    });

    testWidgets(
      '?tarjeta= sin poder cargar la lista: se manda la tarjeta igual (la web la pasa a efectivo)',
      (tester) async {
        cards.onList = () async => throw const ApiException(code: ApiCodes.network);
        await _pump(tester, initial: '/app/anotar?tarjeta=t1');
        expect(find.textContaining('· Tarjeta'), findsOneWidget);
        await _fill(tester);
        await _tap(tester, _save());
        // El servidor la valida; un gasto «en efectivo» por error bajaría Mi plata.
        expect(inputs.single.card, 't1');
        expect(inputs.single.installments, 1);
      },
    );

    testWidgets('?tarjeta= con la lista vieja recargando: se manda la tarjeta y el servidor la valida', (
      tester,
    ) async {
      // La tarjeta se agregó después de cargar la lista (en la web, por ejemplo) y el detalle la recarga.
      final c = await _pump(tester, initial: '/app/anotar?tarjeta=t3');
      expect(
        find.textContaining('· Efectivo o débito'),
        findsOneWidget,
        reason: 'la lista vieja no la tiene',
      );
      cards.onList = () => Completer<List<CreditCard>>().future;
      c.invalidate(cardsProvider);
      await tester.pump();
      await _fill(tester);
      await _tap(tester, _save());
      // Con la lista vieja iría en efectivo: tarjeta_id NULL y Mi plata bajaría por error.
      expect(inputs.single.card, 't3');
    });

    testWidgets('?tarjeta= con la lista vieja y la recarga FALLA: también se manda la tarjeta', (
      tester,
    ) async {
      // Sin señal: la recarga que pide el detalle falla y Riverpod deja el error con la lista vieja.
      repo.onCreate = (input, _) async {
        inputs.add(input);
        throw const ApiException(code: ApiCodes.network);
      };
      final c = await _pump(tester, initial: '/app/anotar?tarjeta=t3');
      cards.onList = () async => throw const ApiException(code: ApiCodes.network);
      c.invalidate(cardsProvider);
      await tester.pumpAndSettle();
      final list = c.read(cardsProvider(c.read(accountProvider)));
      expect((list.hasError, list.value?.length), (true, 2), reason: 'error con la lista vieja');
      expect(find.textContaining('· Tarjeta'), findsOneWidget, reason: 'no «Efectivo o débito»');
      await _fill(tester);
      await _tap(tester, _save());
      expect(inputs.single.card, 't3');
      expect((await c.read(pendingMovementsProvider.future)).items.single.input.card, 't3');
    });

    testWidgets('un 422 en la tarjeta se marca en «Pagado con»', (tester) async {
      repo.onCreate = (_, _) async => throw const ApiException(
        code: ApiCodes.validation,
        status: 422,
        serverMessage: 'Datos inválidos',
        fields: {'card': 'No es una de tus tarjetas'},
      );
      await _pump(tester, initial: '/app/anotar?tarjeta=t1');
      await _fill(tester);
      await _tap(tester, _save());
      expect(find.text('No es una de tus tarjetas'), findsOneWidget);
      expect(find.text('Datos inválidos'), findsNothing);
    });

    testWidgets('sin conexión: la cola guarda la tarjeta con su etiqueta', (tester) async {
      repo.onCreate = (_, _) async => throw const ApiException(code: ApiCodes.network);
      final c = await _pump(tester, initial: '/app/anotar?tarjeta=t1');
      await _fill(tester);
      await _tap(tester, _save());
      expect(find.text('Guardado sin conexión. Se sincronizará cuando vuelva internet.'), findsOneWidget);
      final pending = (await c.read(pendingMovementsProvider.future)).items.single;
      expect(pending.input.card, 't1');
      expect(pending.input.installments, 1);
      expect(pending.toMovement().card?.name, 'Mi Visa');
      expect(pending.toMovement().card?.last4, '4242');
    });

    testWidgets('editar: una tarjeta borrada se ve como «Efectivo o débito» y no se envía sin tocarla', (
      tester,
    ) async {
      final updates = <MovementInput>[];
      const saved = Movement(
        id: 'id-9',
        type: MovementType.expense,
        amount: 50000,
        description: 'Mercado',
        source: 'manual',
        date: '2026-11-20',
        category: 'alimentacion',
        card: MovementCard(id: 'borrada', name: 'Visa', last4: '9999', deleted: true),
        installments: 3,
      );
      repo.onGet = (_) async => saved;
      repo.onUpdate = (id, input) async {
        updates.add(input);
        return saved;
      };
      await _pump(tester, initial: '/app/transacciones/id-9/editar');
      expect(find.text('Pagado con'), findsOneWidget);
      expect(find.text('Cuotas'), findsNothing);
      await tester.enterText(_description, 'Mercado grande');
      await _tap(tester, find.text('Guardar cambios'));
      expect(updates.single.changesFrom(saved), {'description': 'Mercado grande'});
    });

    testWidgets('editar uno vinculado (RIN-009): monto bloqueado, sin fecha ni tarjeta; la descripción sí', (
      tester,
    ) async {
      final updates = <MovementInput>[];
      const saved = Movement(
        id: 'id-7',
        type: MovementType.expense,
        amount: 50000,
        description: 'Abono a Ana',
        source: 'manual',
        date: '2026-11-20',
        category: 'otros',
        card: MovementCard(id: 't1', name: 'Mi Visa', last4: '4242', deleted: false),
        link: MovementLink(kind: 'debt_payment', parentId: 'd1'),
      );
      repo.onGet = (_) async => saved;
      repo.onUpdate = (id, input) async {
        updates.add(input);
        return saved;
      };
      await _pump(tester, initial: '/app/transacciones/id-7/editar');
      expect(
        find.text('Este movimiento es un abono a una cuenta: corrígelo desde la cuenta'),
        findsOneWidget,
      );
      expect(tester.widget<RindeMoneyField>(find.byType(RindeMoneyField)).enabled, isFalse);
      expect(find.text('Pagado con'), findsNothing);
      expect(find.text('Fecha'), findsNothing);
      await tester.enterText(_description, 'Abono a Ana (marzo)');
      await _tap(tester, find.text('Guardar cambios'));
      expect(updates.single.changesFrom(saved), {'description': 'Abono a Ana (marzo)'});
    });

    testWidgets('editar: cambiar SOLO la tarjeta sí se guarda', (tester) async {
      final updates = <MovementInput>[];
      const saved = Movement(
        id: 'id-8',
        type: MovementType.expense,
        amount: 50000,
        description: 'Mercado',
        source: 'manual',
        date: '2026-11-20',
        category: 'alimentacion',
        card: MovementCard(id: 't1', name: 'Mi Visa', last4: '4242', deleted: false),
        installments: 2,
      );
      repo.onGet = (_) async => saved;
      repo.onUpdate = (id, input) async {
        updates.add(input);
        return saved;
      };
      await _pump(tester, initial: '/app/transacciones/id-8/editar');
      expect(find.text('Cuotas'), findsOneWidget);
      await _tap(tester, find.text('Amex ••1005'));
      await _tap(tester, find.text('Guardar cambios'));
      expect(updates.single.changesFrom(saved), {
        'card': 't2',
        'installments': 2,
      }, reason: 'sin ellas guarda 1');
    });
  });

  group('editar', () {
    const saved = Movement(
      id: 'id-1',
      type: MovementType.expense,
      amount: 50000,
      description: 'Mercado',
      source: 'manual',
      date: '2026-11-20',
      category: 'alimentacion',
      card: MovementCard(id: 'card-1', name: 'Visa', last4: '1234', deleted: false),
      installments: 2,
      emotion: 'normal',
    );
    final updates = <MovementInput>[];

    setUp(() {
      updates.clear();
      repo.onGet = (_) async => saved;
      repo.onUpdate = (id, input) async {
        updates.add(input);
        return saved;
      };
    });

    testWidgets('llega lleno y manda el cambio con lo que no se muestra', (tester) async {
      await _pump(tester, initial: '/app/transacciones/id-1/editar');
      expect(find.text('Editar movimiento'), findsOneWidget);
      expect(find.text('Mercado'), findsOneWidget);
      expect(find.text('50.000'), findsOneWidget);
      await tester.enterText(_description, 'Mercado grande');
      await _tap(tester, find.text('Guardar cambios'));
      final body = updates.single.toJson(update: true);
      expect(body['description'], 'Mercado grande');
      expect(body['category'], 'alimentacion');
      expect(body['card'], 'card-1');
      expect(body['installments'], 2);
      expect(body['emotion'], 'normal');
      // Como TransactionEdit.jsx: «Cambios guardados.» y «Listo» para volver; llegó al servidor: violeta.
      expect(
        tester.widget<RindeBanner>(find.widgetWithText(RindeBanner, 'Cambios guardados.')).tone,
        RindeBannerTone.confirm,
      );
      expect(find.textContaining('Cerca del límite', findRichText: true), findsNothing);
      await _tap(tester, find.text('Listo'));
      expect(find.text('INICIO'), findsOneWidget);
    });

    testWidgets('al guardar, la alerta del presupuesto si la categoría llegó al 80 %', (tester) async {
      final home = FakeHomeRepository()
        ..onBudgets = () async => [budgetOf(BudgetLevel.exceeded, category: 'alimentacion', percentage: 104)];
      await _pump(tester, initial: '/app/transacciones/id-1/editar', home: home);
      await tester.enterText(_description, 'Mercado grande');
      await _tap(tester, find.text('Guardar cambios'));
      expect(find.text('Cambios guardados.'), findsOneWidget);
      expect(
        find.textContaining('Presupuesto superado. Llevas el 104 %', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('si el detalle se refresca mientras se edita, el cambio se calcula contra lo que se abrió', (
      tester,
    ) async {
      final c = await _pump(tester, initial: '/app/transacciones/id-1/editar');
      await tester.enterText(_description, 'Mercado grande');
      // Otra pantalla de edición guardó encima otra categoría y el detalle se volvió a pedir.
      repo.onGet = (_) async => Movement(
        id: saved.id,
        type: saved.type,
        amount: saved.amount,
        description: saved.description,
        source: 'manual',
        date: saved.date,
        category: 'transporte',
      );
      c.invalidate(movementDetailProvider);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Guardar cambios'));
      expect(repo.froms.single, same(saved));
      expect(updates.single.changesFrom(repo.froms.single!), {'description': 'Mercado grande'});
    });

    testWidgets('sin cambios vuelve atrás sin llamar al servidor', (tester) async {
      await _pump(tester, initial: '/app/transacciones/id-1/editar');
      await _tap(tester, find.text('Guardar cambios'));
      expect(updates, isEmpty);
      expect(find.text('INICIO'), findsOneWidget);
    });

    testWidgets('sin conexión no edita: dice el error y conserva lo escrito', (tester) async {
      repo.onUpdate = (_, _) async => throw const ApiException(code: ApiCodes.network);
      await _pump(tester, initial: '/app/transacciones/id-1/editar');
      await tester.enterText(_description, 'Otra cosa');
      await _tap(tester, find.text('Guardar cambios'));
      expect(find.text('No pudimos conectar con el servidor. Revisa tu conexión.'), findsOneWidget);
      expect(find.text('Otra cosa'), findsOneWidget);
    });

    group('sin conexión (paridad nº 25)', () {
      // Como llega del servidor: con su versión, para poder compararse al sincronizar.
      final versioned = Movement(
        id: saved.id,
        type: saved.type,
        amount: saved.amount,
        description: saved.description,
        source: saved.source,
        date: saved.date,
        category: saved.category,
        card: saved.card,
        installments: saved.installments,
        emotion: saved.emotion,
        updatedAt: DateTime.utc(2026, 11, 20, 15),
      );

      testWidgets('guardar queda en la cola y lo dice, sin la alerta del presupuesto', (tester) async {
        repo.onGet = (_) async => versioned;
        repo.onUpdate = (_, _) async => throw const ApiException(code: ApiCodes.network);
        final home = FakeHomeRepository()
          ..onBudgets = () async => [
            budgetOf(BudgetLevel.exceeded, category: 'alimentacion', percentage: 104),
          ];
        await _pump(tester, initial: '/app/transacciones/id-1/editar', home: home);
        await tester.enterText(_description, 'Mercado grande');
        await _tap(tester, find.text('Guardar cambios'));
        // Solo quedó en el celular: neutro, no se confirma en violeta.
        const offline = 'Cambios guardados sin conexión. Se sincronizarán cuando vuelva internet.';
        expect(
          tester.widget<RindeBanner>(find.widgetWithText(RindeBanner, offline)).tone,
          RindeBannerTone.neutral,
        );
        expect(find.textContaining('Presupuesto superado', findRichText: true), findsNothing);
        final queued = (jsonDecode(store.data['a']!) as List).single as Map;
        expect((queued['op'], queued['serverId']), ('update', 'id-1'));
        expect(queued['changes'], {'description': 'Mercado grande'});
        await _tap(tester, find.text('Listo'));
        expect(find.text('INICIO'), findsOneWidget);
      });

      testWidgets('con una edición rechazada se edita la del servidor: lo que se ve es lo que hay allá', (
        tester,
      ) async {
        repo.onGet = (_) async => versioned;
        store.data['a'] = jsonEncode([
          PendingChange(
            op: 'update',
            localId: 'm-cambio',
            serverId: 'id-1',
            changes: const {'description': 'Mercado rechazado', 'amount': 0},
            updatedAt: versioned.updatedAt!,
            since: versioned.updatedAt!,
            name: 'Mercado',
            preview: Movement(
              id: versioned.id,
              type: versioned.type,
              amount: 0,
              description: 'Mercado rechazado',
              source: versioned.source,
              date: versioned.date,
              category: versioned.category,
              updatedAt: versioned.updatedAt,
              pending: true,
            ),
            queuedAt: versioned.updatedAt!,
            rejected: 'Monto: Debe ser mayor que 0',
          ).toJson(),
        ]);
        await _pump(tester, initial: '/app/transacciones/id-1/editar');
        expect(find.text('Mercado'), findsOneWidget);
        expect(find.text('Mercado rechazado'), findsNothing);
      });

      testWidgets(
        'con su versión, un error que no es de red no entra en la cola: lo dice y conserva lo escrito',
        (tester) async {
          repo.onGet = (_) async => versioned;
          repo.onUpdate = (_, _) async => throw const ApiException(code: 'INTERNAL_ERROR', status: 500);
          await _pump(tester, initial: '/app/transacciones/id-1/editar');
          await tester.enterText(_description, 'Otra cosa');
          await _tap(tester, find.text('Guardar cambios'));
          expect(
            find.text(
              const ApiException(
                code: 'INTERNAL_ERROR',
                status: 500,
              ).messageFor(fallback: ApiMessages.generic),
            ),
            findsOneWidget,
          );
          expect(find.text('Otra cosa'), findsOneWidget);
          expect(store.data['a'], isNull, reason: 'nada en la cola');
        },
      );

      testWidgets('si no carga, edita la copia que trajo la lista', (tester) async {
        repo.onGet = (_) async => throw const ApiException(code: ApiCodes.network);
        repo.onList = (q) async => MovementPage(items: [versioned], page: 1, pageSize: 20, total: 1);
        final c = await _pump(tester, initial: '/app/transacciones/id-1/editar');
        expect(find.text(ApiMessages.network), findsOneWidget);
        // La lista ya lo había traído (como cuando se abre desde Movimientos).
        c.listen(movementsControllerProvider, (_, _) {});
        await tester.pumpAndSettle();
        c.invalidate(movementDetailProvider);
        await tester.pumpAndSettle();
        expect(find.text('Mercado'), findsOneWidget);
        repo.onUpdate = (_, _) async => throw const ApiException(code: ApiCodes.network);
        await tester.enterText(_description, 'Mercado grande');
        await _tap(tester, find.text('Guardar cambios'));
        expect(
          find.text('Cambios guardados sin conexión. Se sincronizarán cuando vuelva internet.'),
          findsOneWidget,
        );
      });
    });

    testWidgets('si no carga: el error y Reintentar', (tester) async {
      var fail = true;
      repo.onGet = (_) async {
        if (fail) throw const ApiException(code: 'NOT_FOUND', status: 404, serverMessage: 'No existe');
        return saved;
      };
      await _pump(tester, initial: '/app/transacciones/id-1/editar');
      expect(find.text('No existe'), findsOneWidget);
      fail = false;
      await _tap(tester, find.text('Reintentar'));
      expect(find.text('Mercado'), findsOneWidget);
    });

    testWidgets('320 × 568 con letra al 130 %: editar no se desborda', (tester) async {
      await _pump(
        tester,
        initial: '/app/transacciones/id-1/editar',
        size: const Size(320, 568),
        textScale: 1.3,
      );
      expect(find.text('Editar movimiento'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Guardar cambios'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
