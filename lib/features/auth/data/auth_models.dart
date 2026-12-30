/// Modelos del contrato de autenticación de la API de Rinde (`/api/v1/auth`, `/api/v1/users`).
library;

import '../../../core/storage/guest_keychain.dart' show anonDraftId;

/// Usuario que devuelven login, Google y verify-email: solo `{ id, email, name }`.
class AuthUser {
  const AuthUser({required this.id, required this.email, this.name});

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
    id: _string(json, 'id'),
    email: _string(json, 'email'),
    name: json['name'] is String && (json['name'] as String).trim().isNotEmpty
        ? json['name'] as String
        : null,
  );

  final String id;
  final String email;
  final String? name;

  Map<String, dynamic> toJson() => {'id': id, 'email': email, 'name': name};
}

class Session {
  const Session({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    this.demo = false,
    this.guest = false,
  });

  /// Respuesta 200 de login, google y verify-email (y la sesión guardada, que agrega `demo`).
  factory Session.fromJson(Map<String, dynamic> json) => json['guest'] == true
      ? Session.guest()
      : Session(
          user: AuthUser.fromJson(_map(json, 'user')),
          accessToken: _string(json, 'accessToken'),
          refreshToken: _string(json, 'refreshToken'),
          demo: json['demo'] == true,
        );

  /// Sesión sintética del MODO DEMOSTRACIÓN. No es una cuenta: no tiene tokens del servidor y el
  /// cliente HTTP se niega a usarla.
  factory Session.demo(String scenario) => Session(
    user: AuthUser(id: 'demo-$scenario', email: 'demo@rinde.test', name: 'Ana'),
    accessToken: 'demo',
    refreshToken: 'demo',
    demo: true,
  );

  /// Quien usa la app sin cuenta: lo suyo vive en este celular. No tiene tokens y el cliente HTTP se niega
  /// a usarla. Sin `const`: cada entrada es otra sesión y no hereda los datos que quedaron en memoria.
  factory Session.guest() => Session(
    user: AuthUser(id: anonDraftId, email: ''),
    accessToken: '',
    refreshToken: '',
    guest: true,
  );

  final AuthUser user;
  final String accessToken;
  final String refreshToken;
  final bool demo;
  final bool guest;

  /// No es una cuenta del servidor: no tiene a quién avisarle nada.
  bool get local => demo || guest;

  Session copyWith({AuthUser? user, String? accessToken, String? refreshToken}) => Session(
    user: user ?? this.user,
    accessToken: accessToken ?? this.accessToken,
    refreshToken: refreshToken ?? this.refreshToken,
    demo: demo,
    guest: guest,
  );

  Map<String, dynamic> toJson() => {
    'user': user.toJson(),
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    if (demo) 'demo': true,
    if (guest) 'guest': true,
  };
}

/// `GET /api/v1/users/me`. Trae lo que el login no trae (términos, región y permiso de datos).
class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.termsAccepted,
    required this.country,
    required this.currency,
    required this.language,
    this.name,
    this.dataConsent = false,
    this.dataConsentRevision = '0',
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: _string(json, 'id'),
    email: _string(json, 'email'),
    name: json['name'] is String && (json['name'] as String).trim().isNotEmpty
        ? json['name'] as String
        : null,
    termsAccepted: json['termsAccepted'] == true,
    country: json['country'] is String ? json['country'] as String : 'CO',
    currency: json['currency'] is String ? json['currency'] as String : 'COP',
    language: json['language'] is String ? json['language'] as String : 'es',
    dataConsent: json['dataConsent'] == true,
    dataConsentRevision: json['dataConsentRevision'] is String ? json['dataConsentRevision'] as String : '0',
  );

  final String id;
  final String email;
  final String? name;
  final bool termsAccepted;
  final String country;
  final String currency;
  final String language;

  /// Si el permiso «Ayúdanos a mejorar Rinde» vale hoy (E0-15 §4.1).
  final bool dataConsent;

  /// Número del último cambio del permiso; "0" si nunca ha respondido.
  final String dataConsentRevision;
}

/// Error de forma: la respuesta no cumple el contrato esperado.
class ContractException implements Exception {
  const ContractException(this.message);
  final String message;
  @override
  String toString() => 'ContractException: $message';
}

String _string(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String && value.isNotEmpty) return value;
  throw ContractException('Falta "$key" o no es texto');
}

Map<String, dynamic> _map(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is Map<String, dynamic>) return value;
  throw ContractException('Falta "$key" o no es un objeto');
}
