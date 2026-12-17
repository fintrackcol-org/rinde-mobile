// Cuentas (bloque 5B): /app/cuentas con «Me deben» | «Debo», las tarjetas de cada cuenta, las
// saldadas, las hojas (nueva/editar en dos pasos, abono y saldar), todos los estados, montos ocultos
// (también para el lector), en/pt con USD/BRL y 320 de ancho con la letra al doble, claro y oscuro.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/design/widgets/rinde_date_box.dart';
import 'package:rinde_mobile/design/widgets/rinde_feedback.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/core/region/region_provider.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/tokens/rinde_colors.dart';
import 'package:rinde_mobile/design/widgets/rinde_line.dart';
import 'package:rinde_mobile/design/widgets/rinde_money_field.dart';
import 'package:rinde_mobile/design/widgets/rinde_text_field.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/debts/application/debts_providers.dart';
import 'package:rinde_mobile/features/debts/data/debt_models.dart';
import 'package:rinde_mobile/features/debts/data/debts_repository.dart';
import 'package:rinde_mobile/features/debts/presentation/debt_detail_screen.dart';
import 'package:rinde_mobile/features/debts/presentation/debt_payments_screen.dart';
import 'package:rinde_mobile/features/debts/presentation/debts_screen.dart';
import 'package:rinde_mobile/features/debts/presentation/widgets/debt_card.dart';
import 'package:rinde_mobile/features/debts/presentation/widgets/debt_date_field.dart';
import 'package:rinde_mobile/features/debts/presentation/widgets/debt_done_view.dart';
import 'package:rinde_mobile/features/debts/presentation/widgets/debt_payment_sheet.dart';
import 'package:rinde_mobile/features/debts/presentation/widgets/debt_sheet.dart';
import 'package:rinde_mobile/features/debts/presentation/widgets/settle_sheet.dart';
import 'package:rinde_mobile/features/home/application/home_providers.dart';
import 'package:rinde_mobile/features/home/data/home_repository.dart';
import 'package:rinde_mobile/features/money/data/money_repository.dart';
import 'package:rinde_mobile/features/onboarding/data/draft_store.dart';

import '../../support/debt_fixtures.dart';
import '../../support/fake_debts_repository.dart';
import '../../support/fake_home_repository.dart';
import '../../support/fake_money_repository.dart';

import 'package:rinde_mobile/features/money/data/money_models.dart';

const _ana = Session(
  user: AuthUser(id: 'a', email: 'ana@rinde.co', name: 'Ana'),
  accessToken: 'a',
  refreshToken: 'r',
);

class _Sessions extends SessionController {
  @override
  Future<SessionState> build() => SynchronousFuture(const SessionState(session: _ana));
}

final _cop = formatFor(kDefaultRegion);
String _m(num value) => _cop.money(value);

late FakeDebtsRepository repo;

/// «Laura Gómez» me debe 60.000 de una vez, para el 30 nov; «Prueba QA» (QA): le debo 300.000 en 3
/// cuotas con un abono de 100.000; «Mamá», saldada con «Ya me pagó todo»; «Juan», saldada por un abono.
final _laura = onceJson(id: 'd2', person: 'Laura Gómez', note: 'le presté para el bus');
final _qa = debtJson();
final _mama = onceJson(
  id: 'd3',
  person: 'Mamá',
  amount: 50000,
  settledAt: '2026-11-20T10:00:00Z',
  transactionId: 'm9',
);
final _juan = onceJson(id: 'd4', person: 'Juan', amount: 10000, settledAt: '2026-11-19T10:00:00Z');

Translations _translations() => Translations({
  for (final language in const ['en', 'pt'])
    language: (jsonDecode(File('assets/l10n/$language.json').readAsStringSync()) as Map).map(
      (k, v) => MapEntry('$k', '$v'),
    ),
});

