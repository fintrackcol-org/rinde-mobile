import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/app/router.dart';
import 'package:rinde_mobile/app/routes.dart';
import 'package:rinde_mobile/features/auth/application/session_controller.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';

const _signedIn = AsyncData(
  SessionState(
    session: Session(
      user: AuthUser(id: 'u1', email: 'ana@rinde.co'),
      accessToken: 'a',
      refreshToken: 'r',
    ),
  ),
);
const _signedOut = AsyncData(SessionState());
final _guest = AsyncData(SessionState(session: Session.guest()));
const _loading = AsyncLoading<SessionState>();
final _error = AsyncError<SessionState>(Exception('llavero dañado'), StackTrace.empty);

String? _go(AsyncValue<SessionState> session, String location) =>
    sessionRedirect(session: session, location: location);

void main() {
  group('cargando la sesión', () {
    test('cualquier ruta va a /arranque', () {
      for (final l in [
        Routes.welcome,
        Routes.welcomeQuestions,
        Routes.login,
        Routes.register,
        Routes.forgot,
        Routes.app,
      ]) {
        expect(_go(_loading, l), Routes.boot, reason: l);
      }
    });

    test('en /arranque se queda', () {
      expect(_go(_loading, Routes.boot), isNull);
    });
  });

  group('sin sesión', () {
    test('al abrir la app (/arranque) va a /bienvenida', () {
      expect(_go(_signedOut, Routes.boot), Routes.welcome);
    });

    test('dentro de /app (o una subruta) va a /login', () {
      expect(_go(_signedOut, Routes.app), Routes.login);
      expect(_go(_signedOut, '${Routes.app}/movimientos'), Routes.login);
      expect(_go(_signedOut, Routes.saveAccount), Routes.login);
      expect(_go(_signedOut, Routes.lesson('demo')), Routes.login);
    });

    test('una ruta que solo empieza igual que /app no cuenta como dentro', () {
      expect(_go(_signedOut, '/application'), isNull);
    });

    test('las pantallas de acceso se quedan donde están', () {
      for (final l in [
        Routes.welcome,
        Routes.welcomeQuestions,
        Routes.login,
        Routes.register,
        Routes.forgot,
      ]) {
        expect(_go(_signedOut, l), isNull, reason: l);
      }
    });

    test('expirada se trata igual que sin sesión', () {
      expect(_go(const AsyncData(SessionState(expired: true)), Routes.app), Routes.login);
    });
  });

  test('el id de la lección va codificado en su ruta', () {
    expect(Routes.lesson('L05'), '/app/lecciones/L05');
    expect(Routes.lesson('a/b'), '/app/lecciones/a%2Fb');
  });

  group('con sesión', () {
    test('las pantallas de acceso y /arranque van a /app', () {
      for (final l in [
        Routes.boot,
        Routes.welcome,
        Routes.welcomeQuestions,
        Routes.login,
        Routes.register,
        Routes.forgot,
      ]) {
        expect(_go(_signedIn, l), Routes.app, reason: l);
      }
    });

    test('dentro de /app se queda', () {
      expect(_go(_signedIn, Routes.app), isNull);
      expect(_go(_signedIn, '${Routes.app}/movimientos'), isNull);
      expect(_go(_signedIn, Routes.lesson('demo')), isNull);
    });
  });

  group('invitado', () {
    test('al abrir la app, o si vuelve a la bienvenida, va al Inicio', () {
      expect(_go(_guest, Routes.boot), Routes.app);
      expect(_go(_guest, Routes.welcome), Routes.app);
    });

    test('el Inicio, Movimientos y «Guardar en mi cuenta» se abren', () {
      for (final l in [Routes.app, Routes.movements, Routes.saveAccount]) {
        expect(_go(_guest, l), isNull, reason: l);
      }
    });

    test('sus preguntas y las pantallas para entrar o crear la cuenta también', () {
      for (final l in [Routes.welcomeQuestions, Routes.login, Routes.register, Routes.forgot]) {
        expect(_go(_guest, l), isNull, reason: l);
      }
    });

    test('todo lo demás de la app lleva a «Guardar en mi cuenta»', () {
      for (final l in [
        Routes.record,
        Routes.plan,
        Routes.account,
        Routes.onboarding,
        Routes.onboardingQuestions,
        Routes.myMoney,
        Routes.income,
        Routes.payments,
        Routes.toConfirm,
        Routes.goals,
        Routes.debts,
        Routes.cards,
        Routes.vacas,
        Routes.lesson('demo'),
        Routes.notifications,
        Routes.insights,
        Routes.export,
        '${Routes.vacas}/unirse/ABC123',
        '/app/una-pantalla-nueva',
      ]) {
        expect(_go(_guest, l), Routes.saveAccount, reason: l);
      }
    });

    test('no cuenta como sesión iniciada', () {
      expect(_guest.value.signedIn, isFalse);
      expect(_guest.value.guest, isTrue);
      expect(_signedIn.value.guest, isFalse);
      expect(_signedOut.value.guest, isFalse);
    });
  });

  group('error al leer la sesión: se trata como sin sesión', () {
    test('/arranque → /bienvenida, /app → /login, /login se queda', () {
      expect(_go(_error, Routes.boot), Routes.welcome);
      expect(_go(_error, Routes.app), Routes.login);
      expect(_go(_error, Routes.login), isNull);
    });
  });
}
