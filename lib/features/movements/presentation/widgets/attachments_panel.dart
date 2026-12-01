import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/confirm_inline.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart' show RindeCard;
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_spinner.dart';
import '../../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../data/attachments_repository.dart';

/// Una foto de la cámara o de la galería, ya reducida a 1600 px y en JPG al 80 % como prepareUpload
/// de la web. null si la persona no eligió nada.
typedef PickPhoto = Future<({Uint8List bytes, String name})?> Function({required bool camera});

/// shortcut: si Android cierra la app mientras la cámara está abierta (poca memoria), la foto se
/// pierde; recuperarla con ImagePicker.retrieveLostData si pasa en teléfonos reales.
final pickPhotoProvider = Provider<PickPhoto>(
  (ref) => ({required bool camera}) async {
    final file = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 80,
    );
    if (file == null) return null;
    return (bytes: await file.readAsBytes(), name: photoName(file.name, camera: camera, now: DateTime.now()));
  },
);

/// Un PDF del selector de documentos del sistema (en Android no pide permisos). null si la persona no
/// eligió nada; [_PickError] si pesa más de [maxBytes].
typedef PickPdf = Future<({Uint8List bytes, String name})?> Function(int maxBytes);

final pickPdfProvider = Provider<PickPdf>(
  (ref) => (maxBytes) async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf']);
    if (file == null) return null;
    try {
      // El selector ya sabe el tamaño: un PDF enorme no se carga a memoria solo para rechazarlo.
      if ((await file.length() ?? 0) > maxBytes) {
        throw _PickError(ref.read(trProvider)('El archivo pesa más de 5 MB.'));
      }
      return (bytes: await file.readAsBytes(), name: file.name);
    } finally {
      // El selector deja una copia en la caché de la app: es un soporte de pago, no se queda ahí.
      unawaited(FilePicker.clearTemporaryFiles().then((_) {}, onError: (_) {}));
    }
  },
);

/// De dónde sale el soporte: «Tomar foto», «Galería» o «Subir PDF».
enum _Source { camera, gallery, pdf }

class _PickError implements Exception {
  const _PickError(this.message);
  final String message;
}

/// Elige el soporte y lo revisa antes de subirlo, con los textos de la web y del servidor: hasta 5 MB y,
/// si es un PDF, que lo sea de verdad. null si no eligió nada; [_PickError] con el texto si no sirve.
Future<({Uint8List bytes, String name})?> _pickChecked(WidgetRef ref, _Source source, int maxBytes) async {
  final t = ref.read(trProvider);
  final pdf = source == _Source.pdf;
  final ({Uint8List bytes, String name})? file;
  try {
    file = pdf
        ? await ref.read(pickPdfProvider)(maxBytes)
        : await ref.read(pickPhotoProvider)(camera: source == _Source.camera);
  } on _PickError {
    rethrow;
  } on Object {
    // Sin cámara, sin permiso para usarla o un archivo que no se pudo leer.
    throw _PickError(
      pdf ? t('No pudimos leer el archivo.') : t('No pudimos preparar la foto. Prueba con otra.'),
    );
  }
  if (file == null) return null;
  if (file.bytes.length > maxBytes) throw _PickError(t('El archivo pesa más de 5 MB.'));
  // Texto del servidor (UNSUPPORTED_FILE): el selector filtra por extensión, pero no todos le hacen caso.
  if (pdf && !isPdf(file.bytes)) throw _PickError(t('Solo se aceptan fotos (JPG, PNG, WebP) o PDF'));
  return file;
}

/// La cámara nombra la foto con un código («scaled_64c1b041-….jpg») y el selector de fotos de Android
/// con un número («1000461368.jpg»): esas se llaman por la hora, «foto-130412.jpg». Una de la galería
/// con nombre propio lo conserva, sin el «scaled_» que pone al reducirla.
String photoName(String original, {required bool camera, required DateTime now}) {
  final name = original.replaceFirst('scaled_', '');
  if (!camera && !RegExp(r'^\d+\.\w+$').hasMatch(name)) return name;
  String two(int n) => '$n'.padLeft(2, '0');
  return 'foto-${two(now.hour)}${two(now.minute)}${two(now.second)}.jpg';
}

