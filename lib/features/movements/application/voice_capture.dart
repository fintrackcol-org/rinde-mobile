import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// La grabación del dictado. Aparte para poder probar la hoja sin micrófono.
abstract interface class VoiceCapture {
  /// Pide el permiso del micrófono si hace falta; false si la persona no lo da.
  Future<bool> permission();

  /// Empieza a grabar y devuelve el volumen (0 a 1) cada décima de segundo, para la onda y para
  /// saber cuándo se dejó de hablar.
  Future<Stream<double>> start();

  /// Termina y devuelve el audio con su tipo (`audio/mp4`); null si no quedó nada.
  Future<(Uint8List, String)?> stop();

  /// Termina sin usar lo grabado.
  Future<void> cancel();
}

/// Con el paquete `record`: AAC en .m4a, mono y a 16 kHz (de sobra para la voz y muy por debajo del
/// tope de 2 MB del servidor), con control de volumen y sin ruido de fondo, como la web.
class RecordVoiceCapture implements VoiceCapture {
  final _recorder = AudioRecorder();
  String? _path;

  @override
  Future<bool> permission() => _recorder.hasPermission();

  @override
  Future<Stream<double>> start() async {
    final dir = await getTemporaryDirectory();
    _path = '${dir.path}/rinde-dictado-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(
        sampleRate: 16000,
        numChannels: 1,
        bitRate: 32000,
        autoGain: true,
        noiseSuppress: true,
        echoCancel: true,
      ),
      path: _path!,
    );
    // dBFS (de -160 a 0) a 0..1: la voz normal queda entre 0,4 y 0,9.
    return _recorder
        .onAmplitudeChanged(const Duration(milliseconds: 100))
        .map((a) => ((a.current + 50) / 40).clamp(0.0, 1.0));
  }

  @override
  Future<(Uint8List, String)?> stop() async {
    final path = await _recorder.stop() ?? _path;
    if (path == null) return null;
    final file = File(path);
    if (!file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    unawaited(file.delete().then((_) {}, onError: (_) {}));
    return bytes.isEmpty ? null : (bytes, 'audio/mp4');
  }

  @override
  Future<void> cancel() async {
    await _recorder.cancel();
    final path = _path;
    if (path != null) unawaited(File(path).delete().then((_) {}, onError: (_) {}));
  }
}

/// Al cerrar la hoja: si seguía grabando, se descarta lo grabado y se suelta el micrófono.
final voiceCaptureProvider = Provider.autoDispose<VoiceCapture>((ref) {
  final capture = RecordVoiceCapture();
  ref.onDispose(
    () => unawaited(capture.cancel().catchError((Object _) {}).whenComplete(capture._recorder.dispose)),
  );
  return capture;
});
