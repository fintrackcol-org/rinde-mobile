import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/region/region.dart';
import '../../auth/data/auth_models.dart' show UserProfile;
import '../../onboarding/data/demo_onboarding_repository.dart';
import 'account_models.dart';
import 'account_repository.dart';
import 'ideas_repository.dart';

// ─────────────────────────────────────────────────────────────────────────────
//  MODO DEMOSTRACIÓN / SIN BACKEND
//  Ajustes de «Yo» de la cuenta sintética, en memoria (no se guardan en el teléfono). Los recorridos
//  escriben; los escenarios fijos dan demoNoBackend, como Tarjetas y Cuentas. El idioma se guarda en la
//  región de la demo, igual que el país de la bienvenida. El nombre y las categorías no se cambian en
//  ninguna demo: el nombre sale de la sesión sintética y las categorías de la demo son las 15 de todos.
//  «Lo que viene» muestra ideas sintéticas; votar y pedir una función siguen la misma regla.
// ─────────────────────────────────────────────────────────────────────────────

/// Operaciones del panel «DEMO» que se pueden hacer fallar.
enum DemoAccountOperation {
  /// Lecturas de avisos y WhatsApp.
  read,

  /// Todas las escrituras.
  write,
}

const _journeys = {DemoScenario.nuevo, DemoScenario.movimientos, DemoScenario.sinPlan};

const _noBackend = ApiException(
  code: ApiCodes.demoNoBackend,
  serverMessage: 'Modo demostración: esta acción no llega a ningún servidor.',
);

class DemoAccountRepository implements AccountRepository {
  DemoAccountRepository({required this.userId, required this.stateStore, required this.controls});

  final String userId;
  final DemoStateStore stateStore;
  final DemoControlsNotifier controls;

  DemoScenario get scenario => DemoScenario.fromUserId(userId);

  var _reminders = const ReminderSettings(times: [], timezone: 'America/Bogota', cardReminders: true);
  var _whatsapp = const WhatsappLink(available: true, access: WhatsappAccess.approved, linked: false);

  @override
  bool get isDemo => true;

  Future<void> _read() => controls.simulate(DemoAccountOperation.read);

  Future<void> _write({bool always = false}) async {
    await controls.simulate(DemoAccountOperation.write);
    if (!always && !_journeys.contains(scenario)) throw _noBackend;
  }

  @override
  Future<String?> saveName(String? name) async {
    await controls.simulate(DemoAccountOperation.write);
    throw _noBackend;
  }

  @override
  Future<Region> saveLanguage(String language) async {
    // Como el país en la bienvenida: cualquier demo lo guarda en su región.
    await _write(always: true);
    final current = (await stateStore.read(userId)).region ?? kDefaultRegion;
    final saved = current.copyLanguage(language);
    await stateStore.update(userId, (state) => state.withRegion(saved));
    return saved;
  }

  /// El permiso de datos solo dura en memoria: la demostración nunca enciende la analítica.
  var _consentRevision = 0;

  @override
  Future<UserProfile> saveDataConsent(DataConsentChange change) async {
    await _write();
    _consentRevision++;
    return UserProfile(
      id: userId,
      email: 'demo@rinde.test',
      termsAccepted: true,
      country: kDefaultRegion.country,
      currency: kDefaultRegion.currency,
      language: kDefaultRegion.language,
      dataConsent: change.granted,
      dataConsentRevision: '$_consentRevision',
    );
  }

  @override
  Future<ReminderSettings> reminderSettings() async {
    await _read();
    return _reminders;
  }

  @override
  Future<ReminderSettings> saveReminderSettings(ReminderSettings settings) async {
    await _write();
    return _reminders = settings;
  }

  @override
  Future<WhatsappLink> whatsapp() async {
    await _read();
    return _whatsapp;
  }

  @override
  Future<WhatsappCode> createWhatsappCode() async {
    await _write();
    // Sin número del bot: no abre ningún chat real. El código nunca se vincula solo.
    return const WhatsappCode(code: 'RINDE-DEMO');
  }

  @override
  Future<void> unlinkWhatsapp() async {
    await _write();
    _whatsapp = const WhatsappLink(available: true, access: WhatsappAccess.approved, linked: false);
  }

  @override
  Future<void> requestWhatsappAccess() async {
    await _write();
    _whatsapp = const WhatsappLink(available: true, access: WhatsappAccess.pending, linked: false);
  }

  @override
  Future<String> createCategory({
    required String name,
    required String type,
    required String icon,
    required String color,
  }) async {
    await controls.simulate(DemoAccountOperation.write);
    throw _noBackend;
  }

  @override
  Future<void> updateCategory(
    String key, {
    required String name,
    required String icon,
    required String color,
  }) async {
    await controls.simulate(DemoAccountOperation.write);
    throw _noBackend;
  }

  @override
  Future<int> deleteCategory(String key) async {
    await controls.simulate(DemoAccountOperation.write);
    throw _noBackend;
  }
}

final demoAccountRepositoryProvider = Provider.family<DemoAccountRepository, String>(
  (ref, userId) => DemoAccountRepository(
    userId: userId,
    stateStore: ref.watch(demoStateStoreProvider),
    controls: ref.read(demoControlsProvider.notifier),
  ),
);

/// Ideas sintéticas de «Lo que viene» (ninguna viene del servidor). Una idea pedida queda «en revisión»
/// y, como en la web, no aparece en la lista.
class DemoIdeasRepository implements IdeasRepository {
  DemoIdeasRepository({required this.userId, required this.controls});

  final String userId;
  final DemoControlsNotifier controls;

  var _ideas = const [
    Idea(
      id: 'demo-idea-1',
      title: 'Recordarme pagar el arriendo',
      status: 'en_progreso',
      votes: 42,
      voted: false,
    ),
    Idea(
      id: 'demo-idea-2',
      title: 'Metas de ahorro compartidas',
      status: 'planeada',
      votes: 27,
      voted: false,
    ),
    Idea(id: 'demo-idea-3', title: 'Leer el extracto del banco', status: 'planeada', votes: 15, voted: false),
    Idea(
      id: 'demo-idea-4',
      title: 'Registro por voz y sin conexión',
      status: 'lista',
      votes: 58,
      voted: false,
    ),
  ];

  Future<void> _write() async {
    await controls.simulate(DemoAccountOperation.write);
    if (!_journeys.contains(DemoScenario.fromUserId(userId))) throw _noBackend;
  }

  @override
  Future<IdeasBoard> list() async {
    await controls.simulate(DemoAccountOperation.read);
    return IdeasBoard(
      upcoming: [
        for (final i in _ideas)
          if (i.status != 'lista') i,
      ],
      done: [
        for (final i in _ideas)
          if (i.status == 'lista') i,
      ],
    );
  }

  @override
  Future<void> send(String title) => _write();

  @override
  Future<void> setVote(String id, bool voted) async {
    await _write();
    _ideas = [for (final i in _ideas) i.id == id ? i.withVote(voted) : i];
  }
}

final demoIdeasRepositoryProvider = Provider.family<DemoIdeasRepository, String>(
  (ref, userId) => DemoIdeasRepository(userId: userId, controls: ref.read(demoControlsProvider.notifier)),
);
