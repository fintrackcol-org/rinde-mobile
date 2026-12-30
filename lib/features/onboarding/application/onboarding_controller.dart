import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/tr.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/region/region.dart';
import '../../../core/region/region_provider.dart';
import '../../auth/application/session_controller.dart';
import '../data/draft_store.dart';
import '../data/onboarding_repository.dart';
import 'guest_plan_provider.dart';
import '../domain/commitments.dart';
import '../domain/guest_plan.dart';
import '../domain/income_sources.dart';
import '../domain/onboarding_draft.dart';
import '../domain/onboarding_flow.dart';
import '../../home/application/home_providers.dart' show clockProvider;
import '../../home/data/home_models.dart' show readMoney;
import '../../money/application/money_providers.dart' show afterMoneyChange;

import 'dart:math' as math;

/// Qué está guardando ahora (bloquea Atrás, Omitir y el botón principal).
enum OnboardingBusy { region, finishing, later }

/// Cómo terminó. Se distingue lo que confirmó el servidor de lo que solo simuló la demostración.
enum OnboardingOutcome {
  /// GUARDADO REMOTO confirmado por el servidor.
  saved,

  /// «Ahora no» confirmado por el servidor.
  skipped,

  /// MODO DEMOSTRACIÓN: terminó, pero nada llegó a ningún servidor.
  demoSaved,
  demoSkipped,

  /// Sin cuenta: las respuestas quedaron SOLO en el dispositivo; la cuenta se pide a continuación.
  savedLocally,
}

/// Texto para mostrar: clave en español + variables (se traduce al dibujar), o un mensaje del
/// servidor que ya viene en el idioma pedido.
class OnboardingMessage {
  const OnboardingMessage(this.text, {this.vars = const {}});
  final String text;
  final Map<String, Object> vars;

  String resolve(Tr t) => t(text, vars);
}

class OnboardingState {
  const OnboardingState({
    required this.mode,
    required this.draft,
    this.ready = false,
    this.direction = 1,
    this.busy,
    this.error,
    this.errorItemKey,
    this.returnTo,
    this.outcome,
    this.alreadyDone = false,
    this.damaged = false,
    this.isDemo = false,
    this.userName,
  });

  final OnboardingMode mode;
  final OnboardingDraft draft;

  /// El borrador ya se leyó del dispositivo.
  final bool ready;

  /// 1 = avanzando, -1 = volviendo (para la transición).
  final int direction;
  final OnboardingBusy? busy;
  final OnboardingMessage? error;

  /// Pago con el problema (para resaltarlo y llevar el foco).
  final String? errorItemKey;

  /// Está corrigiendo una respuesta: al terminar vuelve a este paso (el resumen o el resultado).
  final int? returnTo;
  final OnboardingOutcome? outcome;

  /// El servidor dice que ya hizo la bienvenida: no se repite (la web sí la repite, deuda D-01).
  final bool alreadyDone;

  /// Lo que había guardado no se pudo abrir: se avisa antes de empezar en blanco (contrato B04-1, A2).
  final bool damaged;
  final bool isDemo;
  final String? userName;

  int get position => draft.position;

  /// Los pasos de esta persona, en orden (sin el saludo).
  List<int> get order => OnboardingSteps.order(mode, draft.improveFirst);
  int get step => order.indexOf(position) + 1;
  int get total => order.length;

  /// Los pagos salieron en la etapa 1: se muestran sin edición (ver OnboardingDraft.sentCommitments).
  bool get paymentsLocked => draft.sentCommitments != null;

  /// El servidor los tiene; mientras esté en duda no se dice que quedaron guardados.
  bool get paymentsSaved => paymentsLocked && draft.welcomeConfirmed;

  OnboardingState copyWith({
    OnboardingDraft? draft,
    bool? ready,
    int? direction,
    OnboardingBusy? Function()? busy,
    OnboardingMessage? Function()? error,
    String? Function()? errorItemKey,
    int? Function()? returnTo,
    OnboardingOutcome? Function()? outcome,
    bool? alreadyDone,
    bool? damaged,
  }) => OnboardingState(
    mode: mode,
    draft: draft ?? this.draft,
    ready: ready ?? this.ready,
    direction: direction ?? this.direction,
    busy: busy != null ? busy() : this.busy,
    error: error != null ? error() : this.error,
    errorItemKey: errorItemKey != null ? errorItemKey() : this.errorItemKey,
    returnTo: returnTo != null ? returnTo() : this.returnTo,
    outcome: outcome != null ? outcome() : this.outcome,
    alreadyDone: alreadyDone ?? this.alreadyDone,
    damaged: damaged ?? this.damaged,
    isDemo: isDemo,
    userName: userName,
  );
}

/// Idiomas del sistema (para sugerir el país). Se puede reemplazar en pruebas.
final systemLocalesProvider = Provider<List<Locale>>(
  (ref) => WidgetsBinding.instance.platformDispatcher.locales,
);

/// Tiempo de espera antes de escribir el borrador (evita escribir en cada tecla).
const draftWriteDelay = Duration(milliseconds: 300);

class OnboardingController extends Notifier<OnboardingState> {
  OnboardingController(this.mode);
  final OnboardingMode mode;

  Timer? _writeTimer;
  bool _disposed = false;
  late String _userId;

  /// Sin sesión: nada va al servidor; las respuestas quedan en el dispositivo hasta crear la cuenta.
  bool get _anon => _userId == anonDraftId;

  /// Sin cuenta y con el cálculo conectado: las preguntas terminan en el resumen, no en el registro.
  bool get _hasPlan => mode == OnboardingMode.guest && ref.read(guestPlanEnabledProvider);