/// formatSize de la web: «320 KB», «1,2 MB».
String formatSize(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB'
    : '${(bytes / 1024).round().clamp(1, 1024)} KB';

/// Soportes de pago de un movimiento (AttachmentsPanel.jsx, FT-0044): tomar una foto, elegirla de la
/// galería o subir un PDF, verlos y borrarlos. Si la cuenta no tiene los soportes activos, no se muestra
/// nada.
class AttachmentsPanel extends ConsumerStatefulWidget {
  const AttachmentsPanel({super.key, required this.movementId, this.framed = false});
  final String movementId;

  /// En su tarjeta (el detalle); sin ella, dentro del formulario de editar.
  final bool framed;

  @override
  ConsumerState<AttachmentsPanel> createState() => _AttachmentsPanelState();
}

class _AttachmentsPanelState extends ConsumerState<AttachmentsPanel> {
  AttachmentList? _data;
  bool _hidden = false;
  String? _loadError;
  bool _busy = false;
  String _message = '';
  String? _confirming;

  AttachmentsRepository get _repo => ref.read(attachmentsRepositoryProvider);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final data = await _repo.list(widget.movementId);
      if (mounted) setState(() => _data = data);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        if (e is ApiException && e.code == ApiCodes.featureDisabled) {
          _hidden = true;
        } else {
          _loadError = moneyErrorText(e, ref.read(trProvider));
        }
      });
    }
  }

  Future<void> _upload(_Source source) async {
    final t = ref.read(trProvider);
    // Ocupado desde antes de elegir, como al anotar: un segundo toque abriría otro selector.
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      final file = await _pickChecked(ref, source, _data!.maxBytes);
      if (file == null || !mounted) return;
      final created = await _repo.upload(widget.movementId, file.bytes, file.name);
      if (mounted) {
        setState(
          () => _data = (items: [..._data!.items, created], max: _data!.max, maxBytes: _data!.maxBytes),
        );
      }
    } on _PickError catch (e) {
      if (mounted) setState(() => _message = e.message);
    } on Object catch (e) {
      if (mounted) setState(() => _message = moneyErrorText(e, t));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(Attachment a) async {
    final t = ref.read(trProvider);
    setState(() => _message = '');
    Directory? folder;
    try {
      final bytes = await _repo.file(widget.movementId, a.id);
      if (!mounted) return;
      if (a.type.startsWith('image/')) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => _PhotoViewer(name: a.name, bytes: bytes),
          ),
        );
        return;
      }
      // La app no trae visor de PDF: lo abre el del teléfono desde la hoja de compartir.
      folder = await (await getTemporaryDirectory()).createTemp('rinde-soporte-');
      // «SCAN.PDF» de un escáner o del banco ya es un PDF: no se comparte como «SCAN.PDF.pdf».
      final name = a.name.toLowerCase().endsWith('.pdf') ? a.name : '${a.name}.pdf';
      final path = '${folder.path}${Platform.pathSeparator}$name';
      await File(path).writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(path, mimeType: a.type)]));
    } on Object catch (e) {
      if (mounted) setState(() => _message = moneyErrorText(e, t));
    } finally {
      unawaited(folder?.delete(recursive: true).then((_) {}, onError: (_) {}));
    }
  }

  Future<void> _remove(Attachment a) async {
    await _repo.delete(widget.movementId, a.id);
    if (mounted) {
      setState(() {
        _confirming = null;
        _data = (
          items: [..._data!.items.where((x) => x.id != a.id)],
          max: _data!.max,
          maxBytes: _data!.maxBytes,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final t = ref.watch(trProvider);
    final p = context.palette;
    final data = _data;
    final panel = Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RindeIcon(RindeIcons.paperclip, size: 16, color: p.ink),
              const SizedBox(width: RindeSpace.s2),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    t('Soportes'),
                    style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink),
                  ),
                ),
              ),
              if (data != null)
                Text(
                  '${data.items.length} ${t('de')} ${data.max}',
                  style: RindeType.small.copyWith(color: p.inkMuted),
                ),
            ],
          ),
          const SizedBox(height: RindeSpace.s3),
          if (data == null && _loadError == null)
            Center(
              child: Semantics(
                label: t('Cargando soportes'),
                child: RindeSpinner(color: p.inkPlaceholder),
              ),
            ),
          if (_loadError case final error?)
            Semantics(
              liveRegion: true,
              child: Text(error, style: RindeType.small.copyWith(color: p.negative)),
            ),
          if (data != null) ...[
            for (final a in data.items) ...[
              _row(a, t, p),
              if (_confirming == a.id)
                Padding(
                  padding: const EdgeInsets.only(top: RindeSpace.s2),
                  child: ConfirmInline(
                    startConfirming: true,
                    compact: true,
                    onCancel: () => setState(() => _confirming = null),
                    label: t('Borrar {name}', {'name': a.name}),
                    question: t('¿Borrar "{name}"?', {'name': a.name}),
                    confirmLabel: t('Sí, borrar'),
                    cancelLabel: t('No'),
                    onConfirm: () => _remove(a),
                    errorText: (e) => moneyErrorText(e, t),
                  ),
                ),
              const SizedBox(height: RindeSpace.s2),
            ],
            if (data.items.length < data.max) ...[
              const SizedBox(height: RindeSpace.s1),
              _PickButtons(busy: _busy, onPick: _upload),
            ],
            if (_message.isNotEmpty) ...[
              const SizedBox(height: RindeSpace.s2),
              Semantics(
                liveRegion: true,
                child: Text(_message, style: RindeType.small.copyWith(color: p.negative)),
              ),
            ],
            const SizedBox(height: RindeSpace.s3),
            Text(
              t('Solo tú puedes ver tus soportes. Se borran si eliminas el movimiento.'),
              style: RindeType.caption.copyWith(color: p.inkSubtle),
            ),
          ],
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s6),
      child: widget.framed ? RindeCard(child: panel) : panel,
    );
  }

  Widget _row(Attachment a, Tr t, RindePalette p) => Container(
    decoration: BoxDecoration(color: p.wash, borderRadius: RindeRadius.brXl),
    padding: const EdgeInsets.all(RindeSpace.s2),
    child: Row(
      children: [
        RindeIcon(a.type == 'application/pdf' ? RindeIcons.fileText : RindeIcons.image, color: p.brand),
        const SizedBox(width: RindeSpace.s3),
        Expanded(
          child: InkWell(
            onTap: () => _open(a),
            borderRadius: BorderRadius.circular(RindeRadius.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: RindeSpace.s1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: RindeType.small.w(FontWeight.w500).copyWith(color: p.ink),
                  ),
                  Text(
                    '${formatSize(a.size)} ${t('· Toca para verlo')}',
                    style: RindeType.caption.copyWith(color: p.inkMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: t('Borrar {name}', {'name': a.name}),
          onPressed: () => setState(() => _confirming = a.id),
          icon: RindeIcon(RindeIcons.trash2, size: 20, color: p.ink),
        ),
      ],
    ),
  );
}

/// La foto del soporte a pantalla completa; se acerca con dos dedos.
class _PhotoViewer extends ConsumerWidget {
  const _PhotoViewer({required this.name, required this.bytes});
  final String name;
  final Uint8List bytes;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      leading: IconButton(
        tooltip: ref.watch(trProvider)('Cerrar'),
        onPressed: () => Navigator.of(context).pop(),
        icon: const RindeIcon(RindeIcons.x, color: Colors.white),
      ),
    ),
    body: InteractiveViewer(
      maxScale: 5,
      child: Center(child: Image.memory(bytes, semanticLabel: name)),
    ),
  );
}

