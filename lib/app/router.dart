import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/analytics/analytics.dart';
import '../core/analytics/screen_observer.dart';
import '../features/account/presentation/account_screen.dart';
import '../features/account/presentation/invite_screen.dart';
import '../features/account/presentation/plans_screen.dart';
import '../features/account/presentation/roadmap_screen.dart';
import '../features/auth/application/session_controller.dart';
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/cards/presentation/card_detail_screen.dart';
import '../features/cards/presentation/cards_screen.dart';
import '../features/debts/data/debt_models.dart' show DebtKind;
import '../features/debts/presentation/debt_detail_screen.dart';
import '../features/debts/presentation/debt_payments_screen.dart';
import '../features/debts/presentation/debts_screen.dart';
import '../features/entry/presentation/boot_screen.dart';
import '../features/entry/presentation/entry_screen.dart';
import '../features/export/presentation/export_screen.dart';
import '../features/money/presentation/fix_balance_screen.dart';
import '../features/money/presentation/my_money_screen.dart';
import '../features/money/presentation/payments_screen.dart';
import '../features/guest/presentation/save_account_screen.dart';
import '../features/home/domain/home_dates.dart';
import '../features/insights/presentation/insights_screen.dart';
import '../features/lessons/presentation/lesson_screen.dart';
import '../features/movements/domain/movement.dart';
import '../features/movements/presentation/detail/movement_detail_screen.dart';
import '../features/movements/presentation/list/movements_screen.dart';
import '../features/movements/presentation/record/record_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/onboarding/data/draft_store.dart';
import '../features/onboarding/domain/onboarding_flow.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/plan/presentation/budget_detail_screen.dart';
import '../features/plan/presentation/budgets_screen.dart';
import '../features/plan/presentation/calendar_screen.dart';
import '../features/plan/presentation/liquidity_screen.dart';
import '../features/period/presentation/period_screen.dart';
import '../features/plan/presentation/plan_screen.dart';
import '../features/renta/presentation/renta_screen.dart';
import '../features/to_confirm/presentation/to_confirm_screen.dart';
import '../features/vacas/presentation/vaca_detail_screen.dart';
import '../features/vacas/presentation/vaca_join_screen.dart';
import '../features/vacas/presentation/vacas_screens.dart';
import '../features/welcome/presentation/welcome_screen.dart';
import 'routes.dart';
import 'error_screens.dart';

/// Lo que el invitado puede abrir dentro de la app. Lo demás lo lleva a «Guardar en mi cuenta».
/// Anotar entra aquí con B05-1.
const _guestRoutes = {Routes.app, Routes.movements, Routes.saveAccount};

/// Decide adónde va la persona según la sesión. Es una función pura para poder probarla.
String? sessionRedirect({required AsyncValue<SessionState> session, required String location}) {
  if (!session.hasValue && !session.hasError) return location == Routes.boot ? null : Routes.boot;
  final signedIn = session.value?.signedIn ?? false;
  final inApp = location == Routes.app || location.startsWith('${Routes.app}/');
  if (signedIn) return inApp ? null : Routes.app;
  if (session.value?.guest ?? false) {
    if (inApp) return _guestRoutes.contains(location) ? null : Routes.saveAccount;
    // Las preguntas y las pantallas para entrar o crear la cuenta siguen abiertas.
    return location == Routes.boot || location == Routes.welcome ? Routes.app : null;
  }
  // Sin sesión: al abrir la app, bienvenida; si estaba dentro (cerró sesión o venció), login,
  // como en Rinde Web.
  if (location == Routes.boot) return Routes.welcome;
  if (inApp) return Routes.login;
  return null;
}

