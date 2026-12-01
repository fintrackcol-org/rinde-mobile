import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/data/home_models.dart' show readList, readMap;

/// Un soporte de pago (FT-0044): foto o PDF de un movimiento. [type]: image/jpeg, image/png,
/// image/webp o application/pdf.
typedef Attachment = ({String id, String name, String type, int size});

/// Los soportes de un movimiento y los topes (3 por movimiento, 5 MB cada uno).
typedef AttachmentList = ({List<Attachment> items, int max, int maxBytes});

Attachment _attachment(Object? raw) {
  final json = readMap(raw);
  final id = json['id'], name = json['name'], type = json['type'], size = json['size'];
  if (id is! String || name is! String || type is! String || size is! num) {
    throw const ContractException('Soporte incompleto');
  }
  return (id: id, name: name, type: type, size: size.round());
}

/// Si los bytes son de un PDF, como detectType del servidor (no se confía en el nombre).
bool isPdf(Uint8List bytes) => bytes.length > 4 && String.fromCharCodes(bytes.sublist(0, 5)) == '%PDF-';

int _int(Map<String, dynamic> json, String key, int fallback) =>
    json[key] is num ? (json[key] as num).round() : fallback;

/// attachmentService.js de la web. Los archivos van y vienen por la API con la sesión: nunca hay
/// enlaces públicos. Si la cuenta no tiene los soportes activos, el servidor responde FEATURE_DISABLED.
abstract interface class AttachmentsRepository {
  /// GET /transactions/attachment-limits: si puede adjuntar (sin un movimiento de por medio).
  Future<({bool enabled, int max, int maxBytes})> limits();

  /// GET /transactions/:id/attachments.
  Future<AttachmentList> list(String movementId);

  /// POST /transactions/:id/attachments: el archivo crudo y su nombre en `X-File-Name`.
  Future<Attachment> upload(String movementId, Uint8List bytes, String name);

  /// GET /transactions/:id/attachments/:attachmentId: el archivo para verlo.
  Future<Uint8List> file(String movementId, String attachmentId);

  /// DELETE /transactions/:id/attachments/:attachmentId.
  Future<void> delete(String movementId, String attachmentId);
}

class ApiAttachmentsRepository implements AttachmentsRepository {
  ApiAttachmentsRepository(this._api);
  final ApiClient _api;

  String _path(String movementId) => '/transactions/${Uri.encodeComponent(movementId)}/attachments';

  @override
  Future<({bool enabled, int max, int maxBytes})> limits() async {
    final json = readMap(await _api.get('/transactions/attachment-limits'));
    return (
      enabled: json['enabled'] == true,
      max: _int(json, 'max', 3),
      maxBytes: _int(json, 'maxBytes', 5 * 1024 * 1024),
    );
  }

  @override
  Future<AttachmentList> list(String movementId) async {
    final json = readMap(await _api.get(_path(movementId)));
    return (
      items: [for (final item in readList(json['items'])) _attachment(item)],
      max: _int(json, 'max', 3),
      maxBytes: _int(json, 'maxBytes', 5 * 1024 * 1024),
    );
  }

  @override
  Future<Attachment> upload(String movementId, Uint8List bytes, String name) async => _attachment(
    await _api.post(
      _path(movementId),
      body: bytes,
      auth: true,
      // Las cabeceras no aceptan tildes: el servidor lo decodifica. El tipo lo saca de los bytes.
      headers: {'X-File-Name': Uri.encodeComponent(name), 'content-type': 'application/octet-stream'},
    ),
  );

  @override
  Future<Uint8List> file(String movementId, String attachmentId) async =>
      (await _api.download('${_path(movementId)}/${Uri.encodeComponent(attachmentId)}')).bytes;

  @override
  Future<void> delete(String movementId, String attachmentId) async =>
      _api.delete('${_path(movementId)}/${Uri.encodeComponent(attachmentId)}');
}

/// MODO DEMOSTRACIÓN: los soportes viven en la memoria del teléfono hasta cerrar la app; nada sale.
class DemoAttachmentsRepository implements AttachmentsRepository {
  final _items = <String, List<(Attachment, Uint8List)>>{};
  var _next = 0;

  @override
  Future<({bool enabled, int max, int maxBytes})> limits() async =>
      (enabled: true, max: 3, maxBytes: 5 * 1024 * 1024);

  @override
  Future<AttachmentList> list(String movementId) async => (
    items: [for (final (a, _) in _items[movementId] ?? const <(Attachment, Uint8List)>[]) a],
    max: 3,
    maxBytes: 5 * 1024 * 1024,
  );

  @override
  Future<Attachment> upload(String movementId, Uint8List bytes, String name) async {
    final created = (
      id: 'demo-${_next++}',
      name: name,
      type: isPdf(bytes) ? 'application/pdf' : 'image/jpeg',
      size: bytes.length,
    );
    (_items[movementId] ??= []).add((created, bytes));
    return created;
  }

  @override
  Future<Uint8List> file(String movementId, String attachmentId) async => (_items[movementId] ?? const [])
      .firstWhere(
        (e) => e.$1.id == attachmentId,
        orElse: () => throw const ApiException(code: ApiCodes.unknown),
      )
      .$2;

  @override
  Future<void> delete(String movementId, String attachmentId) async =>
      _items[movementId]?.removeWhere((e) => e.$1.id == attachmentId);
}

/// Una por sesión: en la demo, lo subido se ve al volver al movimiento.
final attachmentsRepositoryProvider = Provider<AttachmentsRepository>((ref) {
  final session = ref.watch(accountProvider);
  if (session != null && session.demo) return DemoAttachmentsRepository();
  return ApiAttachmentsRepository(ref.watch(apiClientProvider));
});