/// Una foto o un PDF elegido al anotar, que se sube cuando el movimiento ya tiene id.
typedef PendingFile = ({String id, Uint8List bytes, String name});

/// uploadPending de la web: sube uno tras otro y no lanza; los que fallan se nombran en el cierre.
Future<({int uploaded, List<String> failed})> uploadPending(
  AttachmentsRepository repo,
  String movementId,
  List<PendingFile> files,
) async {
  final failed = <String>[];
  for (final f in files) {
    try {
      await repo.upload(movementId, f.bytes, f.name);
    } on Object {
      failed.add(f.name);
    }
  }
  return (uploaded: files.length - failed.length, failed: failed);
}

/// attachedText de la web: «1 soporte adjunto.» o qué no se subió y dónde adjuntarlo.
String attachedText(({int uploaded, List<String> failed}) a, Tr t) {
  final ok = a.uploaded == 1
      ? t('1 soporte adjunto')
      : t('{uploaded} soportes adjuntos', {'uploaded': a.uploaded});
  if (a.failed.isEmpty) return '$ok.';
  final missing = a.failed.length == 1
      ? t('No se subió "{v1}"', {'v1': a.failed.first})
      : t('No se subieron {length} soportes', {'length': a.failed.length});
  return t('{v1}{missing}: adjúntalo desde el detalle del movimiento.', {
    'v1': a.uploaded > 0 ? '$ok. ' : '',
    'missing': missing,
  });
}

