import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import 'auth_models.dart';

/// Versión vigente de los términos (`backend/src/config/legal.js`). Si el backend la cambia, el servidor
/// responde 422 en `version` y la app instalada no puede aceptarlos: la pantalla de términos pide
/// actualizar la app. Lo de fondo, en el backend: que GET /users/me diga la versión vigente.
const legalVersion = '2026-12-01';

/// Endpoints de autenticación y perfil. Solo usa contratos que ya existen en el backend.
class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  /// POST /auth/login → 200 `{ user, accessToken, refreshToken }`.
  Future<Session> login({required String email, required String password}) async {
    final data = await _api.post('/auth/login', body: {'email': email, 'password': password});
    return Session.fromJson(_asMap(data));
  }

  /// POST /auth/google `{ credential }` (el id_token de Google): entra o crea la cuenta.
  Future<Session> google(String credential) async =>
      Session.fromJson(_asMap(await _api.post('/auth/google', body: {'credential': credential})));

  /// POST /auth/register → 201 `{ email, verificationRequired: true }`. No abre sesión.
  /// A diferencia de la web, sí envía `name`: el backend lo acepta y el formulario lo pide.
  Future<String> register({required String name, required String email, required String password}) async {
    final data = await _api.post(
      '/auth/register',
      body: {'name': name, 'email': email, 'password': password, 'acceptTerms': true},
    );
    final map = _asMap(data);
    return map['email'] is String ? map['email'] as String : email;
  }

  /// POST /auth/forgot-password → 200 siempre (no revela si la cuenta existe).
  Future<void> forgotPassword(String email) => _api.post('/auth/forgot-password', body: {'email': email});

  /// POST /auth/resend-verification → 200 siempre.
  Future<void> resendVerification(String email) =>
      _api.post('/auth/resend-verification', body: {'email': email});

  /// GET /users/me (con sesión).
  Future<UserProfile> me() async => UserProfile.fromJson(_asMap(await _api.get('/users/me')));

  /// POST /users/me/terms → perfil actualizado.
  Future<UserProfile> acceptTerms() async => UserProfile.fromJson(
    _asMap(await _api.post('/users/me/terms', body: {'version': legalVersion}, auth: true)),
  );

  /// DELETE /users/me {password} o {googleCredential} → 204 (FT-0017). Borra la cuenta y todos sus datos;
  /// no se puede deshacer. Quien se registró con Google confirma con un id_token nuevo: su contraseña es
  /// aleatoria y nadie la sabe. 403 `CONFIRMATION_FAILED` si la contraseña o la cuenta de Google no
  /// coinciden.
  Future<void> deleteAccount({String? password, String? googleCredential}) => _api.delete(
    '/users/me',
    body: googleCredential != null ? {'googleCredential': googleCredential} : {'password': password},
  );

  /// POST /auth/logout (con sesión) → 204. Revoca solo el refresh token de este dispositivo.
  Future<void> logout(String refreshToken) =>
      _api.post('/auth/logout', body: {'refreshToken': refreshToken}, auth: true);

  Map<String, dynamic> _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    throw const ApiException(code: ApiCodes.unknown);
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider)),
);
