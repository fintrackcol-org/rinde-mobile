import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/network/api_client.dart';
import 'package:rinde_mobile/core/network/session_holder.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/features/account/data/account_repository.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';

import '../../support/fake_http.dart';

/// Ícono y color de una categoría propia (68): van al crearla y al cambiarla, como en la web.
void main() {
  late SessionHolder holder;

  setUp(() async {
    holder = SessionHolder(
      MemorySessionStorage(
        const Session(
          user: AuthUser(id: 'u1', email: 'ana@rinde.co', name: 'Ana'),
          accessToken: 'a',
          refreshToken: 'r',
        ),
      ),
    );
    await holder.load();
  });
  tearDown(() => holder.dispose());

  test('crear y editar mandan el nombre, el ícono y el color', () async {
    final http = FakeHttpAdapter(
      (o) => jsonBody(o.method == 'POST' ? 201 : 200, {'key': 'c_gym', 'name': 'Gym'}),
    );
    final repo = ApiAccountRepository(
      ApiClient(
        config: const AppConfig(apiBaseUrl: 'https://api-qa.ejemplo.test', environment: 'qa'),
        session: holder,
        adapter: http,
      ),
    );
    expect(await repo.createCategory(name: 'Gym', type: 'gasto', icon: 'dumbbell', color: 'sky'), 'c_gym');
    await repo.updateCategory('c_gym', name: 'Gimnasio', icon: 'heart', color: 'rose');
    final [create, update] = http.requests;
    Object? body(Object? data) => data is String ? jsonDecode(data) : data;
    expect((create.method, create.path), ('POST', '/categories'));
    expect(body(create.data), {'name': 'Gym', 'type': 'gasto', 'icon': 'dumbbell', 'color': 'sky'});
    expect((update.method, update.path), ('PATCH', '/categories/c_gym'));
    expect(body(update.data), {'name': 'Gimnasio', 'icon': 'heart', 'color': 'rose'});
  });
}