Future<GoRouter> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double textScale = 1,
  ThemeData? theme,
  bool hidden = false,
  Region region = kDefaultRegion,
  bool animate = false,
  FakeMoneyRepository? money,
  // Las pruebas de siempre recorren «Me deben»; la pestaña inicial tiene su prueba aparte.
  DebtKind? side = DebtKind.receivable,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: Routes.app,
    routes: [
      GoRoute(
        path: Routes.app,
        builder: (_, _) => const Scaffold(body: Text('INICIO')),
      ),
      GoRoute(
        path: Routes.debts,
        builder: (_, _) => DebtsScreen(side: side),
      ),
      GoRoute(path: Routes.debtPayments, builder: (_, _) => const DebtPaymentsScreen()),
      GoRoute(
        path: '${Routes.debts}/:id',
        builder: (_, state) => DebtDetailScreen(debtId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/app/transacciones/:id',
        builder: (_, state) => Scaffold(body: Text('MOVIMIENTO ${state.pathParameters['id']}')),
      ),
      GoRoute(
        path: Routes.plan,
        builder: (_, _) => const Scaffold(body: Text('PLANEAR')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      retry: (_, _) => null,
      overrides: [
        sessionControllerProvider.overrideWith(_Sessions.new),
        debtsRepositoryProvider.overrideWithValue(repo),
        moneyRepositoryProvider.overrideWithValue(money ?? FakeMoneyRepository()),
        homeRepositoryProvider.overrideWithValue(FakeHomeRepository()),
        clockProvider.overrideWithValue(() => DateTime(2026, 11, 23, 10)),
        initialHiddenAmountsProvider.overrideWithValue(hidden),
        initialRegionProvider.overrideWithValue(region),
        translationsProvider.overrideWithValue(_translations()),
        draftStoreProvider.overrideWithValue(MemoryDraftStore()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: theme ?? RindeTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: !animate),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(router.push(Routes.debts));
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Abre el detalle de una cuenta tocando su tarjeta (o su fila de saldada) por el nombre.
Future<void> _openDebt(WidgetTester tester, String person) => _tap(tester, find.text(person).first);

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(RindeTextField)).first,
  matching: find.byType(TextField),
);

Finder _money(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(RindeMoneyField)).first,
  matching: find.byType(TextField),
);

/// ¿El campo tiene el foco? (el del EditableText que lleva adentro).
bool _focused(WidgetTester tester, Finder field) => tester
    .widget<EditableText>(find.descendant(of: field, matching: find.byType(EditableText)))
    .focusNode
    .hasFocus;

void main() {
  setUp(() {
    repo = FakeDebtsRepository();
    repo.onList = () async => debtsOf([_qa, _laura, _mama, _juan]);
  });

  group('lista', () {
    testWidgets('las pestañas con su total y su cuenta, y la tarjeta de una cuenta de una vez', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text('Deudas'), findsOneWidget);
      expect(find.text('Quién te debe y a quién le debes.'), findsOneWidget);
      expect(find.text('Agregar'), findsOneWidget);
      expect(find.text('Me deben · 1'), findsOneWidget);
      expect(find.text('Debo · 1'), findsOneWidget);
      expect(find.text(_m(60000)), findsNWidgets(2), reason: 'el total de la pestaña y lo pendiente');
      expect(find.text(_m(200000)), findsOneWidget);
      // Laura (me debe, de una vez).
      expect(find.text('LG'), findsOneWidget);
      expect(find.text('Laura Gómez'), findsOneWidget);
      expect(find.text('Pagado ${_m(0)} de ${_m(60000)}'), findsOneWidget);
      // De una vez: solo la fecha, el monto ya está a la derecha.
      expect(find.text('Vence en 7 días'), findsOneWidget);
      // Compacta: una sola acción; la nota, editar y saldar están en el detalle.
      expect(find.text('Registrar abono'), findsOneWidget);
      expect(find.text('le presté para el bus'), findsNothing);
      expect(find.text('Ya me pagó todo'), findsNothing);
      expect(find.byTooltip('Editar la cuenta de Laura Gómez'), findsNothing);
      // El resumen del lado: con una sola deuda no repite la próxima cuota de su tarjeta; sí el historial.
      expect(find.text('Resumen'), findsOneWidget);
      expect(find.text('Próxima cuota'), findsNothing);
      expect(find.text('Laura Gómez · vence en 7 días'), findsNothing);
      expect(find.text('Historial de abonos'), findsOneWidget);
      // Las saldadas de este lado; el movimiento se ve en su detalle.
      expect(find.text('Saldadas'), findsOneWidget);
      expect(find.text('Mamá'), findsOneWidget);
      expect(find.text('Juan'), findsOneWidget);
      expect(find.text('Saldada'), findsNWidgets(2));
      expect(find.text('ver el movimiento'), findsNothing);
      // Nada del otro lado.
      expect(find.text('Prueba QA'), findsNothing);
      // Lo dibujado tiene su tamaño: el avatar de 44 y las dos pestañas, iguales y de al menos 64.
      expect(tester.getSize(find.byType(DebtAvatar).first), const Size(44, 44));
      final owed = tester.getSize(
        find.ancestor(of: find.text('Me deben · 1'), matching: find.byType(InkWell)).first,
      );
      final owe = tester.getSize(
        find.ancestor(of: find.text('Debo · 1'), matching: find.byType(InkWell)).first,
      );
      expect(owed.height, greaterThanOrEqualTo(64));
      expect(owed, owe);
    });

    testWidgets('«Debo»: la cuenta en cuotas con la próxima cuota, el avance y el último abono', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      expect(find.text('Prueba QA'), findsOneWidget);
      expect(find.text(_m(200000)), findsNWidgets(2));
      expect(find.text('Pagado ${_m(100000)} de ${_m(300000)} · 1 de 3 cuotas'), findsOneWidget);
      expect(find.text('Cuota 2: ${_m(100000)} · vence el 1 ene 2027'), findsOneWidget);
      expect(find.textContaining('Último abono'), findsNothing);
      expect(find.text('Ya pagué toda la deuda'), findsNothing);
      // Sin saldadas de este lado.
      expect(find.text('Saldadas'), findsNothing);
    });

    testWidgets('la línea de avance se ve: el relleno ocupa lo pagado y tiene alto', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      final line = find.byType(RindeLine);
      final parts = find.descendant(of: line, matching: find.byType(Container));
      final rail = tester.getSize(parts.at(0));
      final fill = tester.getSize(parts.at(1));
      // 100.000 de 300.000.
      expect(rail.height, greaterThan(0));
      expect(fill.height, rail.height);
      expect(fill.width, closeTo(rail.width / 3, 0.5));
    });

    testWidgets('la cuota vencida va en rojo CON texto («venció hace 3 días»)', (tester) async {
      repo.onList = () async => debtsOf([onceJson(id: 'v', person: 'Pedro', dueDate: '2026-11-20')]);
      await _pump(tester);
      final late = find.text('Venció hace 3 días');
      expect(late, findsOneWidget);
      final style = tester.widget<Text>(late).style!;
      expect(style.color, RindeTheme.light.extension<RindePalette>()!.negative);
      // Arriba, el resumen la cuenta y lleva a esa deuda.
      expect(find.text('1 deuda atrasada'), findsOneWidget);
      expect(find.text('Pedro · venció hace 3 días'), findsOneWidget);
      await _tap(tester, find.text('1 deuda atrasada'));
      expect(find.byType(DebtDetailScreen), findsOneWidget);
    });

    testWidgets('«ver el movimiento» lleva al movimiento; el aviso anterior no sigue al volver', (
      tester,
    ) async {
      repo.onPay = (_, _, _, _) async => throw const ApiException(
        code: 'ALREADY_SETTLED',
        status: 409,
        serverMessage: 'Esta cuenta ya está saldada',
      );
      final router = await _pump(tester);
      await _tap(tester, find.text('Registrar abono'));
      // Lo propuesto es todo lo que falta: el botón dice que la salda.
      await _tap(tester, find.text('Registrar y saldar'));
      expect(find.text('Esta cuenta ya está saldada'), findsOneWidget);
      // La saldada con «Ya me pagó todo» muestra su movimiento en el detalle.
      await _openDebt(tester, 'Mamá');
      await _tap(tester, find.text('Ver el movimiento'));
      expect(find.text('MOVIMIENTO m9'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(DebtDetailScreen), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.text('Laura Gómez'), findsOneWidget);
      expect(find.text('Esta cuenta ya está saldada'), findsNothing);
    });

    testWidgets('sin lado en la ruta abre en «Debo»; «Me deben» solo si es lo único pendiente', (
      tester,
    ) async {
      repo.onList = () async => debtsOf([_qa, _mama]);
      await _pump(tester, side: null);
      expect(find.text('Prueba QA'), findsOneWidget);
      expect(find.text('Mamá'), findsNothing);
      // Al agregar, la hoja nace en ese lado.
      await _tap(tester, find.text('Agregar'));
      expect(find.text('¿A quién le debes?'), findsOneWidget);

      // Con pendientes de los dos lados, primero lo que debes.
      repo.onList = () async => debtsOf([_qa, _laura]);
      await _pump(tester, side: null);
      expect(find.text('Prueba QA'), findsOneWidget);
      expect(find.text('Laura Gómez'), findsNothing);

      repo.onList = () async => debtsOf([_laura]);
      await _pump(tester, side: null);
      expect(find.text('Laura Gómez'), findsOneWidget);

      repo.onList = () async => debtsOf([]);
      await _pump(tester, side: null);
      expect(
        find.text('No le debes a nadie. Anota aquí lo que te prestan para no olvidarlo.'),
        findsOneWidget,
      );
    });

    testWidgets('sin lado en la ruta: saldar en el detalle y volver no cambia de pestaña', (tester) async {
      repo.onList = () async => debtsOf([_laura]);
      final router = await _pump(tester, side: null);
      await _openDebt(tester, 'Laura Gómez');
      // Mientras tanto aparece una deuda propia y Laura paga: «Me deben» ya no es lo único pendiente.
      repo.onList = () async => debtsOf([_qa, _mama]);
      await _tap(tester, find.text('Ya me pagó todo'));
      await _tap(tester, find.text('Ya me pagó todo').last);
      await _tap(tester, find.text('Volver a la deuda'));
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(DebtsScreen), findsOneWidget);
      expect(find.text('Prueba QA'), findsNothing, reason: 'sigue en «Me deben»');
      expect(find.text('Todo está saldado.'), findsOneWidget);
    });

    testWidgets('sin lado en la ruta: «Agregar» antes de que llegue la lista no fija la pestaña', (
      tester,
    ) async {
      final list = Completer<DebtsList>();
      repo.onList = () => list.future;
      await _pump(tester, side: null);
      await _tap(tester, find.text('Agregar'));
      await _tap(tester, find.byTooltip('Cerrar'));
      list.complete(debtsOf([_laura]));
      await tester.pumpAndSettle();
      expect(find.text('Laura Gómez'), findsOneWidget, reason: '«Me deben» es lo único pendiente');
    });

    testWidgets('vacío por lado: la invitación y «Agregar»; «Todo está saldado.» si solo hay saldadas', (
      tester,
    ) async {
      repo.onList = () async => debtsOf([_mama]);
      await _pump(tester);
      expect(find.text('Todo está saldado.'), findsOneWidget);
      await _tap(tester, find.text('Debo'));
      expect(
        find.text('No le debes a nadie. Anota aquí lo que te prestan para no olvidarlo.'),
        findsOneWidget,
      );
      expect(find.text('Agregar'), findsNWidgets(2), reason: 'el del encabezado y el del vacío');
      await _tap(tester, find.text('Agregar').last);
      expect(find.text('¿A quién le debes?'), findsOneWidget, reason: 'abre con el lado de la pestaña');

      repo.onList = () async => debtsOf([]);
      await _pump(tester);
      expect(find.text('Nadie te debe nada. Anota aquí cuando le prestes plata a alguien.'), findsOneWidget);
    });

    testWidgets('cargando: el esqueleto, sin cifras', (tester) async {
      repo.onList = () => Completer<DebtsList>().future;
      await _pump(tester);
      expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
      expect(find.textContaining('Me deben'), findsNothing);
    });

    testWidgets('error sin datos: el mensaje y «Reintentar», que vuelve a pedir', (tester) async {
      var fail = true;
      repo.onList = () async {
        if (fail) throw const ApiException(code: ApiCodes.network);
        return debtsOf([_laura]);
      };
      await _pump(tester);
      expect(find.text(ApiMessages.network), findsOneWidget);
      expect(find.text('Me deben · 1'), findsNothing);
      fail = false;
      await _tap(tester, find.text('Reintentar'));
      expect(find.text('Laura Gómez'), findsOneWidget);
    });

    testWidgets('datos viejos: si la recarga falla, sigue lo último con el aviso y «Reintentar»', (
      tester,
    ) async {
      await _pump(tester);
      repo.onList = () async => throw const ApiException(code: ApiCodes.network);
      final container = ProviderScope.containerOf(tester.element(find.byType(DebtsScreen)));
      container.invalidate(debtsProvider);
      await tester.pumpAndSettle();
      expect(find.text('Laura Gómez'), findsOneWidget);
      expect(find.text(ApiMessages.network), findsOneWidget);
      expect(find.text('Lo que ves puede estar desactualizado: es lo último que llegó.'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      // Lo que se ve ya no es verdad: nada que dependa de esos montos se puede tocar (lección de 5A).
      await tester.tap(find.text('Registrar abono'));
      await tester.pumpAndSettle();
      expect(find.byType(DebtPaymentSheet), findsNothing);
      // En el detalle tampoco: sin acciones ni «Borrar deuda» hasta recargar.
      await _openDebt(tester, 'Laura Gómez');
      expect(find.text('Lo que ves puede estar desactualizado: es lo último que llegó.'), findsOneWidget);
      expect(find.text('Abonar'), findsNothing);
      expect(find.text('Editar'), findsNothing);
      expect(find.text('Borrar deuda'), findsNothing);
      expect(find.text('Borrar abono'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Agregar'), findsOneWidget);
      repo.onList = () async => debtsOf([_laura]);
      await _tap(tester, find.text('Reintentar'));
      await _tap(tester, find.text('Registrar abono'));
      expect(find.byType(DebtPaymentSheet), findsOneWidget);
    });

    testWidgets(
      'al volver a entrar se pide otra vez, con la carga: no propone la cuota ya pagada en la web',
      (tester) async {
        // Antes: le debo 300.000 en 3 cuotas sin abonos; la app propondría la cuota 1.
        repo.onList = () async => debtsOf([
          debtJson(
            dueDate: '2026-12-01',
            paid: 0,
            paidInstallments: 0,
            nextInstallment: const {'number': 1, 'date': '2026-12-01', 'amount': 100000},
            payments: const [],
          ),
        ]);
        final router = await _pump(tester);
        router.pop();
        await tester.pumpAndSettle();
        // Desde la web se pagó la cuota 1: el servidor ya va en la 2.
        final next = Completer<DebtsList>();
        repo.onList = () => next.future;
        unawaited(router.push(Routes.debts));
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(repo.count('list'), 2);
        expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
        expect(find.textContaining('Debo'), findsNothing);
        next.complete(debtsOf([_qa]));
        await tester.pumpAndSettle();
        await _tap(tester, find.text('Debo · 1'));
        expect(find.text('Pagado ${_m(100000)} de ${_m(300000)} · 1 de 3 cuotas'), findsOneWidget);
        await _tap(tester, find.text('Registrar abono'));
        expect(find.textContaining('cuota 2 de 3'), findsOneWidget);
      },
    );

    testWidgets('sin pantalla anterior, atrás va a Planear (backPath de la web)', (tester) async {
      final router = await _pump(tester);
      router.go(Routes.debts);
      await tester.pumpAndSettle();
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('PLANEAR'), findsOneWidget);
    });

    testWidgets('montos ocultos: ni un dígito de los montos, y el lector oye «Monto oculto»', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, hidden: true);
      for (final digits in ['60.000', '200.000', '100.000', '50.000', '10.000']) {
        expect(find.textContaining(digits), findsNothing, reason: digits);
      }
      expect(find.text('Laura Gómez'), findsOneWidget);
      expect(find.textContaining('ence en 7 días'), findsWidgets, reason: 'las fechas siguen a la vista');
      expect(find.bySemanticsLabel(RegExp('Me deben · 1, Monto oculto')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Pagado Monto oculto de Monto oculto')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'\$ ••••••')),
        findsNothing,
        reason: 'el lector no lee la máscara',
      );
      await _tap(tester, find.text('Debo · 1'));
      expect(find.bySemanticsLabel(RegExp('Cuota 2: Monto oculto · vence el 1 ene 2027')), findsOneWidget);
      handle.dispose();
    });

    for (final (region, owed, owe, left) in [
      (
        const Region(country: 'US', currency: 'USD', language: 'en'),
        "I'm owed · 1",
        'I owe · 1',
        'Next installment',
      ),
      (
        const Region(country: 'BR', currency: 'BRL', language: 'pt'),
        'Me devem · 1',
        'Devo · 1',
        'Próxima parcela',
      ),
    ]) {
      testWidgets('en ${region.language} con ${region.currency}', (tester) async {
        await _pump(tester, region: region);
        expect(find.text(owed), findsOneWidget);
        expect(find.text(owe), findsOneWidget);
        // Con una sola deuda pendiente el resumen no repite su próxima cuota.
        expect(find.text(left), findsNothing);
        expect(find.text(formatFor(region).money(200000)), findsOneWidget);
        await _tap(tester, find.text(region.language == 'en' ? 'Add' : 'Adicionar'));
        expect(find.text(region.language == 'en' ? 'How much? (USD)' : 'Quanto? (BRL)'), findsOneWidget);
      });

      testWidgets('montos ocultos en ${region.currency}: la máscara de su moneda', (tester) async {
        final f = formatFor(region);
        await _pump(tester, hidden: true, region: region);
        expect(find.textContaining('${f.prefix}••••••${f.suffix}'), findsWidgets);
        expect(find.textContaining(f.money(200000)), findsNothing);
      });
    }

    testWidgets('en inglés, «· due Jan 1 2027» con el mes en mayúscula (salía «due jan» en el emulador)', (
      tester,
    ) async {
      await _pump(
        tester,
        region: const Region(country: 'US', currency: 'USD', language: 'en'),
      );
      await _tap(tester, find.text('I owe · 1'));
      final card = find.byType(DebtCard);
      expect(
        find.descendant(of: card, matching: find.textContaining('· due Jan 1 2027', findRichText: true)),
        findsOneWidget,
      );
      expect(find.textContaining('due jan', findRichText: true), findsNothing);
    });
  });

  group('detalle e historial', () {
    testWidgets('el detalle: lo que falta, el % pagado, la próxima cuota, los datos, acciones y abonos', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _openDebt(tester, 'Prueba QA');
      expect(find.byType(DebtDetailScreen), findsOneWidget);
      expect(find.text('TE FALTA PAGAR'), findsOneWidget);
      expect(find.text(_m(200000)), findsOneWidget);
      expect(find.text('33 % pagado'), findsOneWidget);
      expect(find.text('Cuota 2: ${_m(100000)} · vence el 1 ene 2027'), findsOneWidget);
      for (final action in ['Abonar', 'Editar', 'Ya pagué toda la deuda']) {
        expect(find.text(action), findsOneWidget, reason: action);
      }
      expect(find.text('Monto original'), findsOneWidget);
      expect(find.text(_m(300000)), findsOneWidget);
      expect(find.text('1 de 3 · cada mes'), findsOneWidget);
      expect(find.text('Abonos'), findsOneWidget);
      expect(find.text('Borrar abono'), findsOneWidget);
      expect(find.text('Borrar deuda'), findsOneWidget);
      // «Abonar» desde el detalle vuelve a la deuda, no a la lista.
      await _tap(tester, find.text('Abonar'));
      await _tap(tester, find.textContaining('Registrar abono de'));
      expect(find.text('Volver a la deuda'), findsOneWidget);
    });

    testWidgets('una saldada se ve en solo lectura: su fecha, el movimiento y sus abonos sin borrar', (
      tester,
    ) async {
      repo.onList = () async => debtsOf([
        onceJson(
          id: 'd5',
          person: 'Sofía',
          amount: 50000,
          paid: 50000,
          settledAt: '2026-11-20T10:00:00Z',
          payments: const [
            {'id': 'p1', 'amount': 50000, 'date': '2026-11-20', 'transactionId': 'm5'},
          ],
        ),
      ]);
      await _pump(tester);
      await _openDebt(tester, 'Sofía');
      expect(find.text('SALDADA'), findsOneWidget);
      expect(find.text('Saldada el 20 nov'), findsOneWidget);
      expect(find.text('100 % pagado'), findsOneWidget);
      expect(find.text('Abonar'), findsNothing);
      expect(find.text('Editar'), findsNothing);
      expect(find.text('Borrar abono'), findsNothing);
      expect(find.text('Borrar deuda'), findsNothing, reason: 'saldada: solo lectura');
      expect(find.text('Esta deuda está saldada: sus abonos ya no se pueden borrar.'), findsOneWidget);
      await _tap(tester, find.text('Ver el movimiento'));
      expect(find.text('MOVIMIENTO m5'), findsOneWidget);
    });

    testWidgets('saldada con «Ya me pagó todo» sin abonos: 100 %, línea llena y sin «Pagado 0»', (
      tester,
    ) async {
      repo.onList = () async => debtsOf([
        onceJson(id: 'd8', person: 'Tío', amount: 60000, paid: 0, settledAt: '2026-11-20T10:00:00Z'),
      ]);
      await _pump(tester);
      await _openDebt(tester, 'Tío');
      expect(find.text('100 % pagado'), findsOneWidget);
      expect(tester.widget<RindeLine>(find.byType(RindeLine)).value, 1);
      expect(find.textContaining(_m(0)), findsOneWidget, reason: 'solo en «Abonado», no en el avance');
    });

    testWidgets(
      'abrir el detalle pide la lista otra vez: sin «Abonar» mientras llega y la lista de atrás no se vacía',
      (tester) async {
        await _pump(tester);
        await _tap(tester, find.text('Debo · 1'));
        final lists = repo.calls.where((c) => c == 'list').length;
        final next = Completer<DebtsList>();
        repo.onList = () => next.future;
        await tester.tap(find.text('Prueba QA').first);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(repo.calls.where((c) => c == 'list').length, lists + 1);
        expect(find.byType(DebtDetailScreen), findsOneWidget);
        expect(find.text('Abonar'), findsNothing, reason: 'no se abona sobre la copia de antes');
        expect(
          find.byType(DebtCard, skipOffstage: false),
          findsWidgets,
          reason: 'la lista de atrás no pasa al esqueleto',
        );
        next.complete(debtsOf([_qa]));
        await tester.pumpAndSettle();
        expect(find.text('Abonar'), findsOneWidget);
      },
    );

    testWidgets('una deuda que ya no existe: lo dice y vuelve a Deudas', (tester) async {
      final router = await _pump(tester);
      unawaited(router.push(Routes.debt('no-existe')));
      await tester.pumpAndSettle();
      expect(find.text('Esta deuda ya no existe.'), findsOneWidget);
      await _tap(tester, find.text('Volver a Deudas'));
      expect(find.byType(DebtsScreen), findsOneWidget);
    });

    testWidgets('historial: todos los abonos, del más reciente; filtra recibidos y pagados; abre la deuda', (
      tester,
    ) async {
      repo.onList = () async => debtsOf([
        _qa,
        onceJson(
          id: 'd6',
          person: 'Laura Gómez',
          paid: 20000,
          payments: const [
            {'id': 'p2', 'amount': 20000, 'date': '2026-11-21'},
          ],
        ),
      ]);
      await _pump(tester);
      await _tap(tester, find.text('Historial de abonos'));
      expect(find.byType(DebtPaymentsScreen), findsOneWidget);
      expect(find.text('Recibiste ${_m(20000)} · Pagaste ${_m(100000)}'), findsOneWidget);
      expect(find.text('Pagado · 23 nov'), findsOneWidget);
      expect(find.text('Recibido · 21 nov'), findsOneWidget);
      expect(find.text('−${_m(100000)}'), findsOneWidget, reason: 'con signo, no solo color');
      expect(find.text('+${_m(20000)}'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Prueba QA')).dy,
        lessThan(tester.getTopLeft(find.text('Laura Gómez')).dy),
        reason: 'el 23 antes que el 21',
      );
      await _tap(tester, find.text('Recibidos'));
      expect(find.text('Recibiste ${_m(20000)}'), findsOneWidget);
      expect(find.text('Prueba QA'), findsNothing);
      await _tap(tester, find.text('Pagados'));
      expect(find.text('Pagaste ${_m(100000)}'), findsOneWidget);
      await _tap(tester, find.text('Prueba QA'));
      expect(find.byType(DebtDetailScreen), findsOneWidget);
    });

    testWidgets('historial vacío: lo dice', (tester) async {
      repo.onList = () async => debtsOf([onceJson(id: 'd7', person: 'Ana')]);
      final router = await _pump(tester);
      expect(find.text('Historial de abonos'), findsNothing, reason: 'sin abonos no se ofrece');
      unawaited(router.push(Routes.debtPayments));
      await tester.pumpAndSettle();
      expect(find.text('Aún no hay abonos. Cuando registres uno, lo verás aquí.'), findsOneWidget);
    });
  });

  group('nueva cuenta', () {
    testWidgets('tocar el fondo: vacía se cierra; con el nombre escrito pregunta «¿Salir sin guardar?»', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byType(DebtSheet), findsNothing);

      await _tap(tester, find.text('Agregar'));
      await tester.enterText(_field('¿Quién te debe?'), 'Ana');
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      await _tap(tester, find.text('Seguir editando'));
      expect(find.byType(DebtSheet), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
    });

    testWidgets(
      'dos pasos; abre del lado de la pestaña; préstamo vacío; POST sin reminder; salta de pestaña',
      (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester);
        await _tap(tester, find.text('Agregar'));
        expect(find.text('Nueva deuda'), findsOneWidget);
        expect(find.bySemanticsLabel('Paso 1 de 2 · Quién y cuánto'), findsOneWidget);
        expect(find.text('PASO 1 DE 2 · QUIÉN Y CUÁNTO'), findsOneWidget);
        expect(find.text('¿Quién te debe?'), findsOneWidget);
        expect(find.text('¿Cuánto? (COP)'), findsOneWidget);
        expect(find.text('¿Cuándo le prestaste?'), findsOneWidget);
        expect(find.text('23 nov'), findsNothing, reason: 'la fecha del préstamo empieza vacía');
        expect(find.text('¿Tú debes o te deben?'), findsOneWidget);
        expect(find.text('Lo que vas a pagar en total. Si es un crédito, con intereses.'), findsNothing);
        // Las dos barritas del avance se ven (con alto).
        for (final i in [0, 1]) {
          expect(tester.getSize(find.byKey(ValueKey('paso-$i'))).height, 4);
          expect(tester.getSize(find.byKey(ValueKey('paso-$i'))).width, greaterThan(0));
        }
        // El lado se elige al crear: «Debo».
        await _tap(tester, find.descendant(of: find.byType(DebtSheet), matching: find.text('Yo debo')));
        expect(find.text('¿A quién le debes?'), findsOneWidget);
        expect(find.text('Lo que vas a pagar en total. Si es un crédito, con intereses.'), findsOneWidget);
        await tester.enterText(_field('¿A quién le debes?'), '  Tío Jorge ');
        await tester.enterText(_money('¿Cuánto? (COP)'), '120000');
        await tester.enterText(_field('Nota (opcional)'), 'el almuerzo');
        await _tap(tester, find.text('Siguiente'));
        expect(find.text('PASO 2 DE 2 · CÓMO SE PAGA'), findsOneWidget);
        expect(find.text('¿Para cuándo? (opcional)'), findsOneWidget);
        expect(find.text('Se guardará en «Debo».'), findsOneWidget);
        expect(
          find.text('Esto no cambia lo que tienes en Mi plata hasta que registres un abono.'),
          findsOneWidget,
        );
        repo.created = (
          Debt.fromJson(
            onceJson(id: 'n1', kind: 'payable', person: 'Tío Jorge', amount: 120000, dueDate: null),
          ),
          null,
        );
        await _tap(tester, find.text('Guardar deuda'));
        expect(repo.bodies.single, {
          'kind': 'payable',
          'person': 'Tío Jorge',
          'amount': 120000,
          'loanDate': null,
          'dueDate': null,
          'installments': null,
          'frequency': null,
          'note': 'el almuerzo',
        });
        expect(find.byType(DebtSheet), findsNothing);
        // Nivel 1 del Punto 9: lo que confirmó el servidor, sin aviso en la pantalla de abajo.
        expect(find.text('Deuda guardada'), findsOneWidget);
        expect(find.text('Le debes a Tío Jorge'), findsOneWidget);
        expect(find.text('Total'), findsOneWidget);
        expect(find.text(_m(120000)), findsOneWidget);
        expect(find.text('Fecha límite'), findsNothing, reason: 'sin fecha');
        expect(
          find.text('Esto no cambia lo que tienes en Mi plata hasta que registres un abono.'),
          findsOneWidget,
        );
        expect(find.text('Ver el movimiento'), findsNothing, reason: 'crear no anota un movimiento');
        await _tap(tester, find.text('Volver a Deudas'));
        expect(find.byType(DebtDoneView), findsNothing);
        expect(find.byType(RindeBanner), findsNothing);
        // La pestaña salta al lado de la cuenta nueva (Debts.jsx:326-330).
        expect(find.text('Prueba QA'), findsOneWidget);
        handle.dispose();
      },
    );

    testWidgets('«Siguiente» revisa solo el paso 1: los mensajes de la web y el foco en el primero', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await _tap(tester, find.text('Siguiente'));
      expect(find.text('Escribe el nombre'), findsOneWidget);
      expect(find.text('Ingresa un monto'), findsOneWidget);
      expect(find.text('PASO 1 DE 2 · QUIÉN Y CUÁNTO'), findsOneWidget);
      expect(_focused(tester, _field('¿Quién te debe?')), isTrue);
      expect(repo.bodies, isEmpty);
    });

    testWidgets('en cuotas: de 2 a 360, la primera cuota y la vista previa', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await tester.enterText(_field('¿Quién te debe?'), 'Laura');
      await tester.enterText(_money('¿Cuánto? (COP)'), '90000');
      await _tap(tester, find.text('Siguiente'));
      await _tap(tester, find.text('En cuotas'));
      expect(find.text('¿Cuántas cuotas?'), findsOneWidget);
      expect(find.text('Cada mes'), findsOneWidget);
      // Al crear empieza vacío, con el ejemplo y el rango.
      final cuotas = tester.widget<TextField>(_field('¿Cuántas cuotas?'));
      expect(cuotas.controller!.text, isEmpty);
      expect(cuotas.decoration!.hintText, 'Ej.: 12');
      expect(cuotas.decoration!.helperText, 'De 2 a 360 cuotas');
      await tester.enterText(_field('¿Cuántas cuotas?'), '1');
      await _tap(tester, find.text('Guardar deuda'));
      expect(tester.widget<TextField>(_field('¿Cuántas cuotas?')).decoration!.errorText, 'De 2 a 360 cuotas');
      expect(find.text('Elige la fecha de la primera cuota'), findsOneWidget);
      expect(repo.bodies, isEmpty);

      // Nada se recorta en silencio: «1200» queda escrito y sale el error.
      await tester.enterText(_field('¿Cuántas cuotas?'), '1200');
      await _tap(tester, find.text('Guardar deuda'));
      expect(tester.widget<TextField>(_field('¿Cuántas cuotas?')).controller!.text, '1200');
      expect(tester.widget<TextField>(_field('¿Cuántas cuotas?')).decoration!.errorText, 'De 2 a 360 cuotas');
      expect(repo.bodies, isEmpty);
    });

    testWidgets('crédito en curso: primera cuota pasada sin fecha del préstamo, con la ayuda', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await _tap(tester, find.descendant(of: find.byType(DebtSheet), matching: find.text('Yo debo')));
      await tester.enterText(_field('¿A quién le debes?'), 'Banco');
      await tester.enterText(_money('¿Cuánto? (COP)'), '3000000');
      await _tap(tester, find.text('Siguiente'));
      await _tap(tester, find.text('En cuotas'));
      const help =
          '¿Ya vas pagando? Escribe lo que te falta, las cuotas que te quedan y la fecha de tu próxima cuota.';
      expect(find.text(help), findsNothing);
      await tester.enterText(_field('¿Cuántas cuotas?'), '30');
      // El calendario abre en hoy (23 nov): se elige el 1 del mes, que ya pasó.
      await _tap(tester, find.text('—'));
      await _tap(tester, find.text('1'));
      await _tap(tester, find.text('OK'));
      expect(find.text(help), findsOneWidget);
      await _tap(tester, find.text('Guardar deuda'));
      expect(repo.bodies.single['dueDate'], '2026-11-01');
      expect(repo.bodies.single['loanDate'], isNull);
    });

    testWidgets('primera cuota antes del préstamo: el error dice la fecha y dónde cambiarla', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await tester.enterText(_field('¿Quién te debe?'), 'Laura');
      await tester.enterText(_money('¿Cuánto? (COP)'), '90000');
      await _tap(tester, find.text('—'));
      await _tap(tester, find.text('20'));
      await _tap(tester, find.text('OK'));
      await _tap(tester, find.text('Siguiente'));
      await _tap(tester, find.text('—'));
      await _tap(tester, find.text('10'));
      await _tap(tester, find.text('OK'));
      await _tap(tester, find.text('Guardar deuda'));
      expect(
        find.text('Es antes de la fecha del préstamo (20 nov). Cámbiala en el paso 1 con Atrás.'),
        findsOneWidget,
      );
      expect(repo.bodies, isEmpty);
    });

    testWidgets('en el paso 2 el atrás del sistema vuelve al paso 1; en el 1 cierra la hoja', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await tester.enterText(_field('¿Quién te debe?'), 'Laura');
      await tester.enterText(_money('¿Cuánto? (COP)'), '90000');
      await _tap(tester, find.text('Siguiente'));
      expect(find.text('PASO 2 DE 2 · CÓMO SE PAGA'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('PASO 1 DE 2 · QUIÉN Y CUÁNTO'), findsOneWidget);
      expect(tester.widget<TextField>(_field('¿Quién te debe?')).controller!.text, 'Laura');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // Con lo escrito, primero pregunta.
      await _tap(tester, find.text('Salir'));
      expect(find.byType(DebtSheet), findsNothing);
      expect(find.byType(DebtsScreen), findsOneWidget);
    });

    testWidgets('en el paso 2, «Cerrar» cierra la hoja (no vuelve al paso 1)', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await tester.enterText(_field('¿Quién te debe?'), 'Laura');
      await tester.enterText(_money('¿Cuánto? (COP)'), '90000');
      await _tap(tester, find.text('Siguiente'));
      expect(find.text('PASO 2 DE 2 · CÓMO SE PAGA'), findsOneWidget);
      await _tap(tester, find.byTooltip('Cerrar'));
      // Pregunta «¿Salir sin guardar?» y no vuelve al paso 1.
      expect(find.text('PASO 2 DE 2 · CÓMO SE PAGA'), findsOneWidget);
      await _tap(tester, find.text('Salir'));
      expect(find.byType(DebtSheet), findsNothing);
    });

    // El servidor dice si quitó ESE pago fijo; con una respuesta ilegible, la nota de Mi plata sale de lo
    // enviado (en cuotas) y no se anuncia el pago fijo quitado.
    for (final answer in const ['lo quitó', 'no lo quitó', 'respuesta ilegible']) {
      testWidgets('«Cuota» en Pagos fijos: pregunta si es la misma y, marcada, manda replacesCommitmentId '
          '($answer)', (tester) async {
        final money = FakeMoneyRepository()
          ..onProfile = () async => const MoneyProfile(
            welcomeDone: true,
            commitments: [
              Commitment(id: 'c1', name: 'Arriendo', amount: 900000, dayOfMonth: 5),
              Commitment(id: 'c7', name: 'CUOTA moto', amount: 250000, dayOfMonth: 12),
            ],
          );
        await _pump(tester, money: money);
        await _tap(tester, find.text('Agregar'));
        await _tap(tester, find.descendant(of: find.byType(DebtSheet), matching: find.text('Yo debo')));
        await tester.enterText(_field('¿A quién le debes?'), 'Banco');
        await tester.enterText(_money('¿Cuánto? (COP)'), '3000000');
        await _tap(tester, find.text('Siguiente'));
        // De una vez no pregunta.
        expect(find.text('¿Es la misma cuota que tienes en Pagos fijos?'), findsNothing);
        await _tap(tester, find.text('En cuotas'));
        expect(find.text('Cada 15 días'), findsOneWidget);
        expect(find.text('¿Es la misma cuota que tienes en Pagos fijos?'), findsOneWidget);
        final label =
            'Sí, quitar "CUOTA moto · ${formatFor(kDefaultRegion).money(250000)}" de Pagos fijos para no contarla dos veces';
        expect(find.text(label), findsOneWidget);
        await tester.enterText(_field('¿Cuántas cuotas?'), '12');
        await _tap(tester, find.text('—'));
        await _tap(tester, find.text('OK'));
        await _tap(tester, find.text(label));
        repo.created = answer == 'respuesta ilegible'
            ? null
            : (
                Debt.fromJson(
                  debtJson(
                    id: 'n2',
                    person: 'Banco',
                    amount: 3000000,
                    installments: 12,
                    paid: 0,
                    paidInstallments: 0,
                    payments: const [],
                    // Un crédito en curso: el servidor da la cuota 1 aunque ya haya pasado.
                    nextInstallment: const {'number': 1, 'date': '2026-11-01', 'amount': 250000},
                  ),
                ),
                answer == 'lo quitó' ? 'c7' : null,
              );
        await _tap(tester, find.text('Guardar deuda'));
        expect(repo.bodies.single['replacesCommitmentId'], 'c7');
        expect(repo.bodies.single['kind'], 'payable');
        expect(find.text('Deuda guardada'), findsOneWidget);
        final rows = answer == 'respuesta ilegible' ? findsNothing : findsOneWidget;
        expect(find.text('Cuotas · Cada mes'), rows);
        expect(find.text('12'), rows);
        expect(find.text('Próxima cuota · Venció hace 22 días'), rows);
        expect(find.text(_m(250000)), rows);
        expect(
          find.text('Quitamos «CUOTA moto» de tus pagos fijos para no contarlo dos veces.'),
          answer == 'lo quitó' ? findsOneWidget : findsNothing,
        );
        expect(
          find.text(
            'Mi plata aparta las cuotas que vencen antes de tu próximo ingreso. Tu saldo baja cuando registras un abono.',
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('sin marcar la casilla no manda replacesCommitmentId', (tester) async {
      final money = FakeMoneyRepository()
        ..onProfile = () async => const MoneyProfile(
          welcomeDone: true,
          commitments: [Commitment(id: 'c7', name: 'Cuota carro', amount: 250000, dayOfMonth: 12)],
        );
      await _pump(tester, money: money);
      await _tap(tester, find.text('Agregar'));
      await _tap(tester, find.descendant(of: find.byType(DebtSheet), matching: find.text('Yo debo')));
      await tester.enterText(_field('¿A quién le debes?'), 'Banco');
      await tester.enterText(_money('¿Cuánto? (COP)'), '3000000');
      await _tap(tester, find.text('Siguiente'));
      await _tap(tester, find.text('En cuotas'));
      await tester.enterText(_field('¿Cuántas cuotas?'), '12');
      await _tap(tester, find.text('—'));
      await _tap(tester, find.text('OK'));
      await _tap(tester, find.text('Guardar deuda'));
      expect(repo.bodies.single.containsKey('replacesCommitmentId'), isFalse);
    });

    testWidgets('un 422 vuelve al paso de su primer campo con error y le pone el foco', (tester) async {
      repo.onCreate = (_) async => throw const ApiException(
        code: ApiCodes.validation,
        status: 422,
        serverMessage: 'Datos inválidos',
        fields: {'person': 'Debe tener entre 1 y 60 caracteres'},
      );
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await tester.enterText(_field('¿Quién te debe?'), 'Laura');
      await tester.enterText(_money('¿Cuánto? (COP)'), '1000');
      await _tap(tester, find.text('Siguiente'));
      await _tap(tester, find.text('Guardar deuda'));
      expect(find.text('PASO 1 DE 2 · QUIÉN Y CUÁNTO'), findsOneWidget);
      expect(find.text('Debe tener entre 1 y 60 caracteres'), findsOneWidget);
      expect(_focused(tester, _field('¿Quién te debe?')), isTrue);
    });

    testWidgets('un 422 de un campo sin lugar en la hoja (kind) sale en el aviso general', (tester) async {
      repo.onCreate = (_) async => throw const ApiException(
        code: ApiCodes.validation,
        status: 422,
        serverMessage: 'Datos inválidos',
        fields: {'kind': 'Debe ser: receivable, payable'},
      );
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await tester.enterText(_field('¿Quién te debe?'), 'Laura');
      await tester.enterText(_money('¿Cuánto? (COP)'), '1000');
      await _tap(tester, find.text('Siguiente'));
      await _tap(tester, find.text('Guardar deuda'));
      expect(find.byType(DebtSheet), findsOneWidget);
      expect(find.text('Debe ser: receivable, payable'), findsOneWidget);
    });

    testWidgets('en duda sin confirmar: la hoja se cierra y queda el aviso para revisar', (tester) async {
      repo.onCreate = (_) async => throw const ApiException(
        code: ApiCodes.unconfirmed,
        serverMessage: 'No pudimos confirmar si se guardó. Revisa antes de intentarlo otra vez.',
      );
      await _pump(tester);
      await _tap(tester, find.text('Agregar'));
      await tester.enterText(_field('¿Quién te debe?'), 'Laura');
      await tester.enterText(_money('¿Cuánto? (COP)'), '1000');
      await _tap(tester, find.text('Siguiente'));
      await _tap(tester, find.text('Guardar deuda'));
      expect(find.byType(DebtSheet), findsNothing);
      expect(
        find.text('No pudimos confirmar si se guardó. Revisa antes de intentarlo otra vez.'),
        findsOneWidget,
      );
      // Se borra con la siguiente acción.
      await _tap(tester, find.text('Agregar'));
      expect(
        find.text('No pudimos confirmar si se guardó. Revisa antes de intentarlo otra vez.'),
        findsNothing,
      );
    });
  });

  group('editar', () {
    testWidgets('TRAMPA: con cuotas se precarga y se manda firstDueDate, nunca el dueDate leído', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _openDebt(tester, 'Prueba QA');
      await _tap(tester, find.text('Editar'));
      expect(find.text('Editar deuda'), findsOneWidget);
      expect(find.text('¿Tú debes o te deben?'), findsNothing, reason: 'el lado no se cambia al editar');
      await _tap(tester, find.text('Siguiente'));
      expect(find.text('1 dic'), findsOneWidget, reason: 'la primera cuota, no la próxima (1 ene)');
      expect(find.text('3 cuotas de ${_m(100000)} · la última el 1 feb 2027'), findsOneWidget);
      await _tap(tester, find.text('Guardar cambios'));
      final body = repo.bodies.single;
      expect(repo.calls, contains('update ${_qa['id']}'));
      expect(body['dueDate'], '2026-12-01');
      expect(body.containsKey('kind'), isFalse);
      expect(body.containsKey('reminder'), isFalse);
      expect((body['amount'], body['installments'], body['frequency']), (300000, 3, 'monthly'));
    });

    testWidgets('B4: el monto no puede quedar igual o por debajo de lo abonado', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _openDebt(tester, 'Prueba QA');
      await _tap(tester, find.text('Editar'));
      await tester.enterText(_money('¿Cuánto? (COP)'), '100000');
      await _tap(tester, find.text('Siguiente'));
      expect(find.text('Tiene que ser mayor que lo que ya se abonó (${_m(100000)})'), findsOneWidget);
      expect(repo.bodies, isEmpty);
    });

    testWidgets('409 (ya saldada): la hoja se cierra, la lista recarga y sale el mensaje del servidor', (
      tester,
    ) async {
      repo.onUpdate = (_, _) async => throw const ApiException(
        code: 'ALREADY_SETTLED',
        status: 409,
        serverMessage: 'Esta cuenta ya está saldada',
      );
      await _pump(tester);
      await _openDebt(tester, 'Laura Gómez');
      await _tap(tester, find.text('Editar'));
      await _tap(tester, find.text('Siguiente'));
      await _tap(tester, find.text('Guardar cambios'));
      expect(find.byType(DebtSheet), findsNothing);
      expect(
        tester.widget<RindeBanner>(find.widgetWithText(RindeBanner, 'Esta cuenta ya está saldada')).tone,
        RindeBannerTone.error,
      );
    });

    testWidgets(
      'guardar cambios: arriba queda «Cambios guardados.» en violeta y se borra al abrir otra hoja',
      (tester) async {
        await _pump(tester);
        await _openDebt(tester, 'Laura Gómez');
        await _tap(tester, find.text('Editar'));
        await _tap(tester, find.text('Siguiente'));
        await _tap(tester, find.text('Guardar cambios'));
        expect(repo.calls, contains('update d2'));
        expect(find.byType(DebtSheet), findsNothing);
        final banner = find.widgetWithText(RindeBanner, 'Cambios guardados.');
        expect(tester.widget<RindeBanner>(banner).tone, RindeBannerTone.confirm);
        expect(
          tester.getTopLeft(banner).dy,
          lessThan(tester.getTopLeft(find.text('TE FALTA RECIBIR')).dy),
          reason: 'arriba del detalle',
        );
        await _tap(tester, find.text('Abonar'));
        expect(find.text('Cambios guardados.'), findsNothing);
      },
    );

    testWidgets('«Abonos» en el detalle: borrar uno con confirmación en línea; queda la cuenta como quedó', (
      tester,
    ) async {
      repo.onDeletePayment = (_, _) async {
        final updated = debtJson(paid: 0, payments: const []);
        repo.onList = () async => debtsOf([updated, _laura]);
        return debtOf(updated);
      };
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _openDebt(tester, 'Prueba QA');
      expect(find.text('Abonos'), findsOneWidget);
      expect(find.text('23 nov'), findsWidgets);
      await _tap(tester, find.text('Borrar abono'));
      expect(
        find.text('¿Borrar el abono de ${_m(100000)}? También se borra el movimiento que se anotó con él.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Sí, borrar'));
      expect(repo.calls, contains('deletePayment ${_qa['id']} b4ed7bf7-78f4-4264-87b0-e92d109905f8'));
      expect(find.byType(DebtDetailScreen), findsOneWidget);
      expect(find.text('Abono borrado.'), findsOneWidget);
      expect(find.text('Aún no hay abonos.'), findsOneWidget);
    });

    testWidgets('borrar un abono sin respuesta: el error queda arriba aunque el detalle recargue', (
      tester,
    ) async {
      repo.onDeletePayment = (_, _) async => throw const ApiException(code: ApiCodes.timeout);
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _openDebt(tester, 'Prueba QA');
      await _tap(tester, find.text('Borrar abono'));
      await _tap(tester, find.text('Sí, borrar'));
      expect(find.byType(DebtDetailScreen), findsOneWidget);
      expect(find.text('Abono borrado.'), findsNothing);
      expect(
        find.descendant(of: find.byType(RindeBanner), matching: find.byType(Text)),
        findsWidgets,
        reason: 'el aviso de error no se pierde',
      );
      expect(find.text('Borrar abono'), findsOneWidget, reason: 'el abono sigue');
    });

    testWidgets('borrar un abono de una cuenta ya saldada (404): se cierra con el mensaje, no «borrado»', (
      tester,
    ) async {
      repo.onDeletePayment = (_, _) async =>
          throw const ApiException(code: 'NOT_FOUND', status: 404, serverMessage: 'Abono no encontrado');
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _openDebt(tester, 'Prueba QA');
      await _tap(tester, find.text('Borrar abono'));
      await _tap(tester, find.text('Sí, borrar'));
      expect(find.text('Abono no encontrado'), findsOneWidget);
      expect(find.text('Abono borrado.'), findsNothing);
    });

    testWidgets('«Borrar cuenta»: confirmación en línea con el texto de la web y DELETE', (tester) async {
      await _pump(tester);
      await _openDebt(tester, 'Laura Gómez');
      await _tap(tester, find.text('Borrar deuda'));
      expect(
        find.text(
          '¿Borrar la deuda de Laura Gómez? Se borra la deuda y sus abonos. Los movimientos que ya anotaste se conservan. No se puede deshacer.',
        ),
        findsOneWidget,
      );
      await _tap(tester, find.text('Cancelar'));
      expect(repo.calls.where((c) => c.startsWith('delete ')), isEmpty);
      await _tap(tester, find.text('Borrar deuda'));
      await _tap(tester, find.text('Sí, borrar'));
      expect(repo.calls, contains('delete d2'));
      // Vuelve a la lista con el aviso breve.
      expect(find.byType(DebtDetailScreen), findsNothing);
      expect(find.byType(DebtsScreen), findsOneWidget);
      expect(find.text('Deuda de Laura Gómez borrada.'), findsOneWidget);
    });

    testWidgets('borrar la cuenta y volver con atrás antes de que responda: sigue en Deudas', (tester) async {
      final del = Completer<void>();
      repo.onDelete = (_) => del.future;
      await _pump(tester, animate: true);
      await _openDebt(tester, 'Laura Gómez');
      await _tap(tester, find.text('Borrar deuda'));
      await tester.tap(find.text('Sí, borrar'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      del.complete();
      await tester.pumpAndSettle();
      expect(find.byType(DebtsScreen), findsOneWidget);
      expect(find.text('INICIO'), findsNothing);
    });
  });

  group('abono y saldar', () {
    testWidgets('el abono propone la próxima cuota, «Todo lo que falta» y la casilla marcada', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _tap(tester, find.text('Registrar abono'));
      expect(find.byType(DebtPaymentSheet), findsOneWidget);
      expect(find.text('Le debes a Prueba QA ${_m(200000)} · cuota 2 de 3.'), findsOneWidget);
      expect(find.text('¿Cuánto pagaste?'), findsOneWidget);
      expect(tester.widget<TextField>(_money('¿Cuánto pagaste?')).controller!.text, '100.000');
      expect(find.text('¿Cuándo?'), findsOneWidget);
      expect(find.text('23 nov'), findsOneWidget, reason: 'hoy por defecto');
      expect(find.text('Anotar el gasto en Movimientos'), findsOneWidget);
      expect(find.textContaining('Si ya lo anotaste, desmárcala para no duplicarlo.'), findsOneWidget);
      expect(find.text('Registrar abono de ${_m(100000)}'), findsOneWidget);
      expect(find.textContaining('queda saldada'), findsNothing, reason: 'una cuota no la salda');
      await _tap(tester, find.text('Todo lo que falta (${_m(200000)})'));
      expect(tester.widget<TextField>(_money('¿Cuánto pagaste?')).controller!.text, '200.000');
      // Con todo lo que falta, avisa ANTES que la salda y que sus abonos ya no se podrán borrar.
      expect(
        find.text('Con este abono la deuda queda saldada. Después no podrás borrar sus abonos.'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Registrar y saldar'));
      expect(repo.bodies.single, {'amount': 200000, 'date': '2026-11-23', 'createTransaction': true});
      expect(find.byType(DebtPaymentSheet), findsNothing);
    });

    testWidgets('abono que la salda: «Deuda saldada», el saldo y «Ver el movimiento» vuelve a Deudas', (
      tester,
    ) async {
      final router = await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _tap(tester, find.text('Registrar abono'));
      await _tap(tester, find.text('Todo lo que falta (${_m(200000)})'));
      repo.paid = (
        Debt.fromJson(debtJson(paid: 300000, paidInstallments: 3, settledAt: '2026-11-23T10:00:00Z')),
        'm1',
      );
      await _tap(tester, find.text('Registrar y saldar'));
      expect(find.text('Deuda saldada'), findsOneWidget);
      expect(find.text('Abono a Prueba QA · ${_m(200000)}'), findsOneWidget);
      expect(find.text('Tu saldo ahora'), findsOneWidget);
      expect(find.text('Te falta pagar'), findsNothing, reason: 'saldada: ni lo que falta ni la próxima');
      expect(find.textContaining('Próxima cuota'), findsNothing);
      await _tap(tester, find.text('Ver el movimiento'));
      expect(find.text('MOVIMIENTO m1'), findsOneWidget);
      router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(DebtsScreen), findsOneWidget);
      expect(find.byType(DebtDoneView), findsNothing);
    });

    testWidgets('no pasa de lo pendiente; sin la casilla no anota el movimiento', (tester) async {
      await _pump(tester);
      await _tap(tester, find.text('Registrar abono'));
      expect(find.text('Laura Gómez te debe ${_m(60000)}.'), findsOneWidget);
      expect(find.textContaining('Todo lo que falta'), findsNothing, reason: 'ya propone todo');
      expect(find.text('Registrar y saldar'), findsOneWidget, reason: 'lo propuesto ya es todo');
      await tester.enterText(_money('¿Cuánto te pagó?'), '60001');
      await tester.pump();
      final save = find
          .descendant(of: find.byType(DebtPaymentSheet), matching: find.textContaining('Registrar abono de'))
          .last;
      await _tap(tester, save);
      expect(find.text('No puede pasar de lo que falta (${_m(60000)})'), findsOneWidget);
      expect(repo.bodies, isEmpty);
      await tester.enterText(_money('¿Cuánto te pagó?'), '20000');
      await _tap(tester, find.text('Anotar el ingreso en Movimientos'));
      repo.paid = (Debt.fromJson(onceJson(id: 'd2', person: 'Laura Gómez', paid: 20000)), null);
      await _tap(tester, save);
      expect(repo.bodies.single, {'amount': 20000, 'date': '2026-11-23', 'createTransaction': false});
      expect(find.text('Abono registrado'), findsOneWidget);
      expect(find.text('Abono de Laura Gómez · ${_m(20000)}'), findsOneWidget);
      expect(find.text('Te falta recibir'), findsOneWidget);
      expect(find.text(_m(40000)), findsOneWidget);
      expect(find.text('Fecha límite'), findsOneWidget);
      expect(find.text('30 nov'), findsOneWidget);
      expect(find.text('No se anotó en Movimientos: tu saldo no cambió.'), findsOneWidget);
      expect(find.text('Tu saldo ahora'), findsNothing, reason: 'sin movimiento el saldo no cambia');
      expect(find.text('Ver el movimiento'), findsNothing);
    });

    testWidgets('abono en duda sin confirmar: la hoja se cierra y queda el aviso (no se repite a ciegas)', (
      tester,
    ) async {
      repo.onPay = (_, _, _, _) async => throw const ApiException(
        code: ApiCodes.unconfirmed,
        serverMessage: 'No pudimos confirmar si se guardó. Revisa antes de intentarlo otra vez.',
      );
      await _pump(tester);
      await _tap(tester, find.text('Registrar abono'));
      await _tap(tester, find.text('Registrar y saldar'));
      expect(find.byType(DebtPaymentSheet), findsNothing);
      expect(
        find.text('No pudimos confirmar si se guardó. Revisa antes de intentarlo otra vez.'),
        findsOneWidget,
      );
      expect(repo.count('pay'), 1);
    });

    testWidgets('409 al abonar: se cierra y sale el mensaje del servidor', (tester) async {
      repo.onPay = (_, _, _, _) async => throw const ApiException(
        code: 'ALREADY_SETTLED',
        status: 409,
        serverMessage: 'Esta cuenta ya está saldada',
      );
      await _pump(tester);
      await _tap(tester, find.text('Registrar abono'));
      await _tap(tester, find.text('Registrar y saldar'));
      expect(find.byType(DebtPaymentSheet), findsNothing);
      expect(find.text('Esta cuenta ya está saldada'), findsOneWidget);
    });

    testWidgets('409 al saldar (la saldaron en otro lado): se cierra y sale el mensaje del servidor', (
      tester,
    ) async {
      repo.onSettle = (_, _) async => throw const ApiException(
        code: 'ALREADY_SETTLED',
        status: 409,
        serverMessage: 'Esta cuenta ya está saldada',
      );
      await _pump(tester);
      await _openDebt(tester, 'Laura Gómez');
      await _tap(tester, find.text('Ya me pagó todo'));
      await _tap(tester, find.text('Ya me pagó todo').last);
      expect(find.byType(SettleSheet), findsNothing);
      expect(find.text('Esta cuenta ya está saldada'), findsOneWidget);
    });

    for (final (sheet, open, box, save) in [
      ('saldar', 'Ya me pagó todo', 'Registrar el ingreso en Movimientos', 'Ya me pagó todo'),
      ('abonar', 'Registrar abono', 'Anotar el ingreso en Movimientos', 'Registrar y saldar'),
    ]) {
      testWidgets('al $sheet, la casilla no cambia mientras guarda: el envío ya salió con ella', (
        tester,
      ) async {
        final gate = Completer<void>();
        repo.onSettle = (_, _) => gate.future;
        repo.onPay = (_, _, _, _) => gate.future;
        await _pump(tester);
        // Saldar está en el detalle; abonar, también en la tarjeta.
        if (sheet == 'saldar') await _openDebt(tester, 'Laura Gómez');
        await _tap(tester, find.text(open));
        await tester.tap(find.text(save).last);
        await tester.pump();
        await tester.tap(find.text(box), warnIfMissed: false);
        await tester.pump();
        // No salió (sin conexión): la hoja sigue y se puede repetir.
        gate.completeError(const ApiException(code: ApiCodes.network));
        await tester.pumpAndSettle();
        repo.onSettle = (_, _) async {};
        repo.onPay = (_, _, _, _) async {};
        await _tap(tester, find.text(save).last);
        expect([for (final b in repo.bodies) b['createTransaction']], [true, true]);
      });
    }

    testWidgets('«Todo lo que falta» es un botón que el lector puede activar', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _tap(tester, find.text('Registrar abono'));
      final node = tester.getSemantics(find.text('Todo lo que falta (${_m(200000)})'));
      expect(node.label, 'Todo lo que falta (${_m(200000)})');
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    testWidgets('tras abonar, la pantalla muestra la carga (no la cifra vieja) hasta que llega la lista', (
      tester,
    ) async {
      final gate = Completer<void>();
      var paid = false;
      repo.onList = () async {
        if (paid) await gate.future;
        return debtsOf([_qa, _laura]);
      };
      repo.onPay = (_, _, _, _) async => paid = true;
      await _pump(tester);
      await _tap(tester, find.text('Registrar abono'));
      await tester.tap(find.text('Registrar y saldar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(DebtPaymentSheet), findsNothing);
      await tester.tap(find.text('Volver a Deudas'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text('Laura Gómez'),
        findsNothing,
        reason: '«Registrar abono» volvería a proponer lo abonado',
      );
      expect(find.bySemanticsLabel('Cargando…'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Laura Gómez'), findsOneWidget);
    });

    testWidgets('«Ya pagué toda la deuda»: lo que faltaba, el aviso, la casilla y saldar SIN fecha', (
      tester,
    ) async {
      await _pump(tester);
      await _tap(tester, find.text('Debo · 1'));
      await _openDebt(tester, 'Prueba QA');
      await _tap(tester, find.text('Ya pagué toda la deuda'));
      expect(find.text('Le pagaste a Prueba QA lo que faltaba: ${_m(200000)}.'), findsOneWidget);
      expect(
        find.text('Te quedan 2 cuotas por ${_m(200000)}. Esto cierra la deuda y no se puede deshacer.'),
        findsOneWidget,
      );
      expect(find.text('Registrar el gasto en Movimientos'), findsOneWidget);
      expect(
        find.text('Así tu saldo de hoy queda bien. Va en Otros; puedes cambiar la categoría después.'),
        findsOneWidget,
      );
      // El botón de la hoja (el título dice lo mismo).
      repo.settled = Debt.fromJson(debtJson(settledAt: '2026-11-23T10:00:00Z', transactionId: 'm7'));
      await _tap(tester, find.text('Ya pagué toda la deuda').last);
      expect(repo.bodies.single, {'createTransaction': true});
      expect(repo.calls, contains('settle ${_qa['id']}'));
      expect(find.text('Deuda saldada'), findsOneWidget);
      expect(find.text('Le pagaste todo a Prueba QA'), findsOneWidget);
      expect(find.text('Pagaste'), findsOneWidget);
      expect(find.text(_m(200000)), findsWidgets, reason: 'lo que faltaba: amount − paid');
      expect(find.text('Ver el movimiento'), findsOneWidget);
      // Desde el detalle, el botón vuelve a la deuda.
      await _tap(tester, find.text('Volver a la deuda'));
      expect(find.byType(DebtDoneView), findsNothing);
      expect(find.byType(DebtDetailScreen), findsOneWidget);
    });

    testWidgets('saldar con una respuesta ilegible: «Deuda saldada» sin cifras (ya quedó hecho)', (
      tester,
    ) async {
      await _pump(tester);
      await _openDebt(tester, 'Laura Gómez');
      await _tap(tester, find.text('Ya me pagó todo'));
      await _tap(tester, find.text('Registrar el ingreso en Movimientos'));
      await _tap(tester, find.text('Ya me pagó todo').last);
      expect(find.text('Deuda saldada'), findsOneWidget);
      expect(find.text('Laura Gómez te pagó todo'), findsOneWidget);
      expect(find.text('Te pagó'), findsNothing);
      expect(find.text('Ver el movimiento'), findsNothing);
      expect(find.text('No se anotó en Movimientos: tu saldo no cambió.'), findsOneWidget);
      expect(find.byType(RindeBanner), findsNothing, reason: 'nunca un error que invite a repetir');
    });

    testWidgets('saldar de una vez: el aviso sin cuotas y «Cancelar» cierra sin saldar', (tester) async {
      await _pump(tester);
      await _openDebt(tester, 'Laura Gómez');
      await _tap(tester, find.text('Ya me pagó todo'));
      expect(find.text('Esto cierra la deuda y no se puede deshacer.'), findsOneWidget);
      await _tap(tester, find.text('Cancelar'));
      expect(find.byType(SettleSheet), findsNothing);
      expect(repo.bodies, isEmpty);
    });

    testWidgets('el abono con montos ocultos: el encabezado y «Todo lo que falta» sin cifras', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, hidden: true);
      await _tap(tester, find.text('Debo · 1'));
      await _tap(tester, find.text('Registrar abono'));
      expect(find.textContaining('200.000'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Todo lo que falta \\(Monto oculto\\)')), findsOneWidget);
      // El monto precargado sí se ve: es un campo para editar (como la web).
      expect(tester.widget<TextField>(_money('¿Cuánto pagaste?')).controller!.text, '100.000');
      // El error dice «Monto oculto», no la cifra ni la máscara (va dentro del campo, también al lector).
      await tester.enterText(_money('¿Cuánto pagaste?'), '300000');
      await _tap(
        tester,
        find
            .descendant(
              of: find.byType(DebtPaymentSheet),
              matching: find.textContaining('Registrar abono de'),
            )
            .last,
      );
      expect(find.text('No puede pasar de lo que falta (Monto oculto)'), findsOneWidget);
      handle.dispose();
    });
  });

  for (final (name, theme) in [('claro', RindeTheme.light), ('oscuro', RindeTheme.dark)]) {
    testWidgets('320 de ancho, letra al doble, tema $name: lista, saldadas y hojas sin desbordes', (
      tester,
    ) async {
      final long = 'Una persona con un nombre muy largo que llega a sesenta letr'.padRight(60, 'x');
      final note = 'n' * 200;
      repo.onList = () async => debtsOf([
        for (var i = 0; i < 30; i++) ...[
          debtJson(
            id: 'p$i',
            person: long,
            note: note,
            amount: 9999999999,
            paid: 9999999,
            installments: 60,
            paidInstallments: 59,
            nextInstallment: {'number': 60, 'date': '2026-11-${(i % 9) + 10}', 'amount': 9999999999},
          ),
          onceJson(id: 'r$i', person: long, note: note, amount: 9999999999, dueDate: '2027-03-01'),
          onceJson(
            id: 's$i',
            person: long,
            amount: 9999999999,
            settledAt: '2026-11-20T10:00:00Z',
            transactionId: 'm$i',
          ),
        ],
      ]);
      await _pump(tester, size: const Size(320, 568), textScale: 2, theme: theme);
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(find.text('Saldadas'), 400, scrollable: find.byType(Scrollable).first);
      expect(tester.takeException(), isNull, reason: 'saldadas');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 100000));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Debo · 30'));
      expect(tester.takeException(), isNull, reason: 'Debo');
      await _tap(tester, find.text('Registrar abono').first);
      expect(tester.takeException(), isNull, reason: 'Registrar abono');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      // La pantalla violeta con las cifras más largas (se abre directo: con la letra al doble el botón de
      // la hoja queda fuera de la pantalla de prueba).
      unawaited(
        Navigator.of(tester.element(find.byType(DebtsScreen))).push(
          MaterialPageRoute<void>(
            builder: (_) => DebtDoneView(
              action: DebtDoneAction.pay,
              kind: DebtKind.payable,
              person: long,
              amount: 9999999999,
              movement: true,
              movementId: 'm1',
              debt: Debt.fromJson(
                debtJson(
                  person: long,
                  amount: 9999999999,
                  paid: 9999999,
                  installments: 60,
                  paidInstallments: 59,
                  nextInstallment: {'number': 60, 'date': '2026-11-10', 'amount': 9999999999},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Abono registrado'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'abono registrado');
      await _tap(tester, find.text('Volver a Deudas'));
      // El detalle con la nota de 200 letras, sus datos y sus hojas.
      await tester.ensureVisible(find.byType(DebtCard).first);
      await tester.pumpAndSettle();
      await _tap(tester, find.descendant(of: find.byType(DebtCard).first, matching: find.byType(DebtAvatar)));
      expect(find.byType(DebtDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'detalle');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -100000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'detalle abajo');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 100000));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Ya pagué toda la deuda').first);
      expect(tester.takeException(), isNull, reason: 'saldar');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Editar').first);
      expect(tester.takeException(), isNull, reason: 'editar');
      await _tap(tester, find.text('Siguiente'));
      expect(tester.takeException(), isNull, reason: 'paso 2 con 60 cuotas');
      // El atrás del sistema vuelve al paso 1, desde ahí cierra la hoja y luego sale del detalle.
      for (var i = 0; i < 3; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      expect(find.byType(DebtDetailScreen), findsNothing);
      await _tap(tester, find.text('Historial de abonos'));
      expect(find.byType(DebtPaymentsScreen), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'historial');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Agregar').first);
      expect(tester.takeException(), isNull, reason: 'agregar');
    });
  }

  group('campo de fecha', () {
    Future<void> pumpField(WidgetTester tester, String? value) => tester.pumpWidget(
      ProviderScope(
        overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 11, 23, 10))],
        child: MaterialApp(
          home: Scaffold(
            body: DebtDateField(label: '¿Cuándo?', value: value, onChanged: (_) {}),
          ),
        ),
      ),
    );

    testWidgets('el lector oye el nombre del campo en el mismo botón que abre el calendario', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpField(tester, '2026-11-23');
      // Caja de campo (RindeDateBox): el nombre como etiqueta y la fecha como valor, en un solo nodo.
      final data = tester.getSemantics(find.byType(RindeDateBox)).getSemanticsData();
      expect(data.label, contains('¿Cuándo?'));
      expect(data.value, '23 nov');
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      handle.dispose();
    });

    for (final value in ['2206-01-01', '1999-05-01']) {
      testWidgets('el calendario abre con una fecha del servidor fuera de 2000–2100 ($value)', (
        tester,
      ) async {
        await pumpField(tester, value);
        await tester.tap(find.byType(RindeDateBox));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(DatePickerDialog), findsOneWidget);
      });
    }
  });
}
