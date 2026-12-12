import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config/app_config.dart';

/// El permiso de RevenueCat que abre Premium (el mismo nombre en el panel, E0-6).
const premiumEntitlement = 'premium';

/// Por qué no se arranca RevenueCat con esta clave, o null si se puede.
/// Fuera de producción solo vale la clave de prueba (`test_…`, Test Store) y en producción nunca:
/// así QA no cobra de verdad y la versión de las tiendas no queda con compras de mentira.
String? revenueCatKeyProblem(AppConfig config) {
  final key = config.revenueCatApiKey.trim();
  if (key.isEmpty) return 'Falta REVENUECAT_API_KEY: compras apagadas.';
  if (config.environment != 'production' && !key.startsWith('test_')) {
    return 'REVENUECAT_API_KEY no es de prueba (test_…) y APP_ENV es "${config.environment}".';
  }
  if (config.environment == 'production' && key.startsWith('test_')) {
    return 'REVENUECAT_API_KEY es de prueba (test_…) y APP_ENV es "production".';
  }
  return null;
}

/// Arranca RevenueCat si hay clave válida. Devuelve si quedó encendido; sin clave la app sigue igual.
///
/// Ojo: una versión release con la clave de Test Store se cierra sola a propósito (lo hace el SDK de
/// RevenueCat, para que no llegue a las tiendas) y en Flutter no se puede desactivar.
Future<bool> startPurchases(AppConfig config) async {
  final problem = revenueCatKeyProblem(config);
  if (problem != null) {
    if (kDebugMode) debugPrint(problem);
    return false;
  }
  try {
    if (kDebugMode) await Purchases.setLogLevel(LogLevel.debug);
    await Purchases.configure(PurchasesConfiguration(config.revenueCatApiKey.trim()));
    return true;
  } catch (e) {
    // Sin el SDK nativo (p. ej. en pruebas) o mal configurado: compras apagadas, nunca se cae la app.
    if (kDebugMode) debugPrint('RevenueCat no arrancó: $e');
    return false;
  }
}
