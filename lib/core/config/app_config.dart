import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ambiente de la app. Se fija al compilar, nunca en el código:
///
///   flutter run --dart-define-from-file=config/qa.json
///
/// `config/qa.json` no se sube al repositorio (ver `config/example.json`).
class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    required this.environment,
    this.webUrl = 'https://www.rindecol.online',
    this.demoMode = false,
    this.googleServerClientId = '',
    this.googleIosClientId = '',
    this.revenueCatApiKey = '',
    this.appVersion = '',
    this.freeMoney = false,
    this.guestPlan = false,
    this.consentTestVersion = '',
  });

  factory AppConfig.fromEnvironment() => const AppConfig(
    apiBaseUrl: String.fromEnvironment('API_BASE_URL'),
    environment: String.fromEnvironment('APP_ENV', defaultValue: 'local'),
    webUrl: String.fromEnvironment('WEB_URL', defaultValue: 'https://www.rindecol.online'),
    // Nunca en una versión de tienda: kReleaseMode lo apaga aunque se compile con DEMO_MODE=true.
    demoMode: bool.fromEnvironment('DEMO_MODE') && !kReleaseMode,
    googleServerClientId: String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
    googleIosClientId: String.fromEnvironment('GOOGLE_IOS_CLIENT_ID'),
    revenueCatApiKey: String.fromEnvironment('REVENUECAT_API_KEY'),
    appVersion: String.fromEnvironment('APP_VERSION'),
    freeMoney: bool.fromEnvironment('FREE_MONEY'),
    guestPlan: bool.fromEnvironment('GUEST_PLAN'),
    consentTestVersion: String.fromEnvironment('CONSENT_TEST_VERSION'),
  );

  /// La versión de la app (p. ej. 1.0.0+12) para la analítica (E0-9). Vacía: no se manda.
  final String appVersion;

  /// El Inicio pide «libre hasta tu próximo ingreso» (GET /liquidity/free, contrato B03-1) en vez del
  /// plan. Apagado hasta comprobar B03-2 en QA; para usuarios reales espera también a B12-2 (D3).
  final bool freeMoney;

  /// Sin cuenta, la bienvenida termina en el resumen y la cifra (POST /liquidity/free/guest, B04-10). Solo
  /// en QA: en producción espera el aviso legal (contrato B04-1 §9).
  final bool guestPlan;

  /// La versión del texto de prueba del permiso «Ayúdanos a mejorar Rinde» en el servidor de QA (E0-17): con
  /// ella se ve el permiso sin que el texto esté aprobado. En producción no hace nada.
  final String consentTestVersion;

  /// Clave pública de RevenueCat (`test_…` fuera de producción). Vacía: compras apagadas.
  final String revenueCatApiKey;

  /// Entrar con Google: el cliente OAuth web del servidor (`GOOGLE_CLIENT_ID` del backend). El token
  /// se pide para él, que es la audiencia que el servidor acepta. Vacío: el botón dice «Próximamente».
  final String googleServerClientId;

  /// El cliente OAuth de iOS (en Android basta con que exista el cliente con el paquete y la huella).
  final String googleIosClientId;

  bool get hasGoogle => googleServerClientId.trim().isNotEmpty;

  /// MODO DEMOSTRACIÓN / SIN BACKEND (solo desarrollo). Permite entrar con una cuenta sintética
  /// que no sale a la red y recorrer la bienvenida con datos simulados.
  final bool demoMode;

  /// Sitio web oficial: términos y privacidad se leen ahí (contenido público, solo lectura).
  final String webUrl;

  Uri webPage(String path) => Uri.parse('${webUrl.replaceFirst(RegExp(r'/+$'), '')}$path');

  /// Dominios que llegan a la API de producción (el propio y el de Render).
  /// Solo se aceptan con APP_ENV=production.
  static const productionHosts = {'api.rindecol.online', 'fintrack-api-2z1p.onrender.com'};

  /// URL del backend sin `/api/v1` (ej. `https://api-qa.ejemplo.com`).
  final String apiBaseUrl;

  /// `local`, `qa` o `production`.
  final String environment;

  bool get hasApi => apiBaseUrl.trim().isNotEmpty;

  String get apiV1 => '${apiBaseUrl.trim().replaceFirst(RegExp(r'/+$'), '')}/api/v1';

  /// Por qué no se puede usar este ambiente, o null si está bien.
  /// Protege contra probar por error contra producción.
  String? get problem {
    if (!hasApi) return 'Falta API_BASE_URL: la app no sabe a qué servidor conectarse.';
    final host = (Uri.tryParse(apiBaseUrl.trim())?.host ?? '').toLowerCase();
    if (host.isEmpty) return 'API_BASE_URL no es una URL válida.';
    if (productionHosts.contains(host) && environment != 'production') {
      return 'API_BASE_URL apunta a producción pero APP_ENV es "$environment".';
    }
    return null;
  }
}

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
