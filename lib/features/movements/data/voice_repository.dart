import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart' show ContractException;
import '../../home/data/home_models.dart' show readMap;

/// El dictado (FT-0013): el audio de una frase se vuelve texto en el servidor (Whisper vía Groq), que
/// no lo guarda. Lo demás (monto, fecha, tipo) lo entiende el teléfono con parseSpokenEntry.
abstract interface class VoiceRepository {
  /// POST /voice/transcribe con el audio crudo. Texto vacío si solo hubo silencio.
  Future<String> transcribe(Uint8List audio, String mimeType);
}

class ApiVoiceRepository implements VoiceRepository {
  ApiVoiceRepository(this._api);
  final ApiClient _api;

  @override
  Future<String> transcribe(Uint8List audio, String mimeType) async {
    final text = readMap(
      await _api.post('/voice/transcribe', body: audio, auth: true, headers: {'content-type': mimeType}),
    )['text'];
    if (text is! String) throw const ContractException('Falta "text"');
    return text;
  }
}

/// MODO DEMOSTRACIÓN: el audio no sale del teléfono; se «entiende» siempre la misma frase de ejemplo.
class DemoVoiceRepository implements VoiceRepository {
  @override
  Future<String> transcribe(Uint8List audio, String mimeType) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return 'almuerzo 15 mil';
  }
}

final voiceRepositoryProvider = Provider<VoiceRepository>((ref) {
  final session = ref.watch(accountProvider);
  if (session != null && session.demo) return DemoVoiceRepository();
  return ApiVoiceRepository(ref.watch(apiClientProvider));
});
