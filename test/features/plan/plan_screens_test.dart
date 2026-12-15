// Pantallas de Planear con los datos del servidor ya cargados: qué muestran (textos de la web, lo
// que calcula el servidor tal cual), a dónde llevan y que nada se desborde a 320 de ancho con la
// letra agrandada, en los dos temas.
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';
import 'package:rinde_mobile/design/widgets/rinde_money_field.dart';
import 'package:rinde_mobile/design/widgets/rinde_text_field.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/features/debts/application/debts_writer.dart';
import 'package:rinde_mobile/features/debts/data/debt_models.dart';
import 'package:rinde_mobile/features/debts/presentation/widgets/debt_date_field.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/data/home_models.dart';
import 'package:rinde_mobile/features/money/application/money_writer.dart';
import 'package:rinde_mobile/features/money/presentation/widgets/money_shortcuts.dart';
import 'package:rinde_mobile/features/movements/domain/movement.dart';
import 'package:rinde_mobile/features/plan/application/plan_providers.dart';
import 'package:rinde_mobile/features/plan/data/plan_models.dart';
import 'package:rinde_mobile/features/plan/presentation/budget_detail_screen.dart';
import 'package:rinde_mobile/features/plan/presentation/budgets_screen.dart';
import 'package:rinde_mobile/features/plan/presentation/calendar_screen.dart';
import 'package:rinde_mobile/features/plan/presentation/liquidity_screen.dart';
import 'package:rinde_mobile/features/plan/presentation/plan_screen.dart';
import 'package:rinde_mobile/features/shell/presentation/rinde_tab_scaffold.dart' show RindeTabBar;

import '../../support/debt_fixtures.dart';

String _m(num value) => formatFor(kDefaultRegion).money(value);

const _budgets = [
  BudgetStatus(
    id: 'p1',
    category: 'alimentacion',
    amount: 200000,
    consumed: 172000,
    percentage: 86,
    level: BudgetLevel.warning,
  ),
  BudgetStatus(
    id: 'p2',
    category: 'entretenimiento',
    amount: 150000,
    consumed: 186000,
    percentage: 124,
    level: BudgetLevel.exceeded,
  ),
];

final _calendarJson = <String, dynamic>{
  'month': '2026-11',
  'today': '2026-11-22',
  'money': 180000,
  'projectedUntil': null,
  'events': [
    {
      'date': '2026-11-24',
      'kind': 'compromiso',
      'id': 'c1',
      'name': 'Plan celular',
      'amount': 45000,
      'status': 'pendiente',
      'balanceAfter': 135000,
      'risk': 'ok',
    },
    {
      'date': '2026-11-27',
      'kind': 'compromiso',
      'id': 'c2',
      'name': 'PILA',
      'amount': 228000,
      'status': 'pendiente',
      'balanceAfter': -93000,
      'risk': 'negativo',
    },
    {
      'date': '2026-11-28',
      'kind': 'cobro',
      'id': 'd1',
      'name': 'Laura',
      'amount': 20000,
      'status': 'pendiente',
    },
  ],
  'cardDates': [
    {'date': '2026-11-30', 'kind': 'corte', 'id': 't1', 'name': 'Mi Visa', 'amount': null, 'status': null},
  ],
  'totals': {'pending': 273000, 'paid': 0},
};
final _calendar = PaymentCalendar.fromJson(_calendarJson);

final _liquidityJson = {
  'ready': true,
  'today': '2026-11-22',
  'money': 180000,
  'pace': null,
  'until': '2026-11-30',
  'days': [
    {'date': '2026-11-22', 'end': 180000, 'events': []},
    {
      'date': '2026-11-24',
      'end': 135000,
      'events': [
        {'kind': 'compromiso', 'name': 'Plan celular', 'amount': 45000},
      ],
    },
    {
      'date': '2026-11-27',
      'end': -93000,
      'events': [
        {'kind': 'compromiso', 'name': 'PILA', 'amount': 228000},
      ],
    },
  ],
  'firstShortfall': {
    'date': '2026-11-27',
    'missing': 93000,
    'causes': [
      {'kind': 'compromiso', 'name': 'PILA', 'amount': 228000, 'date': '2026-11-27'},
    ],
  },
  'lowest': {'date': '2026-11-27', 'amount': -93000},
  'risk': 'falta',
  'safeDailySpend': 0,
  'receivable': 20000,
  'assumptions': ['No contamos ingresos futuros: solo la plata que ya tienes.'],
};
final _liquidity = Liquidity.fromJson(_liquidityJson);

