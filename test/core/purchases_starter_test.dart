import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/purchases/purchases_starter.dart';

AppConfig _config(String env, String key) =>
    AppConfig(apiBaseUrl: 'https://api-qa.ejemplo.test', environment: env, revenueCatApiKey: key);

void main() {
  test('sin clave: compras apagadas', () {
    expect(revenueCatKeyProblem(_config('qa', '  ')), isNotNull);
  });

  test('QA acepta solo la clave de prueba', () {
    expect(revenueCatKeyProblem(_config('qa', 'test_abc')), isNull);
    expect(revenueCatKeyProblem(_config('qa', 'goog_abc')), isNotNull);
    expect(revenueCatKeyProblem(_config('local', 'appl_abc')), isNotNull);
  });

  test('producción acepta la clave de la tienda', () {
    expect(revenueCatKeyProblem(_config('production', 'goog_abc')), isNull);
  });

  test('Produccion rechaza la clave de prueba', () {
    expect(revenueCatKeyProblem(_config('production', 'test_abc')), isNotNull);
  });

  test('sin clave, arrancar no toca el SDK y devuelve false', () async {
    expect(await startPurchases(_config('qa', '')), isFalse);
  });
}
