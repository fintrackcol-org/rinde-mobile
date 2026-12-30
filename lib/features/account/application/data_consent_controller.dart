import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/network/api_exception.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_models.dart';
import '../../auth/data/auth_repository.dart';
import '../../home/application/home_providers.dart' show clockProvider;
import '../data/account_repository.dart';
import '../data/data_consent_store.dart';
import '../domain/data_consent_text.dart';

/// El permiso «Ayúdanos a mejorar Rinde» de quien está dentro.
class DataConsentState {
  const DataConsentState({
    this.ready = false,
    this.granted = false,
    this.revision = '0',
    this.withdrawal,
    this.conflict = false,
    this.busy = false,
    this.readError,
  });

  /// Ya se leyó el perfil: antes no se sabe qué se estaría cambiando.
  final bool ready;

  /// Lo que vale según el servidor.
  final bool granted;
  final String revision;

  /// Lo apagó en este teléfono y el servidor no lo ha confirmado: la revisión sobre la que se pidió.
  final String? withdrawal;

  /// Hay un retiro pendiente, pero después se encendió en otro lado: se pregunta.
  final bool conflict;
  final bool busy;

  /// Por qué no se ha podido leer. Solo antes de [ready]: después vale lo último que se leyó.
  final Object? readError;

  /// Lo que se ve y lo que obedece la analítica: un retiro pendiente gana, diga lo que diga el servidor.
  bool get on => granted && withdrawal == null;

  DataConsentState _with({
    bool? busy,
    String? Function()? withdrawal,
    bool? conflict,
    Object? Function()? readError,
  }) => DataConsentState(
    ready: ready,
    granted: granted,
    revision: revision,
    withdrawal: withdrawal == null ? this.withdrawal : withdrawal(),
    conflict: conflict ?? this.conflict,
    busy: busy ?? this.busy,
    readError: readError == null ? this.readError : readError(),
  );
}

/// Lee, da y retira el permiso (contrato E0-15 V1.1 §5) y es el único que enciende la analítica: al abrir y
/// al volver a la app, después de leer el perfil. RindeApp lo mantiene vivo.
class DataConsentController extends Notifier<DataConsentState> {
  /// La sesión de la analítica al entrar esta cuenta: una respuesta de la anterior no la enciende.
  int _analytics = 0;

  /// Si ya se miró en el llavero si hay un retiro pendiente. Sin saberlo no se enciende nada.
  bool _marksRead = false;

  Future<void>? _reading;

  /// Sube cada vez que se vuelve a la app: lo que se pidió antes de salir ya no dice si se puede encender.
  int _visit = 0;

  DataConsentStore get _store => ref.read(dataConsentStoreProvider);

  @override
  DataConsentState build() {
    final account = ref.watch(accountProvider);
    _analytics = ref.read(analyticsProvider).session;
    _marksRead = false;
    _reading = null;
    if (account == null || account.guest) return const DataConsentState();
    final lifecycle = AppLifecycleListener(
      onResume: () {
        _visit++;
        _reading = null;
        unawaited(refresh());
      },
    );
    ref.onDispose(lifecycle.dispose);
    ref.listen(profileProvider(account), (_, next) {
      if (next.isLoading) return;
      if (next case AsyncData(:final value)) unawaited(_apply(account, value));
      if (next case AsyncError(:final error)) unawaited(_unread(account, error));
    }, fireImmediately: true);
    // Entrar con otro correo descarta lo que se marcó al registrarse, llegue o no al Inicio.
    if (!account.demo) unawaited(registered());
    return const DataConsentState();
  }

  bool _live(Session account) => ref.mounted && ref.read(accountProvider) == account;

  /// Vuelve a leer el perfil: al volver a la app, y para confirmar un retiro pendiente.
  Future<void> refresh() {
    final account = ref.read(accountProvider);
    if (account == null || account.local) return Future.value();
    if (_reading case final reading?) return reading;
    late final Future<void> mine;
    mine = _read(account).whenComplete(() {
      if (identical(_reading, mine)) _reading = null;
    });
    return _reading = mine;
  }