/// Enlaces que abren la app desde afuera (la invitación a una vaca): si llegan mientras la sesión carga
/// o sin sesión, se recuerdan y se abren al entrar, en vez de caer en el Inicio.
bool isAppLink(String location) => location.startsWith('${Routes.vacas}/unirse/');

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionControllerProvider, (_, _) => refresh.value++);
  String? pendingLink;

  final router = GoRouter(
    initialLocation: Routes.boot,
    refreshListenable: refresh,
    // Ruta desconocida: la pantalla propia en español, no la de go_router.
    errorBuilder: (_, _) => const NotFoundScreen(),
    redirect: (context, state) {
      final session = ref.read(sessionControllerProvider);
      final target = sessionRedirect(session: session, location: state.matchedLocation);
      if (target != null && !(session.value?.signedIn ?? false) && isAppLink(state.matchedLocation)) {
        pendingLink = state.uri.toString();
      }
      // Ya con sesión, en vez del Inicio, el enlace que esperaba.
      if (target == Routes.app && pendingLink != null) {
        final link = pendingLink;
        pendingLink = null;
        return link;
      }
      // Al abrir sin sesión, quien ya eligió su objetivo sigue en la pregunta donde iba.
      if (target == Routes.welcome) {
        return savedGuestGoal(ref.read(draftStoreProvider))
            .then((goal) => goal == null ? target : Routes.welcomeQuestions);
      }
      return target;
    },
    routes: [
      GoRoute(path: Routes.boot, builder: (_, _) => const BootScreen()),
      GoRoute(path: Routes.welcome, builder: (_, _) => const WelcomeScreen()),
      GoRoute(
        path: Routes.welcomeQuestions,
        // `?objetivo=` trae lo que se eligió en la pantalla de entrada (P01A).
        builder: (_, state) =>
            OnboardingScreen(mode: OnboardingMode.guest, improveFirst: state.uri.queryParameters['objetivo']),
      ),
      GoRoute(
        path: Routes.login,
        builder: (_, state) => LoginScreen(initialEmail: _email(state)),
      ),
      GoRoute(path: Routes.register, builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: Routes.forgot,
        builder: (_, state) => ForgotPasswordScreen(initialEmail: _email(state)),
      ),
      // El Inicio y las demás pestañas entran sin transición: al cambiar de pestaña la barra no se mueve.
      GoRoute(
        path: Routes.app,
        pageBuilder: (_, state) => NoTransitionPage(key: state.pageKey, child: const EntryScreen()),
      ),
      GoRoute(
        path: Routes.onboarding,
        builder: (_, _) => const OnboardingScreen(mode: OnboardingMode.full),
      ),
      GoRoute(
        path: Routes.onboardingQuestions,
        builder: (_, _) => const OnboardingScreen(mode: OnboardingMode.questions),
      ),
      GoRoute(
        path: Routes.movements,
        pageBuilder: (_, state) => NoTransitionPage(key: state.pageKey, child: const MovementsScreen()),
      ),
      GoRoute(
        path: Routes.saveAccount,
        pageBuilder: (_, state) => NoTransitionPage(key: state.pageKey, child: const SaveAccountScreen()),
      ),
      GoRoute(
        path: Routes.record,
        // Como Anotar.jsx: sin `?tipo=ingreso` es un gasto.
        builder: (_, state) => RecordScreen(
          initialType: state.uri.queryParameters['tipo'] == 'ingreso'
              ? MovementType.income
              : MovementType.expense,
          initialCard: state.uri.queryParameters['tarjeta'],
          initialCategory: state.uri.queryParameters['categoria'],
          typeChosen: state.uri.queryParameters.containsKey('tipo'),
        ),
      ),
      GoRoute(
        path: Routes.account,
        pageBuilder: (_, state) => NoTransitionPage(
          key: state.pageKey,
          child: AccountScreen(openWhatsapp: state.uri.queryParameters['abrir'] == 'whatsapp'),
        ),
      ),
      GoRoute(path: Routes.invite, builder: (_, _) => const InviteScreen()),
      GoRoute(path: Routes.plans, builder: (_, _) => const PlansScreen()),
      GoRoute(path: Routes.roadmap, builder: (_, _) => const RoadmapScreen()),
      GoRoute(path: Routes.myMoney, builder: (_, _) => const MyMoneyScreen()),
      GoRoute(path: Routes.fixBalance, builder: (_, _) => const FixBalanceScreen()),
      GoRoute(path: Routes.payments, builder: (_, _) => const MoneyPaymentsScreen()),
      GoRoute(path: Routes.cards, builder: (_, _) => const CardsScreen()),
      GoRoute(
        path: Routes.debts,
        builder: (_, state) => DebtsScreen(
          side: switch (state.uri.queryParameters['lado']) {
            'debo' => DebtKind.payable,
            'me-deben' => DebtKind.receivable,
            _ => null,
          },
        ),
      ),
      // Antes que `:id`: «abonos» no es una cuenta.
      GoRoute(path: Routes.debtPayments, builder: (_, _) => const DebtPaymentsScreen()),
      GoRoute(
        path: '${Routes.debts}/:id',
        builder: (_, state) => DebtDetailScreen(debtId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: Routes.plan,
        pageBuilder: (_, state) => NoTransitionPage(key: state.pageKey, child: const PlanScreen()),
      ),
      GoRoute(path: Routes.budgets, builder: (_, _) => const BudgetsScreen()),
      GoRoute(
        path: '${Routes.budgets}/:category',
        // Sin `?mes=`, el mes en curso (BudgetDetail.jsx).
        builder: (_, state) => BudgetDetailScreen(
          category: state.pathParameters['category']!,
          month: _month(state.uri.queryParameters['mes']) ?? isoMonth(DateTime.now()),
        ),
      ),
      GoRoute(path: Routes.calendar, builder: (_, _) => const CalendarScreen()),
      GoRoute(
        path: Routes.income,
        builder: (_, _) => const PeriodScreen(type: MovementType.income),
      ),
      GoRoute(
        path: Routes.expenses,
        builder: (_, _) => const PeriodScreen(type: MovementType.expense),
      ),
      GoRoute(path: Routes.toConfirm, builder: (_, _) => const ToConfirmScreen()),
      GoRoute(path: Routes.liquidity, builder: (_, _) => const LiquidityScreen()),
      GoRoute(path: Routes.notifications, builder: (_, _) => const NotificationsScreen()),
      GoRoute(path: Routes.insights, builder: (_, _) => const InsightsScreen()),
      GoRoute(path: Routes.renta, builder: (_, _) => const RentaScreen()),
      // Antes de /app/transacciones/:id: no es el movimiento «exportar».
      GoRoute(path: Routes.export, builder: (_, _) => const ExportScreen()),
      GoRoute(
        path: Routes.card(':id'),
        builder: (_, state) => CardDetailScreen(cardId: state.pathParameters['id']!),
      ),
      GoRoute(path: Routes.goals, builder: (_, _) => const MetasScreen()),
      GoRoute(
        path: '${Routes.goals}/:id',
        builder: (_, state) => VacaDetailScreen(
          vacaId: state.pathParameters['id']!,
          inMetas: true,
          arrival: state.extra is VacaArrival ? state.extra as VacaArrival : null,
        ),
      ),
      GoRoute(path: Routes.vacas, builder: (_, _) => const VacasScreen()),
      GoRoute(
        path: '${Routes.vacas}/unirse/:code',
        builder: (_, state) => VacaJoinScreen(code: state.pathParameters['code']!),
      ),
      GoRoute(
        path: '${Routes.vacas}/:id',
        builder: (_, state) => VacaDetailScreen(
          vacaId: state.pathParameters['id']!,
          inMetas: false,
          arrival: state.extra is VacaArrival ? state.extra as VacaArrival : null,
        ),
      ),
      GoRoute(
        path: '/app/lecciones/:id',
        builder: (_, state) => LessonScreen(id: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/app/transacciones/:id',
        builder: (_, state) => MovementDetailScreen(movementId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/app/transacciones/:id/editar',
        builder: (_, state) => EditMovementScreen(movementId: state.pathParameters['id']!),
      ),
    ],
  );
  final stopScreens = watchScreens(router, ref.read(analyticsProvider));
  ref.onDispose(() {
    stopScreens();
    router.dispose();
    refresh.dispose();
  });
  return router;
});

/// `?mes=AAAA-MM` válido (01 a 12), o null.
String? _month(String? raw) => raw != null && RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(raw) ? raw : null;

/// El correo viaja como `?correo=` para precargarlo (de registro a login, de login a recuperar).
String? _email(GoRouterState state) => state.uri.queryParameters['correo'];
