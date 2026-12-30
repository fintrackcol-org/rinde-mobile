import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../../core/storage/session_storage.dart';
import '../../account/data/data_consent_store.dart';
import '../../movements/application/movement_saver.dart' show securePendingStore;
import '../../movements/data/json_list_store.dart';
import '../../onboarding/data/draft_store.dart';

/// La primera vez que la app abre después de instalarse borra lo que un invitado dejó en el llavero: en iPhone
/// el llavero sobrevive a desinstalar (contrato B04-1, A4). La marca es un archivo de la app, que sí se va con
/// ella; al actualizar sigue ahí y no se borra nada. No toca la sesión de una cuenta ni un borrador que ya
/// tenga dueño; lo que se apartó por dañado sí se va. Quien guarde algo más del invitado lo agrega aquí.
Future<void> forgetGuestAfterReinstall({
  Future<Directory> Function() folder = getApplicationSupportDirectory,
  DraftStore drafts = const SecureDraftStore(),
  JsonListStore queue = securePendingStore,
  DataConsentStore consent = const SecureDataConsentStore(),
  SessionStorage? sessions,
}) async {
  try {
    final mark = File('${(await folder()).path}/rinde-instalada');
    if (await mark.exists()) return;
    // Primero la marca: si no se puede escribir, no se borra, o cada apertura se llevaría lo del invitado.
    await mark.create(recursive: true);
    final session = sessions ?? SecureSessionStorage();
    if ((await session.read())?.guest ?? false) await session.clear();
    final draft = await drafts.read(anonDraftId);
    final owned = switch (draft) {
      {'claim': {'userId': String _}} => true,
      _ => false,
    };
    final gone = await [
      drafts.clearDamaged(anonDraftId, withQueues: true),
      if (!owned) ...[drafts.clear(anonDraftId), queue.clear(anonDraftId)],
    ].wait;
    await consent.clearRegistered();
    // El llavero no dejó (p. ej. teléfono bloqueado): se intenta otra vez en la próxima apertura.
    if (gone.contains(false)) await mark.delete();
  } catch (_) {
    // Nada de esto impide abrir la app.
  }
}

/// Lo que se respondió sin cuenta vence a los 30 días de la última edición (contrato B04-1, A3). Si hay
/// movimientos anotados o una meta, o ya tiene dueño, no vence. Tampoco lo que no se puede leer: ahí puede
/// haber algo de eso.
Future<void> forgetOldGuestDraft({
  DraftStore drafts = const SecureDraftStore(),
  JsonListStore queue = securePendingStore,
  DateTime Function() now = DateTime.now,
}) async {
  final draft = await drafts.read(anonDraftId);
  if (draft is! Map) return;
  final edited = DateTime.tryParse('${draft['updatedAt']}');
  if (edited == null || now().difference(edited) < const Duration(days: 30)) return;
  if (draft['goal'] != null || draft['claim'] != null) return;
  if ((await queue.read(anonDraftId))?.isEmpty ?? false) await drafts.clear(anonDraftId);
}