  // Se toman al construir: después de cerrarse la pantalla, `ref` y `state` ya no se pueden usar
  // (Riverpod 3), pero una respuesta del servidor que llega tarde igual debe borrar el borrador.
  late OnboardingRepository _repo;
  late DraftStore _store;
  late ProviderContainer _container;

  /// Borrador aún no escrito en el dispositivo (se escribe al cerrar sin tocar `ref` ni `state`).
  Map<String, dynamic>? _pending;

  @override
  OnboardingState build() {
    final session = ref.read(sessionControllerProvider).value?.session;
    _userId = session?.user.id ?? anonDraftId;
    _repo = ref.read(onboardingRepositoryProvider);
    _store = ref.read(draftStoreProvider);
    _container = ref.container;
    final store = _store;
    final userId = _userId;
    ref.onDispose(() {
      _disposed = true;
      _writeTimer?.cancel();
      // Lo pendiente se escribe aunque la pantalla se cierre.
      final pending = _pending;
      _pending = null;
      if (pending != null) unawaited(store.write(userId, pending));
    });
    final suggested = suggestCountry(ref.read(systemLocalesProvider));
    if (mode == OnboardingMode.questions) {
      // El idioma de la cuenta puede llegar con las preguntas abiertas: las sugerencias marcadas lo
      // siguen, o se agregaría dos veces el mismo pago con dos nombres.
      ref.listen(appRegionProvider.select((r) => r.language), (_, language) {
        final draft = state.draft;
        if (!state.ready || state.busy != null) return; // guardando: no se escribe sobre la marca
        if (draft.sentCommitments != null || draft.language == language) return;
        _setDraft(draft.copyWith(language: language, items: _relabel(draft, language)));
      });
    }
    unawaited(_load(suggested));
    return OnboardingState(
      mode: mode,
      draft: _freshDraft(suggested),
      isDemo: session?.demo ?? false,
      userName: _firstName(session?.user.name, session?.user.email),
    );
  }

  /// Borrador nuevo, en el idioma en que ya se ve la app: el país sugerido no lo cambia hasta que la
  /// persona elija un país. En «solo las preguntas» no hay paso de País: se queda la región de la cuenta.
  /// Sin cuenta tampoco lo hay: el país es el sugerido.
  OnboardingDraft _freshDraft(String suggested) {
    final region = ref.read(appRegionProvider);
    return OnboardingDraft.fresh(mode == OnboardingMode.questions ? region.country : suggested).copyWith(
      language: region.language,
      position: mode == OnboardingMode.full ? null : OnboardingSteps.order(mode, null).first,
    );
  }

  void _previewLanguage(OnboardingDraft draft) => ref
      .read(displayLanguageProvider.notifier)
      .preview(mode == OnboardingMode.questions ? ref.read(appRegionProvider).language : draft.language);

  /// Al abrir se pudo leer un borrador. Sin eso no se borra nada: pudo fallar el llavero.
  bool _hadDraft = false;

  /// No se pudo leer el borrador: no se escribe encima solo. Un envío sí anota su marca.
  bool _unreadable = false;

  /// Con los pagos ya enviados y en duda, tocó «Lo reviso después»: no se reenvían. No se deduce de
  /// `paymentsReviewed`, que pudo quedar en false antes de enviarlos: así se perderían.
  bool _leaveSentPayments = false;

  /// El objetivo que llegó antes de terminar de leer el borrador.
  String? _improveFirst;

  Future<void> _load(String suggested) async {
    var raw = await _store.read(_userId);
    final damaged = await _store.hasDamaged(_userId);
    if (_disposed) return;
    var adopted = false;
    if (raw == null && !_anon && mode == OnboardingMode.full && !state.isDemo) {
      // Primer ingreso tras responder sin cuenta: el borrador anónimo pasa a esta cuenta y se retoma.
      final anon = await _store.read(anonDraftId);
      if (_disposed) return;
      if (anon is Map<String, dynamic>) {
        raw = anon;
        adopted = true;
        // Sin la copia escrita, el del invitado sigue siendo el único: no se borra.
        if (await _store.write(_userId, anon)) await _store.clear(anonDraftId);
      }
    }
    _unreadable = raw == draftUnreadable;
    _hadDraft = raw != null && !_unreadable;
    var draft = !_hadDraft
        ? _freshDraft(suggested)
        : OnboardingDraft.fromJson(raw, suggestedCountry: suggested);
    if (adopted) {
      // No se retoma en Pagos: si la región elegida sin cuenta difiere de la de la cuenta, «Seguir» en
      // País la guarda (PATCH); si no, se ve y confirma el saldo antes de enviarlo. Sin cuenta los montos
      // van en pesos colombianos (B04-1 §4.4): con una cuenta en otra moneda también se pasa por País.
      // Si iba antes del saldo sigue donde iba, para no saltarse preguntas.
      final region = ref.read(appRegionProvider);
      final order = OnboardingSteps.order(mode, draft.improveFirst);
      final at = order.indexOf(draft.position);
      draft = draft.copyWith(
        position:
            draft.country != region.country ||
                draft.language != region.language ||
                region.currency != kDefaultRegion.currency
            ? OnboardingSteps.country
            : at >= order.indexOf(OnboardingSteps.enough) && at < order.indexOf(OnboardingSteps.balance)
            ? draft.position
            : OnboardingSteps.balance,
      );
    }
    // Un paso que este modo no tiene (País o la gira, sin cuenta) cae en su primera pregunta.
    final steps = OnboardingSteps.order(mode, draft.improveFirst);
    if (OnboardingSteps.isPlan(draft.position)) {
      // El resumen es solo sin cuenta: en otro modo, o apagado, cae en la última pregunta.
      if (!_hasPlan) draft = draft.copyWith(position: steps.last);
    } else if (mode != OnboardingMode.full && !steps.contains(draft.position)) {
      draft = draft.copyWith(position: steps.first);
    }
    if (mode == OnboardingMode.guest) {
      // Sin cuenta no se pregunta el país: todo va en pesos colombianos (contrato B04-1 §4.4, R-M1). No se
      // guarda: es solo para esta vez.
      final region = kDefaultRegion.copyLanguage(ref.read(appRegionProvider).language);
      await ref.read(appRegionProvider.notifier).set(region, persist: false);
      if (_disposed) return;
    }
    if (mode == OnboardingMode.questions) {
      // Aquí se ve el idioma de la cuenta: un borrador escrito en otro se pasa a ese, para que las
      // sugerencias sigan marcadas y no se dupliquen.
      final language = ref.read(appRegionProvider).language;
      if (draft.sentCommitments == null && draft.language != language) {
        draft = draft.copyWith(language: language, items: _relabel(draft, language));
      }
    }
    state = state.copyWith(draft: draft, ready: true, damaged: damaged);
    _previewLanguage(draft);
    setImproveFirst(_improveFirst);
    unawaited(_loadStatus());
  }

