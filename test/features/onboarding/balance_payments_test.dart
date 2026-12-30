import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_typography.dart';
import 'package:rinde_mobile/design/widgets/rinde_money_field.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/onboarding/presentation/widgets/option_card.dart';
import 'package:rinde_mobile/features/rin/rin.dart';
import 'package:rinde_mobile/features/onboarding/application/onboarding_controller.dart';
import 'package:rinde_mobile/features/onboarding/data/demo_onboarding_repository.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart' show clockProvider;
import 'package:rinde_mobile/features/onboarding/data/onboarding_repository.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_draft.dart';
import 'package:rinde_mobile/features/onboarding/domain/onboarding_flow.dart';
import 'package:rinde_mobile/features/onboarding/presentation/finish_views.dart';
import 'package:rinde_mobile/features/onboarding/presentation/money_invite.dart';
import 'package:rinde_mobile/features/onboarding/presentation/onboarding_screen.dart';
import 'package:rinde_mobile/features/onboarding/presentation/payments/payment_widgets.dart';
import 'package:rinde_mobile/features/onboarding/domain/commitments.dart';
import 'package:rinde_mobile/features/debts/presentation/widgets/debt_date_field.dart';

/// La demostración sin espera, para no depender de los 700 ms por defecto.
class _FastDemoControls extends DemoControlsNotifier {
  @override
  DemoControls build() => const DemoControls(latency: Duration.zero);
}

/// Doble de «Ahora no»: cuenta las llamadas y responde cuando la prueba lo diga.
class _PendingRepo implements OnboardingRepository {
  final bodies = <Map<String, dynamic>>[];
  var reply = Completer<void>();

  @override
  bool get isDemo => false;

  @override
  Future<void> finishWelcome(Map<String, dynamic> body, {String? idempotencyKey}) {
    bodies.add(body);
    return reply.future;
  }