  Future<void> _read(Session account, {bool resend = true}) async {
    final visit = _visit;
    if (state.readError != null) state = state._with(readError: () => null);
    try {
      final profile = await ref.read(authRepositoryProvider).me();
      if (visit == _visit) await _apply(account, profile, resend: resend);
    } catch (e) {
      // Sin red: sigue como estaba. La analítica no se enciende sin leerlo.
      if (visit == _visit) await _unread(account, e);
    }
  }

  Future<void> _unread(Session account, Object error) async {
    // Puede llegar mientras el proveedor todavía se construye.
    await null;
    if (_live(account) && !state.ready) state = state._with(readError: () => error);
  }

  Future<void> _apply(Session account, UserProfile profile, {bool resend = true}) async {
    // Puede llegar mientras el proveedor todavía se construye.
    await null;
    if (!_live(account)) return;
    if (!_marksRead) {
      final String? saved;
      try {
        saved = await _store.readWithdrawal(account.user.id);
      } catch (e) {
        return _unread(account, e);
      }
      if (!_live(account)) return;
      if (!_marksRead) {
        _marksRead = true;
        // Lo que se tocó mientras se leía es más nuevo.
        if (state.withdrawal == null) state = state._with(withdrawal: () => saved);
      }
    }
    // Una respuesta vieja (el número solo sube) no pisa lo que ya se sabe.
    if (_number(profile.dataConsentRevision) < _number(state.revision)) return;

    var withdrawal = state.withdrawal;
    final same = withdrawal == profile.dataConsentRevision;
    if (withdrawal != null && !same && !profile.dataConsent && !state.busy) {
      // Ya está apagado en el servidor (o la respuesta del retiro se perdió): no queda nada pendiente.
      withdrawal = null;
      unawaited(_store.clearWithdrawal(account.user.id));
    }
    state = DataConsentState(
      ready: true,
      granted: profile.dataConsent,
      revision: profile.dataConsentRevision,
      withdrawal: withdrawal,
      conflict: withdrawal != null && !same && !state.busy,
      busy: state.busy,
    );
    unawaited(ref.read(analyticsProvider).setEnabled(state.on, session: _analytics));
    if (withdrawal != null && same && resend && !state.busy) await _sendWithdrawal(account);
  }

  static BigInt _number(String revision) => BigInt.tryParse(revision) ?? BigInt.zero;

  /// Encender desde Cuenta. La analítica espera al 200 y obedece lo que responda. Lanza si no se pudo.
  Future<void> turnOn(ConsentText text) async {
    final account = ref.read(accountProvider);
    if (account == null || state.busy || !state.ready) return;
    state = state._with(busy: true);
    try {
      final profile = await ref
          .read(accountRepositoryProvider)
          .saveDataConsent(
            DataConsentChange.grant(
              version: text.version,
              locale: text.locale,
              source: 'cuenta',
              expectedRevision: state.revision,
            ),
          );
      if (!_live(account)) return;
      await _forgetWithdrawal(account);
      if (!_live(account)) return;
      state = state._with(busy: false);
      await _apply(account, profile);
    } catch (_) {
      if (_live(account)) {
        state = state._with(busy: false);
        // Un 409 o una respuesta perdida: se muestra lo que haya de verdad. Nunca se reenvía solo.
        await _read(account, resend: false);
        // Sí quedó encendido y solo se perdió la respuesta: no es un error.
        if (_live(account) && state.on) return;
      }
      rethrow;
    }
  }

