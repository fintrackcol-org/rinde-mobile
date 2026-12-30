import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart';
import '../data/rin_prefs.dart';
import '../domain/rin_home_offer.dart';

/// Lo que Rin ofrece en el Inicio; null es «nada que mostrar».
final rinHomeOfferProvider = Provider<RinHomeOffer?>((ref) => null);

/// Si la persona silenció a Rin en el Inicio (fila E1 de B10-2). null: todavía no se ha leído. Mientras
/// tanto Rin ni saluda ni ofrece nada, para que no alcance a salir ante quien lo apagó.
///
/// La demostración no lo guarda, como el tema: dura lo que su sesión.
class RinMuted extends Notifier<bool?> {
  @override
  bool? build() {
    final account = ref.watch(accountProvider);
    if (account == null || account.local) return false;
    unawaited(_load(account));
    return null;
  }

  Future<void> _load(Session account) async {
    final muted = await ref.read(rinPrefsProvider).muted(account.user.id);
    // Una lectura tardía no pisa lo que ya se eligió ni lo de otra cuenta.
    if (!ref.mounted || ref.read(accountProvider) != account || state != null) return;
    state = muted;
  }

  /// No registra ningún evento: `rin_muted` no está en el catálogo (`fintrack/ml/docs/catalogo_eventos.md`).
  Future<void> set(bool muted) async {
    final account = ref.read(accountProvider);
    state = muted;
    if (account == null || account.local) return;
    await ref.read(rinPrefsProvider).setMuted(account.user.id, muted);
  }
}

final rinMutedProvider = NotifierProvider<RinMuted, bool?>(RinMuted.new);