  /// Propuesta de saldo y guarda de «ya la hizo». Si falla (sin red), se sigue sin ellas.
  Future<void> _loadStatus() async {
    if (_anon) return;
    try {
      final status = await ref.read(welcomeStatusProvider(ref.read(accountProvider)).future);
      // Si ya está guardando, escribir aquí pisaría la marca de lo que va en camino.
      if (_disposed || state.busy != null) return;
      if (status.welcomeDone) {
        // La etapa 1 se envió y falta terminar. Saldo y pagos se comprueban por separado: los pagos que
        // están quedan guardados; un saldo distinto se le muestra a la persona antes de pisarlo.
        final draft = state.draft;
        if (draft.sentWelcome case final mark?) {
          final payments = draft.sentCommitments;
          final balance = _sentBalance(mark);
          final balanceSaved =
              balance == null || balance == status.balance || balance == draft.confirmedBalance;
          final confirmed =
              draft.welcomeConfirmed ||
              (_hasPayments(status, payments) && (balanceSaved || payments != null));
          final next = draft.copyWith(
            position: balanceSaved ? OnboardingSteps.payments : OnboardingSteps.balance,
            welcomeConfirmed: confirmed,
            // Saldo sin comprobar: la marca no puede igualar la huella, o no se volvería a enviar.
            sentWelcome: balanceSaved ? null : () => _asEdited(mark),
          );
          if (next.position != state.position ||
              next.welcomeConfirmed != draft.welcomeConfirmed ||
              next.sentWelcome != mark) {
            _setDraft(next);
          }
          return;
        }
        // Ya la hizo (quizás en otro dispositivo): este borrador ya no sirve.
        _writeTimer?.cancel();
        _pending = null;
        if (_hadDraft) {
          await _store.clear(_userId);
        } else {
          // No se borra lo que no se leyó; y sin esto la entrada lo devolvería aquí una y otra vez.
          ref.read(resumeDeferredProvider.notifier).defer();
        }
        if (_disposed) return;
        _refreshEntry();
        state = state.copyWith(alreadyDone: true);
        return;
      }
      final proposal = status.balanceProposal;
      // Pasado el Saldo, vacío es una respuesta: la propuesta viajaría sin que nadie la viera.
      final beforeOrAtBalance = state.step <= state.order.indexOf(OnboardingSteps.balance) + 1;
      if (proposal != null && state.draft.balance.isEmpty && beforeOrAtBalance) {
        _setDraft(state.draft.copyWith(balance: proposal.toString()));
      }
    } catch (_) {}
  }

  // ── Borrador ──────────────────────────────────────────────────────────────

  void _setDraft(OnboardingDraft draft, {bool clearError = false}) {
    state = state.copyWith(
      draft: draft,
      error: clearError ? () => null : null,
      errorItemKey: clearError ? () => null : null,
    );
    if (state.ready && !_unreadable && state.outcome == null) {
      _pending = {
        ...draft.toJson(),
        // Sin cuenta, desde aquí se cuentan los 30 días (`forgetOldGuestDraft`).
        if (_anon) 'updatedAt': _now().toUtc().toIso8601String(),
      };
    }
    _writeTimer?.cancel();
    _writeTimer = Timer(draftWriteDelay, flush);
  }

  /// Escribe ya el borrador (al pasar la app a segundo plano o antes de guardar).
  /// false: el llavero no dejó; lo pendiente se vuelve a intentar en la próxima escritura.
  Future<bool> flush() async {
    _writeTimer?.cancel();
    final pending = _pending;
    _pending = null;
    if (pending == null || await _store.write(_userId, pending)) return true;
    _pending ??= pending;
    return false;
  }

  // ── Navegación ────────────────────────────────────────────────────────────

  bool get _blocked => state.busy != null || !state.ready;

  void go(int to) {
    if (_blocked) return;
    final order = state.order;
    final target =
        order.contains(to) ||
            (to == OnboardingSteps.hello && mode == OnboardingMode.full) ||
            (OnboardingSteps.isPlan(to) && _hasPlan)
        ? to
        : order.first;
    state = state.copyWith(
      direction: _place(target) > _place(state.position) ? 1 : -1,
      returnTo: () => null,
      error: () => null,
      errorItemKey: () => null,
    );
    _setDraft(state.draft.copyWith(position: target));
  }

