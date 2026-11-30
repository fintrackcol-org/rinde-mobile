import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/network/api_client.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/network/session_holder.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/movements/data/voice_repository.dart';

import '../../support/fake_http.dart';

/// Guarda los bytes que de verdad salen: el servidor espera el audio crudo, no JSON.
class _Wire implements HttpClientAdapter {
  _Wire(this.reply);
  final ResponseBody Function() reply;
  RequestOptions? options;
  List<int> body = const [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) async {
    this.options = options;
    body = [
      if (stream != null)
        for (final chunk in await stream.toList()) ...chunk,
    ];
    return reply();
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late SessionHolder holder;

  setUp(() async {
    holder = SessionHolder(
      MemorySessionStorage(
        const Session(
          user: AuthUser(id: 'u1', email: 'ana@rinde.co', name: 'Ana'),
          accessToken: 'acceso',
          refreshToken: 'r',
        ),
      ),
    );
    await holder.load();
  });
  tearDown(() => holder.dispose());

  ApiVoiceRepository repo(_Wire wire) => ApiVoiceRepository(
    ApiClient(
      config: const AppConfig(apiBaseUrl: 'https://api-qa.ejemplo.test', environment: 'qa'),
      session: holder,
      adapter: wire,
    ),
  );

  test('envía el audio crudo con su tipo y la sesión, y devuelve el texto', () async {
    final wire = _Wire(() => jsonBody(200, {'text': 'taxi 12 mil'}));
    final text = await repo(wire).transcribe(Uint8List.fromList([7, 8, 9]), 'audio/mp4');
    expect(text, 'taxi 12 mil');
    expect(wire.options!.path, '/voice/transcribe');
    expect(wire.options!.method, 'POST');
    expect(wire.options!.contentType, 'audio/mp4');
    expect(wire.options!.headers['Authorization'], 'Bearer acceso');
    expect(wire.body, [7, 8, 9]);
  });

  test('el 429 llega como RATE_LIMITED (la hoja dice «muy ocupado»)', () async {
    final wire = _Wire(() => errorBody(429, 'RATE_LIMITED', 'Demasiadas'));
    await expectLater(
      repo(wire).transcribe(Uint8List.fromList([1]), 'audio/mp4'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.rateLimited)),
    );
  });
}