/// Si la cuenta puede adjuntar y los topes; null si no los tiene activos (o no se pudo saber).
final attachmentLimitsProvider = FutureProvider.autoDispose<({int max, int maxBytes})?>((ref) async {
  try {
    final l = await ref.watch(attachmentsRepositoryProvider).limits();
    return l.enabled ? (max: l.max, maxBytes: l.maxBytes) : null;
  } on Object {
    return null;
  }
});

/// AttachmentPicker.jsx: los soportes elegidos al anotar, con su miniatura, que se suben al guardar.
/// Sin soportes activos no se muestra.
class AttachmentPicker extends ConsumerStatefulWidget {
  const AttachmentPicker({super.key, required this.files, required this.onChanged});
  final List<PendingFile> files;
  final ValueChanged<List<PendingFile>> onChanged;

  @override
  ConsumerState<AttachmentPicker> createState() => _AttachmentPickerState();
}

class _AttachmentPickerState extends ConsumerState<AttachmentPicker> {
  bool _busy = false;
  String _message = '';
  var _next = 0;

  Future<void> _pick(({int max, int maxBytes}) limits, _Source source) async {
    setState(() {
      _busy = true;
      _message = '';
    });
    try {
      final file = await _pickChecked(ref, source, limits.maxBytes);
      if (file == null || !mounted) return;
      widget.onChanged([...widget.files, (id: 'f${_next++}', bytes: file.bytes, name: file.name)]);
    } on _PickError catch (e) {
      if (mounted) setState(() => _message = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final limits = ref.watch(attachmentLimitsProvider).value;
    if (limits == null) return const SizedBox.shrink();
    final t = ref.watch(trProvider);
    final p = context.palette;
    final files = widget.files;
    return Padding(
      padding: const EdgeInsets.only(top: RindeSpace.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              RindeIcon(RindeIcons.paperclip, size: 16, color: p.brand),
              const SizedBox(width: RindeSpace.s2),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '${t('Soportes')} '),
                      TextSpan(
                        text: t('(opcional)'),
                        style: TextStyle(color: p.inkSubtle, fontWeight: FontWeight.w400),
                      ),
                    ],
                  ),
                  style: RindeType.label.copyWith(color: p.ink),
                ),
              ),
              if (files.isNotEmpty)
                Text(
                  '${files.length} ${t('de')} ${limits.max}',
                  style: RindeType.small.copyWith(color: p.inkMuted),
                ),
            ],
          ),
          const SizedBox(height: RindeSpace.s2),
          for (final f in files) ...[
            Container(
              decoration: BoxDecoration(color: p.wash, borderRadius: RindeRadius.brXl),
              padding: const EdgeInsets.all(RindeSpace.s2),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(RindeRadius.sm),
                    child: isPdf(f.bytes)
                        ? Container(
                            width: 40,
                            height: 40,
                            color: p.brandSoft,
                            alignment: Alignment.center,
                            child: RindeIcon(RindeIcons.fileText, color: p.brand),
                          )
                        : Image.memory(
                            f.bytes,
                            width: 40,
                            height: 40,
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                          ),
                  ),
                  const SizedBox(width: RindeSpace.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          f.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: RindeType.small.w(FontWeight.w500).copyWith(color: p.ink),
                        ),
                        Text(
                          '${formatSize(f.bytes.length)} ${t('· Se sube al guardar')}',
                          style: RindeType.caption.copyWith(color: p.inkMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: t('Quitar {name}', {'name': f.name}),
                    onPressed: () => widget.onChanged([...files.where((o) => o.id != f.id)]),
                    icon: RindeIcon(RindeIcons.x, size: 20, color: p.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(height: RindeSpace.s2),
          ],
          if (files.length < limits.max) _PickButtons(busy: _busy, onPick: (source) => _pick(limits, source)),
          if (_message.isNotEmpty) ...[
            const SizedBox(height: RindeSpace.s2),
            Semantics(
              liveRegion: true,
              child: Text(_message, style: RindeType.small.copyWith(color: p.negative)),
            ),
          ],
          if (files.isEmpty) ...[
            const SizedBox(height: RindeSpace.s2),
            Text(
              '${t('Foto de la factura o PDF, hasta')} ${limits.max} ${t('y de 5 MB cada uno.')}',
              style: RindeType.caption.copyWith(color: p.inkSubtle),
            ),
          ],
        ],
      ),
    );
  }
}