  /// El lugar de un paso: 0 el saludo, después las preguntas y al final el resumen y el resultado.
  int _place(int step) => OnboardingSteps.isPlan(step) ? 100 + step : state.order.indexOf(step) + 1;

  /// El lápiz del resumen (o «Completar mi saldo» del resultado): abre ese paso y vuelve aquí.
  void edit(int step) {
    if (_blocked) return;
    final from = state.position;
    go(step);
    state = state.copyWith(returnTo: () => from);
  }

  /// «Ver mi plan». Lo que le falte al cálculo se pide antes, en su paso, y de ahí vuelve al resumen: al
  /// cambiar el objetivo a mitad de camino se puede llegar sin haber pasado por los pagos (la cifra saldría más
  /// alta de lo que es) o sin haber dicho cómo entra la plata. «Lo reviso después» sí es una respuesta.
  void seePlan() {
    if (_blocked) return;
    final draft = state.draft;
    if (draft.items.isEmpty && draft.paymentsReviewed == null) return edit(OnboardingSteps.payments);
    if (!draft.hasSources) return edit(OnboardingSteps.income);
    if (!_readPayments(reviewed: true).ok) {
      state = state.copyWith(returnTo: () => OnboardingSteps.summary);
      return;
    }
    go(OnboardingSteps.result);
  }

  /// Deja en el borrador la cifra que acaba de llegar.
  void keepPlan(GuestPlan plan) =>
      _setDraft(state.draft.copyWith(guestPlan: planToSave(plan, state.draft, _now())));

  /// El servidor no aceptó una respuesta (422): la abre con el motivo, y de ahí vuelve al resumen (al
  /// resultado no: volvería a pedir lo mismo). false: no se sabe cuál es.
  bool planRejected(ApiException e) {
    final field = e.fields.keys.firstOrNull ?? '';
    final step = field.startsWith('commitments')
        ? OnboardingSteps.payments
        : field.startsWith('sources')
        ? OnboardingSteps.income
        : field.startsWith('balance')
        ? OnboardingSteps.balance
        : null;
    if (step == null || _blocked) return false;
    go(step);
    state = state.copyWith(
      returnTo: () => OnboardingSteps.summary,
      error: () => OnboardingMessage(e.messageFor(fallback: ApiMessages.generic)),
    );
    return true;
  }

  /// «Empezar de nuevo»: borra la copia que no se pudo abrir y sigue en blanco. Si el llavero no la dejó
  /// borrar, el aviso vuelve la próxima vez.
  Future<void> startOver() async {
    await _store.clearDamaged(_userId);
    if (!_disposed) state = state.copyWith(damaged: false);
  }

  void start() => go(OnboardingSteps.country);
  void next() {
    if (state.returnTo case final back?) return go(back);
    // El saludo no está en la lista: su siguiente es el primero.
    if (state.step < state.total) go(state.order[state.step]);
  }

  /// Sigue al próximo paso; en el último, guarda. Un borrador que venía en otro orden pudo no pasar por
  /// los pagos: antes de guardar se le preguntan.
  Future<void> _advance() async {
    if (state.returnTo != null) return next();
    if (state.position != state.order.last) return next();
    if (state.draft.paymentsReviewed == null && !state.paymentsLocked) return go(OnboardingSteps.payments);
    return _save();
  }

  /// Atrás. Devuelve false si ya no hay a dónde volver dentro de la bienvenida (la pantalla decide:
  /// en el abreviado vuelve al inicio; en el saludo, el sistema).
  bool back() {
    if (_blocked) return true;
    final to =
        state.returnTo ??
        switch (state.position) {
          OnboardingSteps.result => OnboardingSteps.summary,
          OnboardingSteps.summary => state.order.last,
          _ => null,
        };
    if (to != null) {
      go(to);
      return true;
    }
    if (state.step > 1) {
      go(state.order[state.step - 2]);
      return true;
    }
    if (mode == OnboardingMode.full && state.position == OnboardingSteps.country) {
      go(OnboardingSteps.hello);
      return true;
    }
    return false;
  }

  /// La salida secundaria de cada paso. «Omitir»: en País no guarda la región; en el recorrido salta las
  /// 5 escenas. «Prefiero no responder» si te alcanza. «Completar después»: el saldo queda sin decir. «Lo
  /// reviso después»: sigue con los pagos que ya anotó. Ingresos no tiene.
  Future<void> skip() async {
    if (_blocked) return;
    final p = state.position;
    if (p == OnboardingSteps.country) return go(OnboardingSteps.tour);
    if (OnboardingSteps.isTour(p)) return go(OnboardingSteps.enough);
    if (p == OnboardingSteps.enough) {
      setEnough('prefiero_no');
      return next();
    }
    if (p == OnboardingSteps.balance) {
      _setDraft(state.draft.copyWith(balance: '', balanceSaidAt: () => null));
      return _advance();
    }
    if (p == OnboardingSteps.payments) return _review(false);
  }

  /// La opción exacta de «¿Te suele alcanzar…?» (una clave de [usuallyEnoughValues]).
  void setEnough(String choice) {
    if (_blocked || !usuallyEnoughValues.containsKey(choice)) return;
    _setDraft(state.draft.copyWith(usuallyEnoughChoice: choice));
  }

  /// El objetivo elegido en la pantalla de entrada. Uno desconocido se descarta, sin borrar el guardado.
  void setImproveFirst(String? value) {
    if (!improveFirstOptions.contains(value)) return;
    _improveFirst = value;
    if (state.ready) _setDraft(state.draft.copyWith(improveFirst: value));
  }

  // ── País e idioma ─────────────────────────────────────────────────────────

