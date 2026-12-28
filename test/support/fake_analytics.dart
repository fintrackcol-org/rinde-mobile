import 'package:rinde_mobile/core/analytics/analytics.dart';

/// Firebase falso: guarda lo que le llega. [persisted] imita el valor que Firebase recuerda entre
/// arranques (el que gana sobre el manifiesto).
class FakeSink implements AnalyticsSink {
  FakeSink({this.persisted = false, this.slowOn = false});
  bool persisted;

  /// Encender tarda (como un hilo lento en Android): sirve para ver que el orden se respeta.
  final bool slowOn;
  final events = <(String, Map<String, Object>)>[];
  int resets = 0;

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    if (enabled && slowOn) await Future<void>.delayed(const Duration(milliseconds: 20));
    persisted = enabled;
  }

  @override
  Future<void> reset() async => resets++;
  @override
  Future<void> log(String nombre, Map<String, Object> parametros) async => events.add((nombre, parametros));
  @override
  Future<void> logScreen(String pantalla, Map<String, Object> parametros) async =>
      events.add(('screen_view', parametros));
}

AnalyticsLayer layer(FakeSink sink, {bool sends = true, bool strict = false}) => AnalyticsLayer(
  sink: sink,
  sends: sends,
  ambiente: 'qa',
  plataforma: 'android',
  versionApp: '1.0.0+1',
  strict: strict,
);