/// «Tomar foto» y «Galería» en dos mitades iguales (grid-cols-2 de la web) y «Subir PDF» debajo. Si
/// las dos primeras no caben lado a lado sin partir el texto (la tarjeta del detalle en un teléfono de
/// 360 dp), van una debajo de la otra.
class _PickButtons extends ConsumerWidget {
  const _PickButtons({required this.busy, required this.onPick});
  final bool busy;
  final void Function(_Source source) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final ink = context.palette.ink;
    final camera = RindeButton(
      label: t('Tomar foto'),
      variant: RindeButtonVariant.outline,
      size: RindeButtonSize.md,
      loading: busy,
      leading: RindeIcon(RindeIcons.camera, size: 18, color: ink),
      onPressed: busy ? null : () => onPick(_Source.camera),
    );
    final gallery = RindeButton(
      // TEXTO NUEVO: la web dice «Subir archivo» (fotos o PDF); aquí son «Galería» y «Subir PDF».
      label: t('Galería'),
      variant: RindeButtonVariant.outline,
      size: RindeButtonSize.md,
      leading: RindeIcon(RindeIcons.image, size: 18, color: ink),
      onPressed: busy ? null : () => onPick(_Source.gallery),
    );
    final pdf = RindeButton(
      // TEXTO NUEVO.
      label: t('Subir PDF'),
      variant: RindeButtonVariant.outline,
      size: RindeButtonSize.md,
      leading: RindeIcon(RindeIcons.fileText, size: 18, color: ink),
      onPressed: busy ? null : () => onPick(_Source.pdf),
    );
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: RindeSpace.s2,
        children: [
          if (constraints.maxWidth < 320) ...[
            camera,
            gallery,
          ] else
            Row(
              spacing: RindeSpace.s2,
              children: [
                Expanded(child: camera),
                Expanded(child: gallery),
              ],
            ),
          pdf,
        ],
      ),
    );
  }
}