  void pickCountry(String code) {
    if (_blocked || findCountry(code) == null) return;
    final draft = state.draft;
    final language = draft.languagePicked ? draft.language : regionForCountry(code).language;
    _setDraft(
      draft.copyWith(country: code, language: language, items: _relabel(draft, language)),
      clearError: true,
    );
    ref.read(displayLanguageProvider.notifier).preview(language);
  }

  void pickLanguage(String code) {
    if (_blocked || !isAppLanguage(code)) return;
    final draft = state.draft;
    _setDraft(
      draft.copyWith(language: code, languagePicked: true, items: _relabel(draft, code)),
      clearError: true,
    );
    // La interfaz cambia al instante, sin recargar (la web recarga la página).
    ref.read(displayLanguageProvider.notifier).preview(code);
  }

  /// «Seguir» en País: PATCH /users/me y, si el servidor lo confirma, la región queda en el dispositivo.
  Future<void> saveRegion() async {
    // Sin cuenta no hay paso de País.
    if (_blocked || _anon) return;
    state = state.copyWith(busy: () => OnboardingBusy.region, error: () => null);
    try {
      final saved = await _repo.saveRegion(country: state.draft.country, language: state.draft.language);
      if (_disposed) return;
      // En la demostración la región vive solo en memoria: la próxima cuenta real no la hereda.
      await ref.read(appRegionProvider.notifier).set(saved, persist: !_repo.isDemo);
      state = state.copyWith(busy: () => null);
      go(OnboardingSteps.tour);
    } on Object catch (e) {
      if (_disposed) return;
      state = state.copyWith(busy: () => null, error: () => _problem(e));
    }
  }

  /// Las sugerencias se guardan con el nombre traducido (como la web): al cambiar de idioma se
  /// renombran, para que sigan marcadas y no se dupliquen. Lo escrito en «Otro» no se toca.
  /// Si la etapa 1 ya salió hacia el servidor no se renombra nada: con otro nombre, el servidor
  /// guardaría el mismo pago por segunda vez y apartaría la plata dos veces.
  List<CommitmentItem> _relabel(OnboardingDraft draft, String to) {
    final from = draft.language;
    if (draft.sentCommitments != null || from == to || draft.items.isEmpty) return draft.items;
    final translations = ref.read(translationsProvider);
    final before = Tr(from, translations.of(from));
    final after = Tr(to, translations.of(to));
    return [
      for (final item in draft.items)
        if (item.custom)
          item
        else
          switch (suggestedCommitments.where((s) => before(s) == item.name).firstOrNull) {
            final key? => item.copyWith(name: after(key)),
            null => item,
          },
    ];
  }

  // ── Ingresos, saldo y pagos ───────────────────────────────────────────────

  void toggleSource(IncomeKind kind) {
    if (_blocked) return;
    _setDraft(state.draft.copyWith(sources: toggleKind(state.draft.sources, kind)));
  }

  /// «Otra fuente».
  void toggleOtherSource() {
    if (_blocked) return;
    _setDraft(state.draft.copyWith(otherSource: !state.draft.otherSource));
  }

  /// Cuándo vuelve a recibir plata (AAAA-MM-DD).
  void setNextIncome(String date) {
    if (_blocked) return;
    _setDraft(state.draft.copyWith(nextIncomeOn: () => date, noFixedIncomeDate: false));
  }

  /// «No tengo una fecha fija»: la marca (y quita la fecha) o la desmarca.
  void toggleNoFixedDate() {
    if (_blocked) return;
    _setDraft(
      state.draft.copyWith(nextIncomeOn: () => null, noFixedIncomeDate: !state.draft.noFixedIncomeDate),
    );
  }

  void setBalance(String raw) {
    if (_blocked) return;
    _setDraft(state.draft.copyWith(balance: raw, balanceSaidAt: () => raw.isEmpty ? null : _now()));
  }

  /// «Continuar» en Saldo. Una propuesta, un borrador de antes o un saldo muy viejo que se deja igual también
  /// se dijo hoy.
  Future<void> confirmBalance() async {
    if (_blocked || state.draft.balance.isEmpty) return;
    if (state.draft.balanceSaidAt == null || state.draft.balanceExpired(_now())) {
      _setDraft(state.draft.copyWith(balanceSaidAt: _now));
    }
    return _advance();
  }

  DateTime _now() => ref.read(clockProvider)();

  /// Guarda el pago del formulario: reemplaza el de la misma clave o lo agrega al final. El día en que se
  /// anotó se pone una sola vez. Con otra lista hay que volver a confirmarla.
  void savePayment(CommitmentItem item) {
    if (_blocked || state.paymentsLocked) return;
    final items = [...state.draft.items];
    final at = items.indexWhere((i) => i.key == item.key);
    if (at < 0 && items.length >= maxCommitments) return;
    final saved = item.copyWith(createdOn: (at < 0 ? null : items[at].createdOn) ?? bogotaDay(_now()));
    at < 0 ? items.add(saved) : items[at] = saved;
    _setDraft(state.draft.copyWith(items: items, paymentsReviewed: () => null), clearError: true);
  }

  void removeItem(String key) {
    if (_blocked || state.paymentsLocked) return;
    _setDraft(
      state.draft.copyWith(
        items: state.draft.items.where((i) => i.key != key).toList(),
        paymentsReviewed: () => null,
      ),
      clearError: true,
    );
  }

  // ── Guardar ───────────────────────────────────────────────────────────────

  /// «Confirmar mis pagos» o «No tengo pagos pendientes».
  Future<void> finish() => _review(true);

  Future<void> _review(bool reviewed) async {
    if (_blocked || !_readPayments(reviewed: reviewed).ok) return;
    _leaveSentPayments = !reviewed && state.paymentsLocked;
    _setDraft(state.draft.copyWith(paymentsReviewed: () => reviewed));
    return _advance();
  }

