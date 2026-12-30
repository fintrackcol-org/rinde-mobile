import 'dart:async';

import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/features/account/data/account_repository.dart';
import 'package:rinde_mobile/features/account/domain/data_consent_text.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/auth/data/auth_repository.dart';

const consentAna = Session(
  user: AuthUser(id: 'ana', email: 'ana@rinde.co', name: 'Ana'),
  accessToken: 'a',
  refreshToken: 'r',
);
const consentLuis = Session(
  user: AuthUser(id: 'luis', email: 'luis@rinde.co', name: 'Luis'),
  accessToken: 'b',
  refreshToken: 's',
);

/// El texto de prueba, con la versión que «publicó» [FakeConsentServer].
final testConsentText = consentTexts['es']!.withVersion('v1');

/// El permiso en un servidor falso, con las reglas de E0-15: revisión, 409, 503 y R12 (el registro solo
/// inicializa). Una sola cuenta.
class FakeConsentServer {
  String? current = 'v1';
  bool granted = false;
  int revision = 0;

  /// La próxima escritura falla así; con [applyBeforeFailing] se guarda y solo se pierde la respuesta.
  Object? failWrite;
  bool applyBeforeFailing = false;
  Object? failRead;

  /// Retiene las respuestas del PUT o del GET hasta completarlos.
  Completer<void>? holdWrite;
  Completer<void>? holdRead;
  int reads = 0;
  final writes = <Map<String, Object>>[];

  /// Un cambio hecho desde otro teléfono.
  void elsewhere(bool value) {
    granted = value;
    revision++;
  }

  UserProfile profile() => UserProfile(
    id: 'ana',
    email: 'ana@rinde.co',
    termsAccepted: true,
    country: 'CO',
    currency: 'COP',
    language: 'es',
    dataConsent: granted,
    dataConsentRevision: '$revision',
  );

  Future<UserProfile> read() async {
    reads++;
    if (failRead case final e?) throw e;
    final answer = profile();
    await holdRead?.future;
    return answer;
  }

  Future<UserProfile> write(DataConsentChange change) async {
    writes.add(change.toJson());
    final failure = failWrite;
    if (failure != null && !applyBeforeFailing) throw failure;
    if (change.granted) {
      if (current == null) throw const ApiException(code: ApiCodes.consentUnavailable, status: 503);
      if (current != change.version) throw const ApiException(code: ApiCodes.consentOutdated, status: 409);
    }
    if (change.source == 'cuenta') {
      if (granted != change.granted || revision == 0) {
        if (change.expectedRevision != '$revision') {
          throw const ApiException(
            code: 'CONSENT_CONFLICT',
            status: 409,
            serverMessage: 'Este permiso cambió en otro lugar.',
          );
        }
        elsewhere(change.granted);
      }
    } else if (revision == 0) {
      elsewhere(true);
    }
    final answer = profile();
    await holdWrite?.future;
    if (failure != null) throw failure;
    return answer;
  }
}

class FakeConsentAuth implements AuthRepository {
  FakeConsentAuth(this.server);
  final FakeConsentServer server;
  final registered = <Map<String, String>>[];

  @override
  Future<UserProfile> me() => server.read();
  @override
  Future<void> logout(String refreshToken) async {}
  @override
  Future<String> register({required String name, required String email, required String password}) async {
    registered.add({'name': name, 'email': email, 'password': password});
    return email;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

class FakeConsentAccount implements AccountRepository {
  FakeConsentAccount(this.server);
  final FakeConsentServer server;

  @override
  Future<UserProfile> saveDataConsent(DataConsentChange change) => server.write(change);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}