  /// Apagar desde Cuenta, o «Apagarlo también». Apaga la analítica antes de tocar el llavero o la red. No
  /// lanza: si no se pudo confirmar, queda [DataConsentState.withdrawal].
  Future<void> turnOff() async {
    unawaited(ref.read(analyticsProvider).setEnabled(false));
    final account = ref.read(accountProvider);
    if (account == null || state.busy) return;
    final revision = state.revision;
    state = state._with(withdrawal: () => revision, conflict: false, busy: true);
    await _store.writeWithdrawal(account.user.id, revision);
    if (_live(account)) await _sendWithdrawal(account);
  }

  Future<void> _sendWithdrawal(Session account) async {
    final revision = state.withdrawal!;
    state = state._with(busy: true);
    try {
      final profile = await ref
          .read(accountRepositoryProvider)
          .saveDataConsent(DataConsentChange.withdraw(expectedRevision: revision));
      if (!_live(account)) return;
      state = state._with(busy: false);
      // Primero lo que respondió el servidor: sin el retiro y con el permiso viejo se vería encendido.
      await _apply(account, profile, resend: false);
      if (_live(account)) await _forgetWithdrawal(account);
    } catch (e) {
      if (!_live(account)) return;
      state = state._with(busy: false);
      if (e is ApiException && e.status == 409) await _read(account, resend: false);
    }
  }

  /// «Dejarlo encendido»: el retiro pendiente se olvida y vale lo que diga el servidor.
  Future<void> keepOn() async {
    final account = ref.read(accountProvider);
    if (account == null || !state.conflict) return;
    await _forgetWithdrawal(account);
    if (_live(account)) unawaited(ref.read(analyticsProvider).setEnabled(state.on, session: _analytics));
  }

  Future<void> _forgetWithdrawal(Session account) async {
    state = state._with(withdrawal: () => null, conflict: false);
    await _store.clearWithdrawal(account.user.id);
  }

  /// Lo que se marcó al registrarse con este correo, si todavía hay que confirmarlo. Lo de otro correo, lo
  /// vencido y lo que ya no se ofrece se borra sin subir nada.
  Future<RegisteredConsent?> registered() async {
    // También se llama mientras el proveedor se construye.
    await null;
    if (!ref.mounted) return null;
    final account = ref.read(accountProvider);
    if (account == null || account.local) return null;
    final RegisteredConsent? saved;
    try {
      saved = await _store.readRegistered();
    } catch (_) {
      return null;
    }
    if (saved == null || !_live(account)) return null;
    final mine = saved.email.trim().toLowerCase() == account.user.email.trim().toLowerCase();
    final alive = ref.read(clockProvider)().isBefore(saved.expires);
    // Con historial, el servidor ignora lo del registro (R12): no se pregunta en vano.
    final decided = state.ready && state.revision != '0';
    if (mine && alive && !decided && ref.read(consentTextProvider) != null) return saved;
    await _store.clearRegistered();
    return null;
  }

  Future<void> forgetRegistered() => _store.clearRegistered();

  /// «Continuar» con la casilla marcada en la hoja de confirmación. Lanza solo si la persona puede volver a
  /// intentarlo; un texto que ya no es el vigente termina sin permiso y sin error (§5.3).
  Future<void> confirmRegistered(ConsentText text) async {
    final account = ref.read(accountProvider);
    if (account == null) return;
    try {
      final profile = await ref
          .read(accountRepositoryProvider)
          .saveDataConsent(
            DataConsentChange.grant(version: text.version, locale: text.locale, source: 'registro'),
          );
      await _apply(account, profile);
    } catch (e) {
      if (!_live(account)) return;
      // La respuesta pudo perderse: antes de ofrecer otro intento se mira si ya quedó.
      await _read(account);
      if (e is ApiException &&
          const {ApiCodes.consentOutdated, ApiCodes.consentUnavailable}.contains(e.code)) {
        return;
      }
      if (!state.granted) rethrow;
    }
  }
}

final dataConsentProvider = NotifierProvider<DataConsentController, DataConsentState>(
  DataConsentController.new,
);