  /// Los pagos que saldrían (null = ninguno). Si hay uno por corregir lo muestra en su paso y `ok` es false.
  ({bool ok, List<Map<String, dynamic>>? list}) _readPayments({required bool reviewed}) {
    final locked = state.draft.sentCommitments;
    // Lo que ya salió se repite igual: ni se vuelve a validar ni «Lo reviso después» lo quita.
    // Sin cuenta, «Lo reviso después» no manda nada: tampoco hay nada que corregir ahora.
    if (locked != null || (_anon && !reviewed)) return (ok: true, list: locked);
    final read = readCommitments(state.draft.items);
    if (read.problem case final problem?) {
      if (state.position != OnboardingSteps.payments) go(OnboardingSteps.payments);
      state = state.copyWith(
        error: () => OnboardingMessage(problem.message, vars: problem.vars),
        errorItemKey: () => problem.key,
      );
      return (ok: false, list: null);
    }
    // Ninguno es lo mismo que omitirlos: con otra huella se reenviaría lo que ya quedó.
    return (ok: true, list: read.commitments.isEmpty ? null : read.commitments);
  }

  /// «Ahora no» en el saludo: marca la bienvenida sin respuestas (POST {}). Las respuestas del
  /// borrador solo se borran DESPUÉS de que el servidor lo confirma.
  Future<void> later() async {
    if (_blocked) return;
    if (_anon) return _finishLocally(OnboardingBusy.later);
    state = state.copyWith(busy: () => OnboardingBusy.later, error: () => null);
    final repo = _repo;
    try {
      await repo.finishWelcome(const {});
      await _done(repo.isDemo ? OnboardingOutcome.demoSkipped : OnboardingOutcome.skipped);
    } on Object catch (e) {
      if (_disposed) return;
      state = state.copyWith(busy: () => null, error: () => _problem(e));
    }
  }

  /// Sin cuenta: deja el borrador cifrado en el dispositivo y avisa que sigue crear la cuenta.
  Future<void> _finishLocally(OnboardingBusy busy) async {
    state = state.copyWith(busy: () => busy, error: () => null, errorItemKey: () => null);
    try {
      // Sin cuenta es el único ejemplar: si no quedó escrito, no se sigue como si estuviera guardado.
      if (!await flush()) throw StateError('El llavero no dejó guardar');
      if (_disposed) return;
      if (_hasPlan && busy == OnboardingBusy.finishing) {
        state = state.copyWith(busy: () => null);
        return go(OnboardingSteps.summary);
      }
      state = state.copyWith(busy: () => null, outcome: () => OnboardingOutcome.savedLocally);
    } on Object catch (e) {
      if (_disposed) return;
      state = state.copyWith(busy: () => null, error: () => _problem(e));
    }
  }