  @override
  Future<WelcomeStatus> status() async =>
      const WelcomeStatus(welcomeDone: false, tutorialDone: false, hasTransactions: true);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// La sesión se lee antes de montar la pantalla (como lo garantiza el router de la app).
class _AfterSession extends ConsumerWidget {
  const _AfterSession(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(sessionControllerProvider).hasValue ? child : const SizedBox();
}

/// Monta la bienvenida (o [home]) con una sesión de demostración y el borrador en [position].
Future<ProviderContainer> _pump(
  WidgetTester tester, {
  int position = OnboardingSteps.payments,
  String scenario = 'nuevo',
  Widget? home,
  OnboardingRepository? repo,
  double textScale = 1,
  ThemeData? theme,
  Size size = const Size(390, 844),
  List<CommitmentItem> items = const [],
  bool? paymentsReviewed,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final session = Session.demo(scenario);
  final drafts = MemoryDraftStore();
  drafts.data[session.user.id] = jsonEncode(
    OnboardingDraft(
      position: position,
      country: 'CO',
      language: 'es',
      // Los pagos de últimos; el otro orden está en enough_step_test.
      improveFirst: 'ahorro',
      items: items,
      paymentsReviewed: paymentsReviewed,
    ).toJson(),
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => home ?? const OnboardingScreen(mode: OnboardingMode.full),
      ),
      GoRoute(path: Routes.app, builder: (_, _) => const Text('inicio falso')),
      GoRoute(path: Routes.onboardingQuestions, builder: (_, _) => const Text('preguntas falsas')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(apiBaseUrl: '', environment: 'local', demoMode: true),
        ),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage(session)),
        draftStoreProvider.overrideWithValue(drafts),
        demoStateStoreProvider.overrideWithValue(MemoryDemoStateStore()),
        demoControlsProvider.overrideWith(_FastDemoControls.new),
        systemLocalesProvider.overrideWithValue(const [Locale('es', 'CO')]),
        clockProvider.overrideWithValue(() => DateTime(2026, 12, 24, 10)),
        if (repo != null) onboardingRepositoryProvider.overrideWithValue(repo),
      ],
      child: _AfterSession(
        MaterialApp.router(
          theme: theme ?? RindeTheme.light,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: true),
            child: child!,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

/// Lo que se le anuncia al lector de pantalla (SemanticsService), en orden.
List<String> _announcements(WidgetTester tester) {
  final log = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (message) async {
    final data = message is Map && message['type'] == 'announce' ? message['data'] : null;
    if (data is Map) log.add('${data['message']}');
    return null;
  });
  addTearDown(() => messenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));
  return log;
}

Tr _tr(String language, [Map<String, String> messages = const {}]) => Tr(language, messages);

OnboardingState _state(ProviderContainer c) => c.read(onboardingControllerProvider(OnboardingMode.full));

Finder _option(String title) => find.widgetWithText(OptionCard, title);

/// Los campos de texto de la hoja de un pago: nombre y valor.
Finder _sheetFields() => find.descendant(of: find.byType(PaymentSheet), matching: find.byType(TextField));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Agrega un pago con el formulario. [day] es el día del calendario que se toca.
Future<void> _addPayment(
  WidgetTester tester,
  String option,
  String name,
  String amount, {
  int day = 28,
}) async {
  await _tap(tester, _option(option));
  await tester.enterText(_sheetFields().at(0), name);
  await tester.enterText(_sheetFields().at(1), amount);
  await tester.pump();
  await _pickDay(tester, day);
  await _tap(tester, find.text('Guardar pago'));
}

Future<void> _pickDay(WidgetTester tester, int day) async {
  await _tap(tester, find.byType(DebtDateField));
  await tester.tap(find.descendant(of: find.byType(DatePickerDialog), matching: find.text('$day')).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

const _arriendo = CommitmentItem(key: 'k1', name: 'Arriendo', amount: '800000', dayOfMonth: '5');

Future<void> _end(WidgetTester tester) async {
  // Desmonta para que el controlador cancele su temporizador del borrador.
  await tester.pumpWidget(const SizedBox());
  // Cerrar la bienvenida no debe lanzar nada (antes, el onDispose usaba ref).
  expect(tester.takeException(), isNull);
}

void main() {
  // Con la letra real: la de las pruebas es casi el doble de ancha y los botones de abajo taparían todo.
  setUpAll(() async {
    final bytes = await File('assets/fonts/InterTight-Variable.ttf').readAsBytes();
    await (FontLoader(RindeType.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  });

  testWidgets('en ingresos, saldo y pagos no hay «Omitir»: cada paso trae su salida abajo', (tester) async {
    for (final (position, exit) in [
      (OnboardingSteps.income, null),
      (OnboardingSteps.balance, 'Completar después'),
      (OnboardingSteps.payments, 'Lo reviso después'),
    ]) {
      await _pump(tester, position: position);
      expect(find.text('Omitir'), findsNothing, reason: '$position');
      if (exit != null) expect(find.text(exit), findsOneWidget);
      await _end(tester);
    }
  });

  group('Saldo', () {
    testWidgets('lo escrito llega crudo al borrador y vacío queda vacío', (tester) async {
      final c = await _pump(tester, position: OnboardingSteps.balance);
      for (final text in [
        '¿Cuánta plata tienes hoy?',
        'Suma el efectivo y lo que tienes en tus cuentas. No incluyas tu próximo ingreso.',
        'Pesos colombianos · COP',
        r'Si hoy no tienes saldo, puedes poner $0.',
        'Incluye también la plata para tus pagos. Yo la descuento después.',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.byType(Rin), findsOneWidget);

      await tester.enterText(find.byType(TextField), '250000');
      await tester.pump();
      expect(_state(c).draft.balance, '250000');
      expect(find.text('250.000'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(_state(c).draft.balance, '');
      // Sin número no se inventa un cero: la bienvenida enviaría null.
      expect(welcomeBody(balance: _state(c).draft.balance)['balance'], isNull);
      expect(find.text('Dato de demostración'), findsNothing);
      await _end(tester);
    });

    testWidgets('la nota de Rin solo habla de la cuota si anotó una', (tester) async {
      const cuota = 'Incluye la plata que tienes para la cuota. Yo la descuento después.';
      const none = 'Desde ahí empezamos a sumar y restar.';
      const other = 'Incluye también la plata para tus pagos. Yo la descuento después.';
      const moto = CommitmentItem(key: 'k2', name: 'Moto', amount: '180000', type: PaymentType.cuota);
      for (final (items, reviewed, note) in <(List<CommitmentItem>, bool?, String)>[
        ([_arriendo, moto], null, cuota),
        ([], true, none),
        ([], false, other),
        ([], null, other),
        ([_arriendo], true, other),
      ]) {
        await _pump(tester, position: OnboardingSteps.balance, items: items, paymentsReviewed: reviewed);
        for (final text in [cuota, none, other]) {
          expect(find.text(text), text == note ? findsOneWidget : findsNothing, reason: '$note / $text');
        }
        await _end(tester);
      }
    });

    testWidgets(r'$0 y «Completar después» quedan distintos; vacío no deja continuar', (tester) async {
      final c = await _pump(tester, position: OnboardingSteps.balance);
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(_state(c).position, OnboardingSteps.balance);
      await tester.enterText(find.byType(TextField), '0');
      await tester.pump();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect((_state(c).position, _state(c).draft.balance), (OnboardingSteps.payments, '0'));
      expect(_state(c).draft.balanceSaidAt, DateTime(2026, 12, 24, 10));

      await tester.tap(find.byTooltip('Atrás'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Completar después'));
      await tester.pumpAndSettle();
      expect((_state(c).position, _state(c).draft.balance), (OnboardingSteps.payments, ''));
      expect(_state(c).draft.balanceSaidAt, isNull);
      await _end(tester);
    });

    testWidgets('desde un millón avisa el monto en palabras', (tester) async {
      await _pump(tester, position: OnboardingSteps.balance);
      await tester.enterText(find.byType(TextField), '1500000');
      await tester.pump();
      expect(find.text('≈ 1,5 millones de pesos'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '500');
      await tester.pump();
      // Con los separadores con que se ve el resto de la plata, no un «$1.000» fijo.
      final thousand = formatFor(regionForCountry('CO')).money(1000);
      expect(thousand, contains('1.000'));
      expect(find.text('Son menos de $thousand. ¿Faltan ceros?'), findsOneWidget);
      await _end(tester);
    });

    test('palabras del monto por idioma: plural, singular del portugués y separador de escritura', () {
      String words(num v, String language, [String decimal = ',']) => bigAmountWords(v, language, decimal);
      expect(words(1500000, 'es'), '1,5 millones');
      expect(words(1500000, 'en', '.'), '1.5 million');
      expect(words(1500000, 'pt'), '1,5 milhão');
      expect(words(1000000, 'es'), '1 millón');
      expect(words(1000000, 'en'), '1 million');
      expect(words(1000000, 'pt'), '1 milhão');
      expect(words(2000000, 'pt'), '2 milhões');
      expect(words(1040000, 'es'), '1 millón', reason: 'el plural se decide después de redondear');
      expect(words(2500000000, 'es'), '2,5 mil millones');
      expect(words(2500000000, 'en', '.'), '2.5 billion');
      expect(words(2500000000, 'pt'), '2,5 bilhões');
      expect(words(1000000000, 'pt'), '1 bilhão');
      // 999,96 millones redondea a 1000: se dice en miles de millones, no «1000 millones».
      expect(words(999960000, 'es'), '1 mil millones');
      expect(words(999960000, 'en'), '1 billion');
      expect(words(999940000, 'es'), '999,9 millones');
    });

    test('describeAmount: frase completa en es, en y pt, con el decimal de escritura del país', () {
      final co = formatFor(regionForCountry('CO'));
      const en = {
        ' de pesos': ' pesos',
        'Monto muy grande ({value}{unit}). Revisa que no sobren ceros.':
            'Very large amount ({value}{unit}). Check there are no extra zeros.',
      };
      String? say(String raw, Tr t, {MoneyFormat? format, bool inPesos = true}) =>
          describeAmount(raw, format: format ?? co, inPesos: inPesos, t: t)?.message;

      expect(say('1500000', _tr('es')), '≈ 1,5 millones de pesos');
      expect(say('1500000', _tr('en', en)), '≈ 1,5 million pesos');
      expect(say('1500000', _tr('pt', const {' de pesos': ' de pesos'})), '≈ 1,5 milhão de pesos');
      expect(
        say('250000000', _tr('es')),
        'Monto muy grande (250 millones de pesos). Revisa que no sobren ceros.',
      );
      expect(
        say('2500000000', _tr('en', en)),
        'Very large amount (2,5 billion pesos). Check there are no extra zeros.',
      );
      // Otra moneda: sin «de pesos», sin «¿faltan ceros?» y con el decimal con que se escribe allá.
      final us = formatFor(regionForCountry('US'));
      expect(
        say('1500000', _tr('en'), format: us, inPesos: false),
        '≈ ${bigAmountWords(1500000, 'en', us.inputDecimal)}',
      );
      expect(us.inputDecimal, '.');
      expect(say('500', _tr('en'), format: us, inPesos: false), isNull);

      expect(say('500', _tr('es')), 'Son menos de ${co.money(1000)}. ¿Faltan ceros?');
      expect(say('99999999999', _tr('es')), 'Supera el máximo permitido (${co.money(9999999999.99)}).');
      expect(
        describeAmount('99999999999', format: co, inPesos: true, t: _tr('es'))?.tone,
        RindeMoneyMessageTone.error,
      );
      for (final none in ['', '0', '250000']) {
        expect(say(none, _tr('es')), isNull, reason: none);
      }
    });

    testWidgets('con el teclado, el margen que sube el aviso y la ayuda crece con el tamaño de texto', (
      tester,
    ) async {
      await _pump(tester, position: OnboardingSteps.balance);
      expect(tester.widget<TextField>(find.byType(TextField)).scrollPadding.bottom, 120);
      await _end(tester);
      await _pump(tester, position: OnboardingSteps.balance, textScale: 2);
      expect(tester.widget<TextField>(find.byType(TextField)).scrollPadding.bottom, 240);
      await _end(tester);
    });

    testWidgets('al cambiar de paso se anuncia el título y «Paso n de m» al lector de pantalla', (
      tester,
    ) async {
      final said = _announcements(tester);
      await _pump(tester, position: OnboardingSteps.balance);
      expect(said, ['¿Cuánta plata tienes hoy?\nPaso 9 de 10']);

      await tester.tap(find.text('Completar después'));
      await tester.pumpAndSettle();
      expect(said, [
        '¿Cuánta plata tienes hoy?\nPaso 9 de 10',
        '¿Qué pagos tienes por delante?\nPaso 10 de 10',
      ]);
      await _end(tester);
    });

    testWidgets('en demostración marca el saldo propuesto hasta que la persona lo cambia', (tester) async {
      final c = await _pump(tester, position: OnboardingSteps.balance, scenario: 'movimientos');
      // Totales sintéticos de la demo: 2.500.000 − 1.850.000.
      expect(_state(c).draft.balance, '650000');
      expect(find.text('Dato de demostración'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '700000');
      await tester.pump();
      expect(find.text('Dato de demostración'), findsNothing);
      await _end(tester);
    });
  });

  group('Pagos', () {
    testWidgets('sin pagos: la pregunta, las tres opciones y las dos salidas', (tester) async {
      await _pump(tester);
      for (final text in [
        '¿Qué pagos tienes por delante?',
        '¿Tienes algún pago pendiente?',
        'Cuotas',
        'Moto, celular o préstamo',
        'Tarjeta de crédito',
        'El pago que viene',
        'Pagos fijos',
        'Arriendo, servicios o internet',
        'No tengo pagos pendientes',
        'Lo reviso después',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await _end(tester);
    });

    testWidgets('agregar una cuota vuelve a la lista; editarla no la duplica ni cambia cuándo se anotó', (
      tester,
    ) async {
      final c = await _pump(tester);
      await _tap(tester, _option('Cuotas'));
      for (final text in [
        'Agrega una cuota',
        '¿Qué vas a pagar?',
        'Valor de esta cuota (COP)',
        'Fecha de pago',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await tester.enterText(_sheetFields().at(0), 'Moto');
      await tester.enterText(_sheetFields().at(1), '180000');
      await tester.pump();
      await _pickDay(tester, 28);
      await _tap(tester, find.text('Guardar pago'));

      expect(find.byType(PaymentSheet), findsNothing);
      expect(find.text('Tus próximos pagos'), findsOneWidget);
      expect(find.text('28 dic'), findsOneWidget);
      var item = _state(c).draft.items.single;
      expect((item.type, item.frequency, item.startDate), (PaymentType.cuota, 'once', '2026-12-28'));
      final (key, created) = (item.key, item.createdOn);

      await _tap(tester, find.text('Editar'));
      await tester.enterText(_sheetFields().at(1), '200000');
      await tester.pump();
      await _tap(tester, find.text('Se repite cada mes'));
      await _tap(tester, find.text('Guardar pago'));
      item = _state(c).draft.items.single;
      expect((item.key, item.createdOn, item.amount), (key, created, '200000'));
      expect((item.frequency, item.dayOfMonth), ('monthly', '28'));
      expect(find.text('28 dic · Cada mes'), findsOneWidget);
      await _end(tester);
    });

    testWidgets('lo que falta se marca en el formulario, uno repetido también, y no se guarda', (
      tester,
    ) async {
      final c = await _pump(tester, items: const [_arriendo]);
      await _tap(tester, _option('Pago fijo'));
      await _tap(tester, find.text('Guardar pago'));
      expect(find.text('Escribe el nombre del pago.'), findsOneWidget);
      await tester.enterText(_sheetFields().at(0), 'arriendo ');
      await _tap(tester, find.text('Guardar pago'));
      expect(find.text('Escribe cuánto pagas por arriendo.'), findsOneWidget);
      await tester.enterText(_sheetFields().at(1), '5000');
      await _tap(tester, find.text('Guardar pago'));
      expect(find.text('Elige qué día pagas arriendo.'), findsOneWidget);
      await _pickDay(tester, 30);
      await _tap(tester, find.text('Guardar pago'));
      expect(find.text('Ya agregaste arriendo. Cambia el nombre o quítalo.'), findsOneWidget);
      expect(_state(c).draft.items, hasLength(1));
      await _end(tester);
    });

    testWidgets('uno que se repite y empieza en un mes o más no se guarda así: se descontaría antes', (
      tester,
    ) async {
      const problem = 'Este pago empieza en un mes o más. Guárdalo sin «Se repite cada mes».';
      final c = await _pump(tester);
      Future<void> pick(int months, int day) async {
        await _tap(tester, find.byType(DebtDateField));
        for (var i = 0; i < months; i++) {
          await tester.tap(
            find.descendant(of: find.byType(DatePickerDialog), matching: find.byType(IconButton)).last,
          );
          await tester.pumpAndSettle();
        }
        await tester.tap(
          find.descendant(of: find.byType(DatePickerDialog), matching: find.text('$day')).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }

      // Hoy es 24 de diciembre: el 24 de enero ya descontaría el de hoy.
      await _tap(tester, _option('Cuotas'));
      await tester.enterText(_sheetFields().at(0), 'Moto');
      await tester.enterText(_sheetFields().at(1), '180000');
      await tester.pump();
      await pick(1, 24);
      await _tap(tester, find.text('Se repite cada mes'));
      await _tap(tester, find.text('Guardar pago'));
      expect(find.text(problem), findsOneWidget);
      expect(_state(c).draft.items, isEmpty);

      // Sin repetirse se guarda con su fecha completa.
      await _tap(tester, find.text('Se repite cada mes'));
      expect(find.text(problem), findsNothing);
      await _tap(tester, find.text('Guardar pago'));
      var item = _state(c).draft.items.single;
      expect((item.frequency, item.startDate), ('once', '2027-01-24'));

      // Un día antes sí es el próximo.
      await _tap(tester, find.text('Editar'));
      await pick(0, 23);
      await _tap(tester, find.text('Se repite cada mes'));
      await _tap(tester, find.text('Guardar pago'));
      item = _state(c).draft.items.single;
      expect((item.frequency, item.dayOfMonth), ('monthly', '23'));
      await _end(tester);
    });

    testWidgets('eliminar pide confirmación', (tester) async {
      final c = await _pump(tester, items: const [_arriendo]);
      await _tap(tester, find.text('Editar'));
      await _tap(tester, find.text('Eliminar pago'));
      expect(_state(c).draft.items, hasLength(1));
      await _tap(tester, find.text('Sí, eliminar'));
      expect(find.byType(PaymentSheet), findsNothing);
      expect(_state(c).draft.items, isEmpty);
      expect(find.text('¿Qué pagos tienes por delante?'), findsOneWidget);
      await _end(tester);
    });

    testWidgets('un pago de antes que se repite de otra forma la conserva si no se toca la fecha', (
      tester,
    ) async {
      const old = CommitmentItem(
        key: 'k1',
        name: 'Arriendo',
        amount: '800000',
        frequency: 'twice_monthly',
        dayOfMonth: '15',
        secondDay: '30',
      );
      final c = await _pump(tester, items: const [old]);
      expect(find.text('15 ene 2027 · Dos veces al mes'), findsOneWidget);
      await _tap(tester, find.text('Editar'));
      await tester.enterText(_sheetFields().at(1), '900000');
      await _tap(tester, find.text('Guardar pago'));
      final item = _state(c).draft.items.single;
      expect(
        (item.amount, item.frequency, item.dayOfMonth, item.secondDay),
        ('900000', 'twice_monthly', '15', '30'),
      );
      await _end(tester);
    });

    testWidgets('confirmar manda los pagos y sus deudas, y muestra lo que se habría enviado', (tester) async {
      final c = await _pump(tester);
      final repo = c.read(onboardingRepositoryProvider) as DemoOnboardingRepository;
      await _addPayment(tester, 'Cuotas', 'Moto', '180000');
      await _addPayment(tester, 'Tarjeta', 'Visa', '90000', day: 29);
      await _tap(tester, find.text('Confirmar mis pagos'));

      expect(_state(c).outcome, OnboardingOutcome.demoSaved);
      final welcome = repo.calls.singleWhere((call) => call.operation == DemoOperation.welcome);
      final body = welcome.body! as Map<String, dynamic>;
      expect(body['balance'], isNull);
      expect(body['debts'], ['cuotas', 'tarjeta']);
      expect((body['commitments'] as List).first, {
        'name': 'Moto',
        'amount': 180000,
        'dayOfMonth': 28,
        'kind': 'fixed',
        'frequency': 'once',
        'month': null,
        'startDate': '2026-12-28',
        'secondDay': null,
      });
      expect(find.text('Demostración terminada'), findsOneWidget);
      expect(find.text('POST /money-profile/welcome'), findsOneWidget);
      await _end(tester);
    });

    test('próxima fecha: la vigente, la de este mes, la del otro, y el último día de un mes corto', () {
      String? next(String day, String today, {String? start, String frequency = 'monthly'}) =>
          nextPaymentDate(
            CommitmentItem(key: 'k', name: 'x', dayOfMonth: day, startDate: start, frequency: frequency),
            today,
          );
      expect(next('28', '2026-12-24'), '2026-12-28');
      expect(next('5', '2026-12-24'), '2027-01-05');
      expect(next('31', '2027-02-10'), '2027-02-28');
      expect(next('5', '2026-12-24', start: '2027-02-05'), '2027-02-05');
      expect(next('5', '2026-12-24', start: '2026-12-05'), '2027-01-05');
      expect(next('', '2026-12-24', start: '2026-12-05', frequency: 'once'), '2026-12-05');
      expect(next('', '2026-12-24'), isNull);
    });
  });

  testWidgets('mientras guarda no se edita: los toques no llegan, y si falla se puede corregir', (
    tester,
  ) async {
    final repo = _PendingRepo();
    final c = await _pump(tester, repo: repo, items: const [_arriendo]);
    await tester.tap(find.text('Confirmar mis pagos'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_state(c).busy, OnboardingBusy.finishing);
    expect(repo.bodies, hasLength(1));
    expect(find.text('Editar'), findsNothing);
    await tester.tap(find.text('Lo reviso después'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
    expect(repo.bodies, hasLength(1));

    repo.reply.completeError(const ApiException(code: ApiCodes.network));
    await tester.pumpAndSettle();
    expect(_state(c).busy, isNull);
    await _tap(tester, find.text('Editar'));
    expect(find.byType(PaymentSheet), findsOneWidget);
    await _end(tester);
  });

  testWidgets('salir de «solo las preguntas» sin terminar: va al Inicio y la entrada ya no devuelve aquí', (
    tester,
  ) async {
    final c = await _pump(
      tester,
      position: OnboardingSteps.income,
      home: const OnboardingScreen(mode: OnboardingMode.questions),
    );
    expect(c.read(resumeDeferredProvider), isFalse);
    await tester.tap(find.byTooltip('Atrás'));
    await tester.pumpAndSettle();
    expect(find.text('inicio falso'), findsOneWidget);
    expect(c.read(resumeDeferredProvider), isTrue);
    await _end(tester);
  });

  for (final (scale, theme, name) in [(2.0, RindeTheme.dark, 'oscuro'), (1.3, RindeTheme.light, 'claro')]) {
    testWidgets('320 × 568, texto ×$scale en tema $name: saldo, pagos e invitación sin desbordes', (
      tester,
    ) async {
      const size = Size(320, 568);
      await _pump(tester, position: OnboardingSteps.balance, textScale: scale, theme: theme, size: size);
      await tester.enterText(find.byType(TextField), '150000000');
      await tester.pump();
      expect(find.textContaining('Monto muy grande'), findsOneWidget);
      await _end(tester);

      await _pump(tester, textScale: scale, theme: theme, size: size);
      expect(find.text('Cuotas'), findsOneWidget);
      await _addPayment(tester, 'Cuotas', 'Cuota del celular de mi hermana', '1800000');
      expect(find.byType(PaymentRow), findsOneWidget);
      await _tap(tester, find.text('Editar'));
      await _tap(tester, find.text('Eliminar pago'));
      await _end(tester);

      await _pump(
        tester,
        home: const Scaffold(body: SingleChildScrollView(child: MoneyInviteCard())),
        repo: _PendingRepo(),
        textScale: scale,
        theme: theme,
        size: size,
      );
      expect(find.text('Responder'), findsOneWidget);
      await _end(tester);
    });
  }

  group('Invitación del inicio', () {
    testWidgets('«Ahora no» envía {} una sola vez aunque se toque dos veces y muestra el error', (
      tester,
    ) async {
      final repo = _PendingRepo();
      await _pump(
        tester,
        home: const Scaffold(body: SingleChildScrollView(child: MoneyInviteCard())),
        repo: repo,
      );

      await tester.tap(find.text('Ahora no'));
      await tester.pump();
      await tester.tap(find.text('Ahora no'));
      await tester.pump();
      expect(repo.bodies, [<String, dynamic>{}]);

      repo.reply.completeError(const ApiException(code: ApiCodes.network));
      await tester.pumpAndSettle();
      expect(find.text(ApiMessages.network), findsOneWidget);

      // Después del error se puede reintentar.
      repo.reply = Completer<void>()..complete();
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(repo.bodies, hasLength(2));
      await _end(tester);
    });

    testWidgets('«Ahora no» borra un borrador a medias, pero no uno que ya salió', (tester) async {
      for (final sent in [null, '{"balance":900000}']) {
        final repo = _PendingRepo()..reply = (Completer<void>()..complete());
        final c = await _pump(
          tester,
          home: const Scaffold(body: SingleChildScrollView(child: MoneyInviteCard())),
          repo: repo,
        );
        final user = c.read(accountProvider)!.user.id;
        final drafts = c.read(draftStoreProvider);
        await drafts.write(
          user,
          OnboardingDraft(position: 9, country: 'CO', language: 'es', sentWelcome: sent).toJson(),
        );
        await tester.tap(find.text('Ahora no'));
        await tester.pumpAndSettle();
        expect(await drafts.read(user) != null, sent != null, reason: '$sent');
        await _end(tester);
      }
    });

    testWidgets('«Responder» abre las tres preguntas', (tester) async {
      await _pump(
        tester,
        home: const Scaffold(body: SingleChildScrollView(child: MoneyInviteCard())),
        repo: _PendingRepo(),
      );
      expect(find.text('¿Ya tenías plata cuando empezaste?'), findsOneWidget);
      await tester.tap(find.text('Responder'));
      await tester.pumpAndSettle();
      expect(find.text('preguntas falsas'), findsOneWidget);
      await _end(tester);
    });
  });

  testWidgets('la celebración sigue sola; con movimiento reducido, a los 700 ms', (tester) async {
    var done = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: RindeTheme.light,
          builder: (context, child) =>
              MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
          home: CelebrationView(onDone: () => done++),
        ),
      ),
    );
    expect(find.text('¡Listo!'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 650));
    expect(done, 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(done, 1);
    await _end(tester);
  });
}