/// Los mismos datos con cada monto en 9.999.999.999 (con su signo), el máximo que deja escribir la app.
Map<String, dynamic> _huge(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json), reviver: (_, v) => v is num && v != 0 ? v.sign * 9999999999 : v)
        as Map<String, dynamic>;

/// Crear un pago fijo sin servidor: solo guarda lo que se mandó.
class _MoneyWriter extends MoneyWriter {
  _MoneyWriter(super.ref);
  final sent = <Map<String, dynamic>>[];

  @override
  Future<void> createCommitment(Map<String, dynamic> body) async => sent.add(body);
}

/// Crear una deuda responde la cuenta guardada, o [fail].
class _DebtsWriter extends DebtsWriter {
  _DebtsWriter(super.ref);
  Object? fail;

  @override
  Future<(Debt?, String?)> create(Map<String, dynamic> body) async {
    if (fail case final e?) throw e;
    return (Debt.fromJson(onceJson(kind: 'payable', person: '${body['person']}', dueDate: null)), null);
  }
}

/// El campo de texto de un formulario por su etiqueta.
Finder _field(String label) => find.descendant(
  of: find
      .ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is RindeTextField || w is RindeMoneyField),
      )
      .first,
  matching: find.byType(EditableText),
);

Future<GoRouter> _pump(
  WidgetTester tester,
  String initial, {
  Size size = const Size(390, 844),
  double textScale = 1,
  TextScaler? scaler,
  ThemeData? theme,
  PaymentCalendar? calendar,
  Liquidity? liquidity,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(path: Routes.plan, builder: (_, _) => const PlanScreen()),
      GoRoute(path: Routes.budgets, builder: (_, _) => const BudgetsScreen()),
      GoRoute(
        path: '${Routes.budgets}/:category',
        builder: (_, s) => BudgetDetailScreen(
          category: s.pathParameters['category']!,
          month: s.uri.queryParameters['mes'] ?? '2026-11',
        ),
      ),
      GoRoute(path: Routes.calendar, builder: (_, _) => const CalendarScreen()),
      GoRoute(path: Routes.liquidity, builder: (_, _) => const LiquidityScreen()),
      // Los destinos a los que llevan: un marcador con su ruta.
      for (final path in [
        Routes.app,
        Routes.myMoney,
        Routes.payments,
        Routes.toConfirm,
        Routes.debts,
        '${Routes.debts}/:id',
        Routes.record,
      ])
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
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig(apiBaseUrl: '', environment: 'local')),
        sessionStorageProvider.overrideWithValue(MemorySessionStorage()),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 22, 10)),
        budgetsMonthProvider.overrideWith((ref, _) async => _budgets),
        homeCategoryNamesProvider.overrideWith(
          (ref, _) async => const {'alimentacion': 'Alimentación', 'entretenimiento': 'Entretenimiento'},
        ),
        budgetMovementsProvider.overrideWith(
          (ref, _) async => const MovementPage(items: [], page: 1, pageSize: 50, total: 0),
        ),
        calendarMonthProvider.overrideWith((ref, _) async => calendar ?? _calendar),
        liquidityProvider.overrideWith((ref, _) async => liquidity ?? _liquidity),
        ...overrides,
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: theme ?? RindeTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: scaler ?? TextScaler.linear(textScale), disableAnimations: true),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('Presupuestos: topes del mes, el aviso más grave y cada fila con lo que dice el servidor', (
    tester,
  ) async {
    await _pump(tester, Routes.budgets);
    expect(find.text('Tus presupuestos'), findsOneWidget);
    expect(find.text('Noviembre de 2026'), findsOneWidget);
    expect(find.text('TOPES DEL MES'), findsOneWidget);
    // La suma de los límites y de lo gastado (en centavos), no un cálculo del porcentaje de cada uno.
    expect(find.textContaining('350.000'), findsOneWidget);
    expect(find.text('Te pasaste del presupuesto de Entretenimiento.'), findsOneWidget);
    expect(find.text('86 %'), findsOneWidget);
    expect(find.textContaining('Quedan ${_m(28000)} de ${_m(200000)}'), findsOneWidget);
    expect(find.textContaining('Te pasaste por ${_m(36000)} de ${_m(150000)}'), findsOneWidget);

    await tester.tap(find.byTooltip('Mes siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('Diciembre de 2026'), findsOneWidget);

    await tester.tap(find.text('Alimentación'));
    await tester.pumpAndSettle();
    final detail = tester.widget<BudgetDetailScreen>(find.byType(BudgetDetailScreen));
    expect((detail.category, detail.month), ('alimentacion', '2026-12'));
    expect(find.text('Vas en'), findsOneWidget);
    expect(find.text('Aún no hay movimientos en este presupuesto.'), findsOneWidget);
  });

  testWidgets('Presupuesto pasado del tope: primero «Ver movimientos», no «Anotar»', (tester) async {
    await _pump(tester, Routes.budgets);
    await tester.tap(find.text('Entretenimiento').first);
    await tester.pumpAndSettle();
    expect(find.text('Ver movimientos'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Ver movimientos')).dx,
      lessThan(tester.getTopLeft(find.text('Anotar')).dx),
    );
  });

  testWidgets('Calendario: lo que queda después de cada pago, el hueco del motor y lo que me deben aparte', (
    tester,
  ) async {
    await _pump(tester, Routes.calendar);
    expect(find.text('Noviembre 2026'), findsOneWidget);
    expect(find.text('No te alcanza: ${_m(-93000)}'), findsOneWidget);
    expect(find.text('Te quedan ${_m(135000)}'), findsOneWidget);
    expect(find.text('Te debe · no se suma a tu plata'), findsOneWidget);
    expect(find.text('+${_m(20000)}'), findsOneWidget);
    expect(
      find.text('Corte de la tarjeta · lo que compres después va al siguiente extracto'),
      findsOneWidget,
    );
    expect(find.textContaining('te faltan ${_m(93000)}. Ver qué pasa'), findsOneWidget);

    // Tocar un día abre lo que tiene y deja agregarle algo; con TalkBack, con doble toque.
    final day = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^27 nov, 1 elemento')));
    expect(day.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^27 nov, 1 elemento')));
    await tester.pumpAndSettle();
    expect(find.text('Agregar a este día'), findsOneWidget);
    await tester.tap(find.text('Agregar a este día'));
    await tester.pumpAndSettle();
    expect(find.text('Agregar al 27 nov'), findsOneWidget);
    expect(find.text('Pago fijo'), findsOneWidget);
    expect(find.text('Arriendo, servicios, cuotas. Tú eliges cada cuánto se repite.'), findsOneWidget);
    // El formulario arranca con el día tocado: su día del mes y, si se vuelve de fecha, esa fecha.
    await tester.tap(find.text('Pago fijo'));
    await tester.pumpAndSettle();
    expect(find.text('Nuevo pago'), findsOneWidget);
    expect(find.widgetWithText(TextField, '27'), findsOneWidget);
    await tester.ensureVisible(find.text('Cada semana'));
    await tester.tap(find.text('Cada semana'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(DebtDateField), matching: find.text('27 nov')), findsOneWidget);
  });

  testWidgets('Calendario: un cobro con id abre SU deuda, no la lista', (tester) async {
    await _pump(tester, Routes.calendar);
    await tester.ensureVisible(find.text('Laura'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Laura'));
    await tester.pumpAndSettle();
    expect(find.text('DESTINO ${Routes.debt('d1')}'), findsOneWidget);
  });

  testWidgets('Calendario: «Pago fijo creado.» queda arriba del calendario y cambiar de mes lo borra', (
    tester,
  ) async {
    late _MoneyWriter writer;
    await _pump(
      tester,
      Routes.calendar,
      // Alta: el formulario entero cabe sin desplazarse.
      size: const Size(390, 2000),
      overrides: [moneyWriterProvider.overrideWith((ref) => writer = _MoneyWriter(ref))],
    );
    await tester.tap(find.bySemanticsLabel(RegExp(r'^27 nov, 1 elemento')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar a este día'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pago fijo'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Nombre'), 'Gimnasio');
    await tester.enterText(_field('Monto'), '90000');
    await tester.tap(find.text('Guardar pago'));
    await tester.pumpAndSettle();

    expect(writer.sent.single, containsPair('dayOfMonth', 27));
    final banner = find.widgetWithText(RindeBanner, 'Pago fijo creado.');
    expect(tester.widget<RindeBanner>(banner).tone, RindeBannerTone.confirm);
    expect(
      tester.getTopLeft(banner).dy,
      lessThan(tester.getTopLeft(find.bySemanticsLabel(RegExp(r'^27 nov, 1 elemento'))).dy),
    );

    await tester.tap(find.byTooltip('Mes siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('Pago fijo creado.'), findsNothing);
  });

  testWidgets(
    'Calendario: una deuda nueva abre «Deuda guardada» y vuelve al calendario; sin confirmar, el aviso '
    'se queda (antes se perdía)',
    (tester) async {
      late _DebtsWriter writer;
      await _pump(
        tester,
        Routes.calendar,
        size: const Size(390, 2000),
        overrides: [debtsWriterProvider.overrideWith((ref) => writer = _DebtsWriter(ref))],
      );
      Future<void> create() async {
        for (final step in [
          find.bySemanticsLabel(RegExp(r'^27 nov, 1 elemento')),
          find.text('Agregar a este día'),
        ]) {
          await tester.tap(step);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Cuenta'));
        await tester.pumpAndSettle();
        await tester.enterText(_field('¿A quién le debes?'), 'Tío Jorge');
        await tester.enterText(_field('¿Cuánto? (COP)'), '120000');
        await tester.tap(find.text('Siguiente'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar deuda'));
        await tester.pumpAndSettle();
      }

      await create();
      expect(find.text('Deuda guardada'), findsOneWidget);
      expect(find.text('Le debes a Tío Jorge'), findsOneWidget);
      await tester.tap(find.text('Volver al calendario'));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarScreen), findsOneWidget);
      expect(find.byType(RindeBanner), findsNothing);

      writer.fail = const ApiException(
        code: ApiCodes.unconfirmed,
        serverMessage: DebtsWriter.unconfirmedText,
      );
      await create();
      expect(find.text('Deuda guardada'), findsNothing);
      expect(find.widgetWithText(RindeBanner, DebtsWriter.unconfirmedText), findsOneWidget);
    },
  );

  testWidgets('Próximos días: el resumen, por qué pasa y cómo evitarlo salen de la proyección del servidor', (
    tester,
  ) async {
    await _pump(tester, Routes.liquidity);
    expect(find.text('El 27 de noviembre te faltan ${_m(93000)}'), findsOneWidget);
    expect(find.text('—'), findsOneWidget, reason: 'sin gasto normal no se inventa uno');
    expect(find.text('Pago del mes · 27 nov'), findsOneWidget);
    expect(find.textContaining('Cobra lo que te deben (${_m(20000)}): te faltaría menos.'), findsOneWidget);
    final assumption = find.text('No contamos ingresos futuros: solo la plata que ya tienes.');
    expect(assumption, findsOneWidget);
    // Antes del gráfico, no al final.
    expect(
      tester.getTopLeft(assumption).dy,
      lessThan(tester.getTopLeft(find.textContaining('Día por día, hasta el')).dy),
    );
  });

  testWidgets('Calendario: la leyenda solo sale con pagos; vacío dice que aún no hay', (tester) async {
    await _pump(tester, Routes.calendar);
    expect(find.text('Te queda poco'), findsOneWidget);
    expect(find.text('Aún no hay pagos este mes'), findsNothing);
    await _pump(
      tester,
      Routes.calendar,
      calendar: PaymentCalendar.fromJson({..._calendarJson, 'events': [], 'cardDates': []}),
    );
    expect(find.text('Te queda poco'), findsNothing);
    expect(find.text('Aún no hay pagos este mes'), findsOneWidget);
  });

  testWidgets('Próximos días: tocar un día de la gráfica dice cuánto queda y qué se paga (DayTooltip)', (
    tester,
  ) async {
    await _pump(tester, Routes.liquidity);
    expect(find.textContaining('Te faltan '), findsNothing);
    final chart = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter?.runtimeType.toString() == '_LiquidityChart',
    );
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    // El último día, a la derecha: el del hueco.
    await tester.tapAt(tester.getTopRight(chart) + const Offset(-10, 100));
    await tester.pumpAndSettle();
    expect(find.text('Te faltan ${_m(93000)}'), findsOneWidget);
    expect(find.text('PILA: -${_m(228000)}'), findsOneWidget);
  });

  for (final (name, theme) in [('claro', RindeTheme.light), ('oscuro', RindeTheme.dark)]) {
    // 115 a 125 %: pasos reales de Android y Samsung, posibles con el tope de 130 % de la app.
    testWidgets(
      '320 de ancho y letra del 115 % al 130 % (tope de la app) y al doble, tema $name: nada se desborda',
      (tester) async {
        for (final scale in [1.15, 1.2, 1.25, 1.3, 2.0]) {
          for (final route in [
            Routes.plan,
            Routes.budgets,
            '${Routes.budgets}/entretenimiento',
            Routes.calendar,
            Routes.liquidity,
          ]) {
            await _pump(tester, route, size: const Size(320, 568), textScale: scale, theme: theme);
            expect(tester.takeException(), isNull, reason: '$route ×$scale');
          }
        }
      },
    );
  }

  testWidgets('320 de ancho con montos de 10 cifras: el Calendario y Próximos días no se desbordan', (
    tester,
  ) async {
    for (final scale in [1.0, 1.15, 1.3]) {
      for (final route in [Routes.calendar, Routes.liquidity]) {
        await _pump(
          tester,
          route,
          size: const Size(320, 568),
          textScale: scale,
          calendar: PaymentCalendar.fromJson(_huge(_calendarJson)),
          liquidity: Liquidity.fromJson(_huge(_liquidityJson)),
        );
        expect(tester.takeException(), isNull, reason: '$route ×$scale');
      }
    }
  });

  testWidgets(
    'Planear: las tarjetas siempre en dos columnas, también con letra grande; ninguna palabra se parte',
    (tester) async {
      for (final (size, scaler) in [
        (const Size(800, 1200), TextScaler.linear(1.0)),
        (const Size(320, 568), TextScaler.linear(1.0)),
        (const Size(360, 640), TextScaler.linear(1.3)),
        // El Galaxy A36 de David: 411 de ancho y la letra al 170 %, que Android 14+ aplica sin proporción.
        (const Size(411, 891), const _AndroidScaler()),
        (const Size(411, 891), TextScaler.linear(1.7)),
        (const Size(320, 568), TextScaler.linear(2.0)),
      ]) {
        final at = '$size ×${scaler.scale(16) / 16}';
        await _pump(tester, Routes.plan, size: size, scaler: scaler);
        double top(String label) => tester.getTopLeft(find.text(label)).dy;
        expect(top('Deudas'), top('Tarjetas'), reason: '$at: dos por fila');
        await tester.scrollUntilVisible(find.text('Próximos días'), 300);
        expect(top('Presupuestos'), top('Próximos días'), reason: '$at: dos por fila');
        final texts = find.descendant(of: find.byType(ShortcutGrid), matching: find.byType(RichText));
        for (final element in texts.evaluate()) {
          final text = element.renderObject! as RenderParagraph;
          expect(
            text.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(text.constraints.maxWidth + 0.01),
            reason: '$at: ${text.text.toPlainText()}',
          );
        }
        await tester.scrollUntilVisible(find.text('Si te toca declarar'), 300);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: at);
      }
    },
  );

  testWidgets('Planear: cada fila de «Más herramientas» es un botón que dice su nombre y su detalle', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, Routes.plan);
    for (final (label, detail) in [
      ('Consejos', 'Tu semana y la IA'),
      ('Renta y DIAN', 'Si te toca declarar'),
    ]) {
      await tester.scrollUntilVisible(find.text(detail), 300);
      expect(
        tester.getSemantics(find.text(label)),
        isSemantics(label: '$label\n$detail', isButton: true, hasTapAction: true),
        reason: label,
      );
    }
    // Exportar vive en Movimientos: Planear no lo repite.
    expect(find.text('Excel o PDF'), findsNothing);
    handle.dispose();
  });

  testWidgets('la barra se esconde con el teclado abierto, en Planear y en una subpantalla (NAV-1)', (
    tester,
  ) async {
    addTearDown(tester.view.resetViewInsets);
    for (final route in [Routes.plan, Routes.budgets]) {
      await _pump(tester, route);
      expect(find.byType(RindeTabBar), findsOneWidget, reason: route);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      expect(find.byType(RindeTabBar), findsNothing, reason: '$route con teclado');
      tester.view.resetViewInsets();
      await tester.pump();
      expect(find.byType(RindeTabBar), findsOneWidget, reason: '$route sin teclado');
    }
  });

  group('Próximos días y Calendario llevan a donde se arregla lo que falta', () {
    Future<void> follow(WidgetTester tester, String link, String route) async {
      await tester.scrollUntilVisible(find.text(link), 200);
      // Al centro: abajo la tapa la barra de pestañas.
      await Scrollable.ensureVisible(tester.element(find.text(link)), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(find.text(link));
      await tester.pumpAndSettle();
      expect(find.text('DESTINO $route'), findsOneWidget, reason: link);
    }

    testWidgets('sin Mi plata configurada, Próximos días manda a Mi plata', (tester) async {
      await _pump(
        tester,
        Routes.liquidity,
        liquidity: Liquidity.fromJson({'ready': false, 'today': '2026-11-22'}),
      );
      expect(find.text('Ir a Pagos fijos'), findsNothing);
      await follow(tester, 'Ir a Mi plata', Routes.myMoney);
    });

    testWidgets('con Mi plata pero sin nada que proyectar, manda a Pagos fijos', (tester) async {
      await _pump(
        tester,
        Routes.liquidity,
        liquidity: Liquidity.fromJson({
          ..._liquidityJson,
          'days': [
            {'date': '2026-11-22', 'end': 180000, 'events': []},
          ],
          'firstShortfall': null,
          'lowest': null,
          'risk': 'ok',
        }),
      );
      expect(find.text('Ir a Mi plata'), findsNothing);
      await follow(tester, 'Ir a Pagos fijos', Routes.payments);
    });

    testWidgets('con proyección, «Editar mis pagos fijos» abre Pagos fijos', (tester) async {
      await _pump(tester, Routes.liquidity);
      await follow(tester, 'Editar mis pagos fijos', Routes.payments);
    });

    testWidgets('el Calendario sin pagos manda a Pagos fijos, no a Mi plata', (tester) async {
      await _pump(
        tester,
        Routes.calendar,
        calendar: PaymentCalendar.fromJson({..._calendarJson, 'events': [], 'cardDates': []}),
      );
      await follow(tester, 'Pagos fijos', Routes.payments);
    });
  });

  testWidgets('Planear en el iPhone: «Por confirmar» sí aparece (allí llega el atajo de Apple Pay)', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await _pump(tester, Routes.plan);
      await tester.scrollUntilVisible(find.text('Gastos que llegaron solos'), 300);
      expect(find.text('Por confirmar'), findsOneWidget);
      // Con los dibujos los grupos son más altos: la fila se trae al centro antes de tocarla.
      await tester.ensureVisible(find.text('Por confirmar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Por confirmar'));
      await tester.pumpAndSettle();
      expect(find.text('DESTINO ${Routes.toConfirm}'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

/// La letra grande de Android 14+: no lineal, los textos pequeños crecen más que los grandes (con «170 %»,
/// 12 → ×1,7 pero 18 → ×1,35). Con ella se vio «Presupuesto/s» partido en el teléfono de David.
class _AndroidScaler extends TextScaler {
  const _AndroidScaler();

  @override
  double scale(double fontSize) => fontSize * (fontSize <= 14 ? 1.7 : 1.35);

  @override
  double get textScaleFactor => 1.7;

  @override
  TextScaler clamp({double minScaleFactor = 0, double maxScaleFactor = double.infinity}) => this;
}