  /// Dos etapas, en este orden, como la web (la segunda fija el tipo de ingreso; al revés lo borraría):
  /// 1. POST /money-profile/welcome — se salta si un intento anterior ya guardó exactamente lo mismo.
  /// 2. PUT /money-profile/sources — solo si eligió fuentes.
  /// No hay reintentos automáticos: si algo falla, el borrador queda y la persona decide.
  Future<void> _save() async {
    if (_blocked) return;
    final locked = state.draft.sentCommitments;
    final payments = _readPayments(reviewed: state.draft.paymentsReviewed ?? true);
    if (!payments.ok) return;
    if (_anon) return _finishLocally(OnboardingBusy.finishing);
    final body = welcomeBody(
      balance: state.draft.balance,
      commitments: payments.list,
      debts: state.draft.debts,
      answers: state.draft.answers,
    );
    final print = fingerprint(body);
    state = state.copyWith(busy: () => OnboardingBusy.finishing, error: () => null, errorItemKey: () => null);
    await flush();
    // Copias locales: si la pantalla se cierra mientras espera al servidor, se sigue sin `ref` ni `state`.
    final repo = _repo;
    var draft = state.draft;
    final before = draft.sentWelcome;
    final wasConfirmed = draft.welcomeConfirmed;
    // La etapa 1 salió y todavía no se sabe si el servidor la guardó.
    var inDoubt = false;
    var sent = const <String, dynamic>{};
    final balanceBefore = draft.confirmedBalance;
    // Un PUT de fuentes salió en este intento, y si antes ya había salido alguno.
    var sendingSources = false;
    final sentSourcesBefore = draft.sourcesSent;
    // «Lo reviso después» con los pagos en duda: no se reenvían (pudo haberlos cambiado en la web).
    final withoutPayments = locked != null && _leaveSentPayments && !wasConfirmed;
    try {
      if (!(wasConfirmed && before == print)) {
        // Con los pagos ya guardados solo viaja el saldo: repetirlos reviviría los que la persona
        // haya renombrado o borrado después en Mi plata.
        final balanceOnly = wasConfirmed && locked != null;
        // Si cambia algo que ya había salido, la marca no puede ser igual a la huella: lo que pruebe
        // que llegó el intento anterior no prueba que llegó este, y hay que volver a enviarlo.
        final mark = before == null || before == print ? print : fingerprint({...body, 'edited': true});
        sent = {
          ...(balanceOnly || withoutPayments
              ? welcomeBody(balance: draft.balance, answers: draft.answers)
              : body),
        };
        final balance = readMoney(sent['balance']);
        if (balance != null && balance == draft.confirmedBalance) {
          // Ya lo guardó: sin saldo el servidor conserva el que tenga (quizás corregido después).
          sent['balance'] = null;
        } else if (balance != null) {
          // Los nulos de la bienvenida borrarían el tipo de ingreso y los días guardados por otro
          // camino si las fuentes no llegan después. Si no se pueden leer, no se envía nada.
          final current = await repo.status();
          final other = current.balance;
          if (before == print && current.welcomeDone && other != null && other != balance) {
            // Reintento sin cambios y el servidor ya tiene otro saldo (corregido después): se le
            // muestra antes de pisarlo, como al reabrir.
            await _keep(
              draft.copyWith(
                position: OnboardingSteps.balance,
                sentWelcome: () => _asEdited(print),
                welcomeConfirmed: wasConfirmed || (locked != null && _hasPayments(current, locked)),
              ),
            );
            if (!_disposed) state = state.copyWith(busy: () => null);
            return;
          }
          if (current.incomeType != null) {
            sent['incomeType'] = current.incomeType;
            sent['payDays'] = current.payDays;
          }
        }
        final sendsBalance = sent['balance'] != null;
        // Se anota ANTES de enviar: si la respuesta no llega (espera vencida, app cerrada), al reabrir
        // se sabe que pudo quedar guardada y las fuentes no se pierden.
        // La llave va ligada a lo que se envía y a la marca: idéntico, la misma; si no, una nueva.
        final what = fingerprint({'mark': mark, 'sent': sent});
        final saved = draft.welcomeKey?.split(' ');
        final key = saved != null && saved.length == 2 && saved[1] == what ? saved[0] : _newKey();
        draft = await _keep(
          draft.copyWith(
            sentWelcome: () => mark,
            welcomeConfirmed: balanceOnly,
            confirmedBalance: sendsBalance ? () => null : null,
            welcomeKey: '$key $what',
          ),
        );
        inDoubt = !balanceOnly;
        await repo.finishWelcome(sent, idempotencyKey: draft.welcomeKey!.split(' ').first);
        inDoubt = false;
        // Etapa 1 confirmada: no se repite si la 2 falla. Sin los pagos en duda sigue sin confirmar.
        draft = await _keep(
          draft.copyWith(
            sentWelcome: () => print,
            welcomeConfirmed: !withoutPayments,
            confirmedBalance: sendsBalance ? () => readMoney(sent['balance']) : null,
          ),
        );
      }
      final sources = draft.apiSources();
      if (sources.isNotEmpty || draft.sourcesSent) {
        if (!draft.sourcesSent) draft = await _keep(draft.copyWith(sourcesSent: true));
        sendingSources = true;
        await repo.saveSources(sources);
      }
      await _done(repo.isDemo ? OnboardingOutcome.demoSaved : OnboardingOutcome.saved);
    } on Object catch (e) {
      final status = e is ApiException ? e.status ?? 0 : 0;
      final notSent = e is ApiException && e.code == ApiCodes.network;
      // 409 de llave reusada: la llave ya se usó con otro cuerpo (pudo aplicarse). Se suelta para que
      // el próximo intento saque otra, y se trata como en duda, no como «seguro no se guardó».
      final reused = e is ApiException && e.code == 'IDEMPOTENCY_KEY_REUSED';
      if (reused) draft = await _keep(draft.copyWith(welcomeKey: ''));
      final rejected = !reused && (notSent || (status >= 400 && status < 500));
      if (sendingSources && rejected && !sentSourcesBefore) {
        // Seguro no se aplicó: quitarlas después no puede borrar fuentes que esta app no escribió.
        await _keep(draft.copyWith(sourcesSent: false));
      }
      if (inDoubt) {
        Future<void> revert({bool release = false}) => _keep(
          draft.copyWith(
            sentWelcome: () => release ? null : before,
            welcomeConfirmed: !release && wasConfirmed,
            confirmedBalance: () => balanceBefore,
          ),
        );
        if (rejected) {
          // No salió del teléfono o el servidor la rechazó: seguro no quedó guardada. Si rechazó por
          // inválido el mismo envío de antes, aquel tampoco quedó: se sueltan los pagos para arreglarlos.
          final invalidAgain =
              (status == 400 || status == 422) && !wasConfirmed && !withoutPayments && before == print;
          // Y solo si el servidor dice que no tiene bienvenida: si no, aquel envío sí pudo quedar.
          final release = invalidAgain && (await _statusOrNull(repo))?.welcomeDone == false;
          await revert(release: release);
        } else if (await _statusOrNull(repo) case final saved?) {
          if (!withoutPayments && saved.welcomeDone && _landed(saved, fingerprint(sent))) {
            // Llegó aunque la respuesta se perdió: falta solo la etapa 2.
            final balance = _sentBalance(fingerprint(sent));
            await _keep(
              draft.copyWith(
                welcomeConfirmed: true,
                confirmedBalance: balance == null ? null : () => balance,
              ),
            );
          } else if (status == 500 &&
              (!saved.welcomeDone || !_hasPayments(saved, sent['commitments'] as List<Object?>?))) {
            // El servidor falló y deshizo la operación: se puede corregir. Con una espera vencida no,
            // porque todavía puede llegar.
            await revert();
          }
        }
      }
      if (_disposed) return;
      state = state.copyWith(busy: () => null, error: () => _problem(e));
    }
  }

  /// Deja el borrador en el dispositivo ya (sin esperar el temporizador) y en pantalla si sigue abierta.
  Future<OnboardingDraft> _keep(OnboardingDraft draft) async {
    await _store.write(_userId, draft.toJson());
    // La marca de la etapa 1 cambió: la entrada y el Inicio ya no pueden responder con lo de antes.
    _refreshEntry();
    if (!_disposed) state = state.copyWith(draft: draft);
    return draft;
  }

