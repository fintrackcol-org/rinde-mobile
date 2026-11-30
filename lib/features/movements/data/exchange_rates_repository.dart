import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/data/home_models.dart' show readMap;

/// Cuánto vale 1 de la moneda en que se pagó en la moneda principal, y de qué día es la tasa.
/// [stale]: es la última que se trajo de ese par (sin conexión), no la de hoy.
typedef ExchangeRate = ({num rate, String date, bool stale});

/// Tasas de cambio para anotar en otra moneda al viajar (exchangeRateService.js de la web). El
/// servidor las trae de Frankfurter y las guarda.
abstract interface class ExchangeRatesRepository {
  /// GET /exchange-rates?from&to&date. Sin conexión devuelve la última que se trajo de ese par; si
  /// nunca se trajo, falla y la persona escribe la tasa a mano.
  Future<ExchangeRate> rate(String from, String to, String date);
}

class ApiExchangeRatesRepository implements ExchangeRatesRepository {
  ApiExchangeRatesRepository(this._api);
  final ApiClient _api;

  // shortcut: la última tasa de cada par vive solo mientras la app está abierta (la web la guarda en
  // el navegador); si hace falta anotar de viaje sin conexión al abrirla, guardarla en el teléfono.
  final _last = <String, ExchangeRate>{};

  @override
  Future<ExchangeRate> rate(String from, String to, String date) async {
    final key = '$from-$to';
    try {
      final json = readMap(await _api.get('/exchange-rates', query: {'from': from, 'to': to, 'date': date}));
      final rate = json['rate'];
      if (rate is! num || rate <= 0 || json['date'] is! String) {
        throw const ContractException('Tasa ilegible');
      }
      final found = (rate: rate, date: json['date'] as String, stale: json['stale'] == true);
      _last[key] = found;
      return found;
    } on ApiException catch (e) {
      final saved = _last[key];
      if (e.isNetwork && saved != null) return (rate: saved.rate, date: saved.date, stale: true);
      rethrow;
    }
  }
}

/// MODO DEMOSTRACIÓN: tasas fijas (cuánto vale 1 dólar en cada moneda), sin salir del teléfono.
class DemoExchangeRatesRepository implements ExchangeRatesRepository {
  static const _perDollar = {
    'USD': 1,
    'COP': 4000,
    'MXN': 18,
    'EUR': 0.92,
    'PEN': 3.75,
    'CLP': 950,
    'ARS': 1000,
    'BRL': 5.4,
    'GBP': 0.79,
    'CAD': 1.38,
  };

  @override
  Future<ExchangeRate> rate(String from, String to, String date) async {
    final a = _perDollar[from], b = _perDollar[to];
    // Una moneda que la demo no conoce: como sin conexión, la persona escribe la tasa.
    if (a == null || b == null) throw const ApiException(code: ApiCodes.network);
    return (rate: (b / a * 10000).round() / 10000, date: date, stale: false);
  }
}

final exchangeRatesRepositoryProvider = Provider<ExchangeRatesRepository>((ref) {
  final session = ref.watch(accountProvider);
  if (session != null && session.demo) return DemoExchangeRatesRepository();
  return ApiExchangeRatesRepository(ref.watch(apiClientProvider));
});

/// La tasa de (moneda pagada, moneda principal, día AAAA-MM-DD).
final exchangeRateProvider = FutureProvider.autoDispose.family<ExchangeRate, (String, String, String)>(
  (ref, key) => ref.watch(exchangeRatesRepositoryProvider).rate(key.$1, key.$2, key.$3),
);