  /// Tras un fallo sin respuesta clara (espera vencida, 5xx): qué tiene el servidor. Si tampoco se
  /// puede saber, la marca del borrador queda y se revisa al reabrir.
  Future<WelcomeStatus?> _statusOrNull(OnboardingRepository repo) async {
    try {
      return await repo.status();
    } on Object {
      return null;
    }
  }

  /// La entrada vuelve a preguntar si falta la bienvenida. Con el contenedor y no con `ref`: la
  /// respuesta puede llegar con la pantalla ya cerrada, y el dato viejo devolvería a la bienvenida.
  void _refreshEntry() {
    try {
      _container.invalidate(pendingSourcesProvider);
      // Todo el Inicio y Mi plata (la bienvenida fija el saldo y los ingresos), y como carga nueva: lo de
      // antes de responder ya no es cierto ni para mostrarlo mientras llega lo nuevo.
      afterMoneyChange(_container, money: true);
    } on StateError {
      // La app entera ya se cerró: no queda nadie a quien avisar.
    }
  }

  Future<void> _done(OnboardingOutcome outcome) async {
    _writeTimer?.cancel();
    _pending = null;
    // Solo ahora, con la confirmación, se borra el borrador. Primero se vacía: si el llavero no deja
    // borrar, lo que quede no tiene marca y no se retoma una bienvenida terminada.
    await _store.write(_userId, const {'v': 0});
    await _store.clear(_userId);
    _refreshEntry();
    if (_disposed) return;
    state = state.copyWith(busy: () => null, outcome: () => outcome);
  }

  /// MODO DEMOSTRACIÓN: borra el borrador y vuelve a empezar desde el saludo.
  Future<void> restartDemo() async {
    // Mientras guarda no: la respuesta en camino volvería a escribir lo que se acaba de borrar.
    if (!state.isDemo || state.busy != null) return;
    _writeTimer?.cancel();
    _pending = null;
    await _store.clear(_userId);
    if (_disposed) return;
    final draft = _freshDraft(suggestCountry(ref.read(systemLocalesProvider)));
    state = OnboardingState(mode: mode, draft: draft, ready: true, isDemo: true, userName: state.userName);
    _previewLanguage(draft);
    // El escenario puede traer una propuesta de saldo: se vuelve a leer como al abrir.
    unawaited(_loadStatus());
  }

  OnboardingMessage _problem(Object e) {
    if (_anon) return const OnboardingMessage('No pudimos continuar. Intenta de nuevo.');
    if (e is ApiException) {
      // Solo sin conexión: una espera vencida puede haber llegado al servidor.
      if (e.code == ApiCodes.network) {
        return const OnboardingMessage(
          'Estás sin conexión. Tus respuestas quedaron guardadas en este dispositivo: inténtalo de nuevo cuando vuelva.',
        );
      }
      if (e.code == ApiCodes.rateLimited) return const OnboardingMessage(ApiMessages.rateLimited);
      // t() deja igual un texto del servidor que no sea clave y traduce los de respaldo.
      return OnboardingMessage(e.messageFor(fallback: ApiMessages.generic));
    }
    return const OnboardingMessage(ApiMessages.generic);
  }
}

/// 128 bits al azar en hexadecimal: la llave de idempotencia de un envío.
String _newKey() {
  final random = math.Random.secure();
  return 'w-${[for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join()}';
}

/// ¿El servidor tiene ESTE envío de la etapa 1? `welcomeDone` solo no lo prueba: pudo hacerse por
/// otro camino («Ahora no», otro dispositivo). Se exige el mismo saldo y todos los pagos: que haya
/// algún saldo no prueba nada (pudo ser el de antes). Ante la duda no se dice «guardado».
bool _landed(WelcomeStatus status, String sent) {
  final balance = _sentBalance(sent);
  if (balance != null && balance != status.balance) return false;
  try {
    if (jsonDecode(sent) case final Map<String, dynamic> body) {
      return _hasPayments(status, body['commitments'] as List<Object?>?);
    }
  } on FormatException {
    // Una marca ilegible no prueba nada.
  }
  return false;
}

/// El servidor tiene todos esos pagos (por nombre, como su ON CONFLICT). Sin pagos, cierto.
bool _hasPayments(WelcomeStatus status, List<Object?>? payments) {
  final saved = {for (final name in status.commitmentNames) name.trim().toLowerCase()};
  return (payments ?? const []).every((c) => c is Map && saved.contains('${c['name']}'.trim().toLowerCase()));
}

num? _sentBalance(String mark) {
  try {
    if (jsonDecode(mark) case {'balance': final num balance}) return readMoney(balance);
  } on FormatException {
    // Una marca ilegible no prueba nada.
  }
  return null;
}

String _asEdited(String mark) {
  try {
    if (jsonDecode(mark) case final Map<String, dynamic> body) return fingerprint({...body, 'edited': true});
  } on FormatException {
    // Se deja como está.
  }
  return mark;
}

/// Primer nombre para el saludo (getDisplayName de la web): el nombre, o la parte del correo.
String? _firstName(String? name, String? email) {
  final fromName = name?.trim().split(RegExp(r'\s+')).first;
  if (fromName != null && fromName.isNotEmpty) return fromName;
  final local = email
      ?.split('@')
      .first
      .split(RegExp(r'[._\-+\d]+'))
      .firstWhere((p) => p.isNotEmpty, orElse: () => '');
  if (local == null || local.isEmpty) return null;
  return local[0].toUpperCase() + local.substring(1).toLowerCase();
}

final onboardingControllerProvider = NotifierProvider.autoDispose
    .family<OnboardingController, OnboardingState, OnboardingMode>(OnboardingController.new);
