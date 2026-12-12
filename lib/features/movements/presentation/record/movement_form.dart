import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/region/money_text.dart';
import '../../../../core/region/region.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_feedback.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../../design/widgets/rinde_money_field.dart';
import '../../../../design/widgets/rinde_segmented.dart';
import '../../../../design/widgets/rinde_skeleton.dart';
import '../../../../design/widgets/rinde_text_field.dart';
import '../../../auth/application/session_controller.dart';
import '../../../cards/application/cards_providers.dart' show cardsProvider;
import '../../../cards/data/card_models.dart' show CreditCard;
import '../../../cards/domain/card_rules.dart' show cardListLabel;
import '../../../home/application/home_providers.dart' show clockProvider;
import '../../../home/domain/home_dates.dart';
import '../../application/movements_controller.dart';
import '../../application/recent_categories.dart';
import '../../data/exchange_rates_repository.dart';
import '../list/movement_dates.dart' show parseIsoDay, shortDate;
import '../../domain/movement.dart';
import '../../../account/presentation/widgets/account_sheet.dart' show showAccountSheet;
import '../../../account/presentation/widgets/categories_sheet.dart' show showNewCategorySheet;
import '../../domain/spoken_entry.dart';
import 'voice_sheet.dart';
import '../widgets/attachments_panel.dart';
import '../widgets/category_grid.dart';
import '../widgets/linked_origin.dart';

/// BigAmountWarning de la web: desde este monto el primer toque en Guardar pregunta.
const kBigAmount = 5000000;

/// Las que se ven sin abrir «Ver todas» (Anotar.jsx): primero las que se usaron hace poco.
const _visibleCategories = 5;

/// Campos del formulario que el servidor puede marcar en un 422.
const _formFields = {'type', 'amount', 'description', 'date', 'category', 'card', 'installments'};

/// Lo que falta o no cuadra, por campo, con los textos de la web (Anotar o TransactionForm al editar).
/// La fecha futura solo cuenta si cambió: el servidor deja corregir uno viejo con fecha futura.
Map<String, String> movementProblems(
  Tr t, {
  required MovementType type,
  required num? amount,
  required String description,
  required String date,
  required String today,
  required bool editing,
  String? savedDate,
  String? card,
  String installments = '1',
}) {
  final expense = type == MovementType.expense;
  final cuotas = int.tryParse(installments.trim());
  return {
    if (amount == null || amount <= 0)
      'amount': editing
          ? t(amount == null ? 'Ingresa un monto válido' : 'El monto debe ser mayor que 0')
          : t(expense ? 'Escribe cuánto gastaste.' : 'Escribe cuánto te entró.')
    else if (amount > maxAmount)
      'amount': t('El monto es demasiado grande'),
    if (description.trim().isEmpty)
      'description': editing
          ? t('Escribe una descripción')
          : t('Escribe {v1}.', {
              'v1': t(expense ? 'en qué fue, p. ej. «almuerzo»' : 'de qué fue, p. ej. «salario»'),
            }),
    if (date.compareTo(today) > 0 && date != savedDate)
      'date': t('No puedes anotar un movimiento en el futuro'),
    // Cuotas solo con una tarjeta elegida (lib/validation/transaction.js:29-41).
    if (expense && card != null)
      if (installments.trim().isEmpty)
        'installments': t('Ingresa las cuotas')
      else if (cuotas != null && cuotas > 48)
        'installments': t('Las tarjetas van de 1 a 48 cuotas. Si es un crédito, anótalo en Deudas.')
      else if (cuotas == null || cuotas < 1)
        'installments': t('De 1 a 48 cuotas'),
  };
}

/// isBigAmount de la web: al editar, solo si el monto cambió.
bool needsBigConfirm(num amount, {num? before}) => amount >= kBigAmount && amount != before;

/// El PUT del repositorio manda el estado completo: lo que el formulario no muestra (emoción,
/// Kakeibo, otra moneda) va como estaba. Null si nada cambió, TARJETA Y CUOTAS incluidas: si no,
/// un cambio de solo la tarjeta no se guardaría. Una tarjeta borrada cuenta como «sin tarjeta»
/// (TransactionEdit.jsx:44-46): sin tocarla, no se envía nada de tarjeta.
MovementInput? editedInput(
  Movement saved, {
  required MovementType type,
  required num amount,
  required String description,
  required String date,
  required String? category,
  required String? card,
  required int? installments,
}) {
  final text = description.trim();
  final income = type == MovementType.income;
  final effectiveCard = income ? null : card;
  final effectiveInstallments = effectiveCard == null ? null : installments;
  final savedCard = saved.card == null || saved.card!.deleted ? null : saved.card!.id;
  if (type == saved.type &&
      amount == saved.amount &&
      text == saved.description &&
      date == saved.date &&
      category == saved.category &&
      effectiveCard == savedCard &&
      effectiveInstallments == (savedCard == null ? null : saved.installments)) {
    return null;
  }
  return MovementInput(
    type: type,
    amount: amount,
    description: text,
    date: date,
    category: category,
    card: effectiveCard,
    installments: effectiveInstallments,
    emotion: income ? null : saved.emotion,
    kakeibo: income ? null : saved.kakeibo,
    // Como en la web: si cambia el monto, queda en la moneda principal sin la conversión.
    original: amount == saved.amount ? saved.original : null,
  );
}

/// Formulario de Anotar (nuevo) y de editar ([initial]). [onSave] guarda y devuelve el aviso corto
/// que se muestra al cerrar; lanza [ApiException] si falla.
class MovementForm extends ConsumerStatefulWidget {
  const MovementForm({
    super.key,
    required this.onSave,
    this.closeOnSave = true,
    this.typeChosen = false,
    this.onFilesChanged,
    this.initial,
    this.initialType = MovementType.expense,
    this.initialCard,
    this.initialCategory,
    this.onTypeChanged,
    this.draft,
    this.initialDate,
    this.onDirty,
  });

  final Movement? initial;
  final MovementType initialType;

  /// Tarjeta con que llega `/app/anotar?tarjeta=<id>` (el «Anotar» del detalle de una tarjeta).
  /// Se manda aunque la lista de tarjetas no cargue: el servidor la valida. LA WEB, en ese caso,
  /// guarda el gasto como efectivo sin avisar, y eso baja Mi plata por error (riesgo 2 de RT §8).
  final String? initialCard;

  /// Categoría con que llega `/app/anotar?categoria=<clave>` (el «Anotar» de un presupuesto), solo
  /// en gastos. Si no está en el catálogo, sigue a la vista y el servidor la valida.
  final String? initialCategory;
  final ValueChanged<MovementType>? onTypeChanged;

  /// Al anotar: lo que se había guardado y se deshizo; el formulario vuelve lleno con eso.
  final MovementInput? draft;

  /// Al anotar: la fecha con que arranca («Anotar otro» sigue en el día del anterior).
  final String? initialDate;

  /// Hay monto o descripción escritos: salir sin guardar los perdería.
  final ValueChanged<bool>? onDirty;

  /// [opened]: el movimiento con que se abrió el formulario (null al anotar). Editar manda solo lo que
  /// cambió respecto a él, aunque la pantalla de abajo se haya refrescado mientras tanto.
  final Future<String?> Function(MovementInput input, Movement? opened) onSave;

  /// false: al guardar no cierra ni muestra el aviso corto (Anotar pasa a su pantalla de cierre).
  final bool closeOnSave;

  /// El tipo vino elegido en el enlace (`?tipo=`): escribir «me pagaron» ya no lo cambia.
  final bool typeChosen;

  /// Al anotar: los soportes elegidos en «Más detalles», que Anotar sube al guardar.
  final ValueChanged<List<PendingFile>>? onFilesChanged;

  @override
  ConsumerState<MovementForm> createState() => _MovementFormState();
}

class _MovementFormState extends ConsumerState<MovementForm> {
  final _amountFocus = FocusNode();
  final _descriptionFocus = FocusNode();

  /// La fecha ya no está en «Más detalles»: si su error es lo único que falta, se lleva a la vista.
  final _dateKey = GlobalKey();

  /// Lo guardado al abrir: se compara contra esto aunque la pantalla de abajo se refresque.
  late final Movement? _saved = widget.initial;
  late final MovementInput? _draft = _saved == null ? widget.draft : null;
  late final _description = TextEditingController(text: _saved?.description ?? _draft?.description ?? '');
  late MovementType _type = _saved?.type ?? _draft?.type ?? widget.initialType;
  // De viaje, lo deshecho vuelve en la moneda en que se pagó.
  late String _amount = _saved != null
      ? _raw(_saved.amount)
      : _draft == null
      ? ''
      : _raw(_draft.original?.amount ?? _draft.amount);
  late String _date = _saved?.date ?? _draft?.date ?? widget.initialDate ?? _today();
  // null: la elige la IA del servidor.
  late String? _category = _saved != null
      ? _saved.category
      : _draft != null
      ? _draft.category
      : (_type == MovementType.expense ? widget.initialCategory : null);

  /// null = «Efectivo o débito». Al editar, una tarjeta borrada arranca como efectivo
  /// (TransactionForm.jsx:40-41).
  late String? _card = _saved != null
      ? (_saved.card == null || _saved.card!.deleted ? null : _saved.card!.id)
      : _draft != null
      ? _draft.card
      : (_type == MovementType.expense ? widget.initialCard : null);
  late final _installments = TextEditingController(
    text: '${_saved?.installments ?? _draft?.installments ?? 1}',
  );
  final _installmentsFocus = FocusNode();

  /// De viaje: la moneda en que se pagó; null = la del país elegido (la de allá), como la web.
  // Lo deshecho vuelve en la moneda en que se pagó: sin `original` fue la propia, no la de allá.
  late String? _currency = _draft == null
      ? null
      : (_draft.original?.currency ?? ref.read(appRegionProvider).currency);

  /// La tasa escrita a mano (la de su banco o casa de cambio); vacía = la del día que trae el servidor.
  // Lo deshecho vuelve con la tasa con que se guardó, a la vista: si no, la del día cambiaría el monto.
  late final _rate = TextEditingController(
    text: _draft?.original == null
        ? ''
        : '${_draft!.original!.rate}'.replaceAll('.', formatFor(ref.read(appRegionProvider)).inputDecimal),
  );
  final _rateFocus = FocusNode();
  late bool _editingRate = _draft?.original != null;

  /// El monto se escribió en su casilla: la descripción ya no lo llena (manualAmount de Anotar.jsx).
  late bool _manualAmount = _draft != null;

  /// La persona eligió el tipo: «me pagaron» ya no lo cambia solo. Lo deshecho ya lo tenía elegido.
  late bool _typeTouched = widget.typeChosen || _draft != null;

  /// El tipo se eligió a mano o en `?tipo=`; un dictado no cuenta (lo que dice el siguiente manda).
  late bool _typeChosen = widget.typeChosen || _draft != null;

  /// La frase escrita que lo volvió ingreso solo («me pagaron»), para avisarlo; null si no fue así.
  String? _incomeCue;

  /// «2 almuerzos de 12 mil»: el precio y el total, para elegir.
  List<double> _options = const [];

  List<PendingFile> _files = const [];
  bool _details = false;
  bool _tried = false;
  bool _saving = false;
  num? _askBig;
  String? _error;
  Map<String, String> _serverFields = const {};

  bool get _editing => _saved != null;
  bool get _expense => _type == MovementType.expense;

  static String _raw(num amount) {
    final fixed = amount.toStringAsFixed(2);
    return fixed.endsWith('.00') ? fixed.substring(0, fixed.length - 3) : fixed;
  }

  String _today() => isoDay(ref.read(clockProvider)());

  /// La tarjeta que se manda (null = «Efectivo o débito»). Al anotar, una que no está en la lista
  /// cargada (un enlace viejo) va en efectivo, como `cardOk` de Anotar.jsx; si la lista no cargó, va
  /// igual y el servidor la valida (la web la manda en efectivo y baja Mi plata por error). Al editar
  /// se respeta lo guardado.
  String? _sentCard(List<CreditCard>? cards) {
    if (!_expense || _card == null) return null;
    if (_editing || cards == null) return _card;
    return cards.any((c) => c.id == _card) ? _card : null;
  }

  List<CreditCard>? _readCards() => _known(ref.read(cardsProvider(ref.read(accountProvider))));

  /// Mientras recarga, o si la recarga falló, la lista puede ser vieja (sin la tarjeta del enlace): se
  /// trata como desconocida.
  static List<CreditCard>? _known(AsyncValue<List<CreditCard>> cards) =>
      cards.isLoading || cards.hasError ? null : cards.value;

  @override
  void dispose() {
    _amountFocus.dispose();
    _descriptionFocus.dispose();
    _installmentsFocus.dispose();
    _description.dispose();
    _installments.dispose();
    _rate.dispose();
    _rateFocus.dispose();
    super.dispose();
  }

  /// La moneda del país elegido si no es la de las cuentas (isAbroad de lib/region.js): de viaje se
  /// anota en la de allá. null si no se está de viaje, y al editar (la web lo ofrece solo al anotar).
  String? _local(Region region) {
    if (_editing) return null;
    final local = findCountry(region.country)?.currency;
    return local != null && local != region.currency ? local : null;
  }

  /// En otra moneda: cuál, la tasa a la principal (0 mientras no hay) y lo que trajo el servidor. null
  /// si se anota en la moneda principal.
  ({String currency, num rate, AsyncValue<ExchangeRate> fetched})? _foreign(
    Region region, {
    bool watch = false,
  }) {
    final local = _local(region);
    final currency = _currency ?? local;
    if (local == null || currency == null || currency == region.currency) return null;
    final key = (currency, region.currency, _date);
    final fetched = watch ? ref.watch(exchangeRateProvider(key)) : ref.read(exchangeRateProvider(key));
    final typed = _rate.text.trim();
    final rate = typed.isEmpty ? fetched.value?.rate ?? 0 : _typedRate(typed, formatFor(region));
    return (currency: currency, rate: rate, fetched: fetched);
  }

  /// La tasa escrita a mano, con los separadores del país: en Colombia «4.150» son 4150 (no 4,15) y
  /// «4.150,50» son 4150,5. Como al pegar un monto, un solo separador del otro sistema con 1 o 2 cifras
  /// detrás es decimal («4150.5»). Sin tope de decimales: 1 COP puede ser 0,00025 USD. 0 si no se entiende.
  static num _typedRate(String text, MoneyFormat format) {
    final value = text.replaceAll(' ', '');
    final other = format.inputDecimal == ',' ? '.' : ',';
    final lonePoint = RegExp(r'^\d+' + RegExp.escape(other) + r'\d{1,2}$');
    final normal = !value.contains(format.inputDecimal) && lonePoint.hasMatch(value)
        ? value.replaceAll(other, '.')
        : value.replaceAll(format.inputGroup, '').replaceAll(format.inputDecimal, '.');
    return num.tryParse(normal) ?? 0;
  }

  /// Lo que vale en la moneda principal: la misma cuenta del servidor (monto por tasa, al centavo).
  static num _inMain(num amount, num rate) => (amount * rate * 100).round() / 100;

  void _fixRate() {
    setState(() => _editingRate = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _rateFocus.requestFocus());
  }

  /// Una fecha leída de lo escrito o dictado (dentro de un setState): el error que tenía la fecha se va.
  void _setDate(String date) {
    _date = date;
    if (_serverFields.containsKey('date')) _serverFields = {..._serverFields}..remove('date');
  }

  void _edit(String field, VoidCallback change) {
    setState(() {
      change();
      if (_serverFields.containsKey(field)) _serverFields = {..._serverFields}..remove(field);
    });
    widget.onDirty?.call(_dirty);
  }

  /// Al anotar: hay monto o descripción. Al editar: algo difiere de lo guardado.
  bool get _dirty {
    final saved = _saved;
    if (saved == null) return _amount.isNotEmpty || _description.text.trim().isNotEmpty;
    return editedInput(
          saved,
          type: _type,
          amount: moneyValue(_amount) ?? 0,
          description: _description.text,
          date: _date,
          category: _category,
          card: _sentCard(null),
          installments: int.tryParse(_installments.text.trim()),
        ) !=
        null;
  }

  void _close([String? message]) {
    if (message != null) showRindeNotice(context, message);
    context.canPop() ? context.pop() : context.go(Routes.app);
  }

  /// Lleva la fecha (y su error) a la vista, con el teclado cerrado para que no la tape.
  void _showDate() {
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _dateKey.currentContext;
      if (at != null && at.mounted) Scrollable.ensureVisible(at, alignment: 0.3, duration: RindeMotion.fast);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final t = ref.read(trProvider);
    final amount = moneyValue(_amount);
    final card = _sentCard(_readCards());
    final problems = movementProblems(
      t,
      type: _type,
      amount: amount,
      description: _descriptionToSave,
      date: _date,
      today: _today(),
      editing: _editing,
      savedDate: _saved?.date,
      card: card,
      installments: _installments.text,
    );
    // El botón nunca se apaga: si falta algo, lleva a esa casilla.
    if (problems.isNotEmpty) {
      setState(() {
        _tried = true;
        if (problems.containsKey('installments')) _details = true;
      });
      if (problems.containsKey('amount')) {
        _amountFocus.requestFocus();
      } else if (problems.containsKey('description')) {
        _descriptionFocus.requestFocus();
      } else if (problems.containsKey('installments')) {
        _installmentsFocus.requestFocus();
      } else if (problems.containsKey('date')) {
        _showDate();
      }
      return;
    }
    // En otra moneda sin tasa no hay cómo convertir: se pide (Anotar.jsx, missing === 'rate').
    final foreign = _foreign(ref.read(appRegionProvider));
    if (foreign != null && !(foreign.rate > 0)) {
      setState(() => _tried = true);
      _fixRate();
      return;
    }
    final installments = card == null ? null : int.parse(_installments.text.trim());
    final MovementInput input;
    if (_editing) {
      final saved = _saved!;
      // Uno vinculado (RIN-009) conserva tal cual lo de plata: solo viajan descripción y categoría.
      final linked = saved.link != null;
      final edited = editedInput(
        saved,
        type: linked ? saved.type : _type,
        amount: linked ? saved.amount : amount!,
        description: _description.text,
        date: linked ? saved.date : _date,
        category: _category,
        card: linked ? MovementInput.of(saved).card : card,
        installments: linked ? saved.installments : installments,
      );
      if (edited == null) return _close();
      input = edited;
    } else {
      input = MovementInput(
        type: _type,
        // En otra moneda se guarda en la principal y queda también lo pagado allá.
        amount: foreign == null ? amount! : _inMain(amount!, foreign.rate),
        original: foreign == null
            ? null
            : OriginalAmount(currency: foreign.currency, amount: amount, rate: foreign.rate),
        description: _descriptionToSave.trim(),
        date: _date,
        category: _category,
        card: card,
        installments: installments,
      );
    }
    if (needsBigConfirm(input.amount, before: _saved?.amount) && _askBig != input.amount) {
      setState(() => _askBig = input.amount);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
      _serverFields = const {};
    });
    try {
      final message = await widget.onSave(input, _saved);
      if (mounted && widget.closeOnSave) _close(message);
    } on ApiException catch (e) {
      if (!mounted) return;
      // «Pagado con» y «Cuotas» solo se dibujan con la lista de tarjetas cargada: si no están a la
      // vista, su error va al aviso de abajo para que no quede invisible.
      final cardsShown = _expense && (_readCards()?.isNotEmpty ?? false);
      final known = {
        for (final f in e.fields.entries)
          if (_formFields.contains(f.key) && (cardsShown || (f.key != 'card' && f.key != 'installments')))
            f.key: f.value,
      };
      setState(() {
        _serverFields = known;
        // Sin campos que se puedan marcar en el formulario, el mensaje va arriba del botón.
        _error = known.isNotEmpty && known.length == e.fields.length
            ? null
            : e.messageFor(
                byCode: const {
                  ApiCodes.unauthorized: ApiMessages.sessionExpired,
                  ApiCodes.tokenExpired: ApiMessages.sessionExpired,
                },
                fallback: ApiMessages.generic,
              );
        if (known.containsKey('card') || known.containsKey('installments')) {
          _details = true;
        }
      });
      if (known.containsKey('date') && !known.containsKey('amount') && !known.containsKey('description')) {
        _showDate();
      }
    } catch (_) {
      if (mounted) setState(() => _error = ApiMessages.generic);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _pickType(MovementType type) {
    _typeTouched = _typeChosen = true;
    _incomeCue = null;
    _applyType(type);
  }

  /// readDescription de Anotar.jsx: lo escrito en «¿En qué fue?» leído como al dictar. Si el monto ya
  /// se escribió en su casilla, un número en la descripción es parte del nombre («iPhone 15»).
  /// `date` solo si se dijo una fecha (la web pondría hoy y pisaría «Ayer» elegido a mano).
  ({
    double? amount,
    List<double> options,
    String description,
    String? date,
    MovementType type,
    String? incomeCue,
  })
  _read(String text) {
    final region = ref.read(appRegionProvider);
    final read = parseSpokenEntry(
      text,
      now: ref.read(clockProvider)(),
      // «almuerzo 15» son 15 mil solo en pesos; en dólares son 15.
      smallMeansThousands: region.currency == 'COP',
      receivedLabel: ref.read(trProvider)('Pago recibido'),
      // «Prima del seguro» o «sueldo de la empleada» son gastos: al escribir solo cuenta un verbo.
      nounsMeanIncome: false,
    );
    if (_manualAmount && read.amount != null) {
      return (
        amount: null,
        options: const [],
        description: text.trim(),
        date: null,
        type: read.type,
        incomeCue: read.incomeCue,
      );
    }
    return (
      amount: _manualAmount ? null : read.amount,
      options: _manualAmount ? const [] : read.options,
      description: read.description,
      date: read.dateSaid ? read.date : null,
      type: read.type,
      incomeCue: read.incomeCue,
    );
  }

  /// Lo que se guarda como descripción: al anotar, lo leído; al editar, lo escrito.
  String get _descriptionToSave => _editing ? _description.text : _read(_description.text).description;

  /// Al escribir en «¿En qué fue?» (solo al anotar): se vuelve a leer todo el texto. El monto de su
  /// casilla no se pisa y el tipo cambia solo si la persona no lo eligió.
  void _write(String text) {
    final read = _read(text);
    _edit('description', () {
      _options = read.options.length > 1 ? read.options : const [];
      if (read.date case final date?) _setDate(date);
      if (!_manualAmount) _amount = read.amount == null ? '' : _raw(read.amount!);
    });
    if (_typeTouched) return;
    _incomeCue = read.incomeCue;
    if (read.type != _type) _applyType(read.type);
  }

  /// Al escribir en «Monto»: si el monto venía de la descripción, la descripción queda sin él.
  void _typeAmount(String raw) => _edit('amount', () {
    if (!_editing && !_manualAmount) _description.text = _read(_description.text).description;
    _options = const [];
    _manualAmount = true;
    _amount = raw;
  });

  /// «¿Cuál es el monto?»: el precio o el total; la descripción queda sin el número.
  void _pickOption(double value) => _edit('amount', () {
    _description.text = _read(_description.text).description;
    _manualAmount = true;
    _amount = _raw(value);
  });

  /// applyDraft de Anotar.jsx: lo dictado ya viene separado; el monto va a su casilla y el resto a
  /// «¿En qué fue?». La fecha cambia solo si se dijo. El tipo es el de lo dicho, salvo un ingreso
  /// elegido a mano (o en `?tipo=`). De viaje no se guarda directo: en el formulario se elige la moneda.
  Future<void> _dictate() async {
    final draft = await showVoiceSheet(
      context,
      type: _typeChosen ? _type : null,
      canSave: _local(ref.read(appRegionProvider)) == null,
      categoryChosen: _category != null,
      date: _date,
    );
    if (draft == null || !mounted) return;
    _typeTouched = true;
    _edit('description', () {
      _manualAmount = _manualAmount || draft.amount != null;
      _options = const [];
      if (draft.amount case final amount?) _amount = _raw(amount);
      _description.text = draft.description;
      if (draft.date case final date?) _setDate(date);
    });
    _applyType(draft.type);
    // «Guardar gasto» de la hoja: el mismo guardado que el botón de abajo (mismo localId, cola sin
    // conexión, regla de la tarjeta y cierre). El monto grande ya se confirmó en la hoja.
    if (draft.save) {
      final amount = draft.amount!;
      _askBig = needsBigConfirm(amount) ? amount : null;
      await _save();
    }
  }

  void _applyType(MovementType type) {
    if (type == _type) return; // tocar el mismo tipo no borra la categoría
    setState(() {
      // La categoría era del otro tipo.
      _type = type;
      _category = null;
      _askBig = null;
      // Al volver a gasto vuelve la tarjeta de `?tarjeta=` (o efectivo), no la última tocada
      // (Anotar.jsx:423). Al editar, la web conserva lo elegido.
      if (!_editing) _card = type == MovementType.expense ? widget.initialCard : null;
    });
    widget.onTypeChanged?.call(type);
    widget.onDirty?.call(_dirty);
  }

  /// Lo que lleva «Más detalles» cerrado: cómo se pagó (gastos) y cuántos soportes. Un ingreso sin
  /// soportes dice qué hay adentro.
  String _detailsSummary(Tr t, {required String? card}) {
    final files = _files.isEmpty
        ? ''
        : t(' · {length} soporte{v2}', {'length': _files.length, 'v2': _files.length == 1 ? '' : 's'});
    if (_expense) return '${card == null ? t('Efectivo o débito') : t('Tarjeta')}$files';
    // El texto de los soportes empieza con « · » en todos los idiomas: sin «Pagado con» delante, sobra.
    return files.isEmpty ? t('Soportes') : files.replaceFirst(' · ', '');
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final format = formatFor(region);
    final amount = moneyValue(_amount);
    // Como la web: sin tarjetas (o si no cargan) «Pagado con» no aparece.
    final cards = _expense ? _known(ref.watch(cardsProvider(ref.watch(accountProvider)))) : null;
    final card = _sentCard(cards);
    final shown = _tried
        ? movementProblems(
            t,
            type: _type,
            amount: amount,
            description: _descriptionToSave,
            date: _date,
            today: _today(),
            editing: _editing,
            savedDate: _saved?.date,
            card: card,
            installments: _installments.text,
          )
        : const <String, String>{};
    String? problem(String field) => shown[field] ?? _serverFields[field];
    final local = _local(region);
    final foreign = _foreign(region, watch: true);
    // El monto se escribe con los separadores de la moneda en que se pagó.
    final fieldFormat = foreign == null
        ? format
        : formatFor(Region(country: region.country, currency: foreign.currency, language: region.language));
    // Lo que se guarda, en la moneda principal (null mientras no haya tasa).
    final inMain = foreign == null || amount == null
        ? amount
        : (foreign.rate > 0 ? _inMain(amount, foreign.rate) : null);
    // Los avisos del campo («¿faltan ceros?») piensan en la moneda propia.
    final hint = foreign != null
        ? null
        : describeAmount(_amount, format: format, inPesos: region.currency == 'COP', t: t);
    final confirming = _askBig != null && _askBig == inMain;
    final typedRate = _rate.text.trim().isNotEmpty;
    final String? conversion;
    if (foreign == null) {
      conversion = null;
    } else if (foreign.fetched.isLoading && !typedRate) {
      conversion = t('Buscando la tasa del día…');
    } else if (foreign.rate > 0) {
      final rate = foreign.rate;
      final fetched = foreign.fetched.value;
      conversion = [
        if (inMain != null && inMain > 0) '\u2248 ${format.money(inMain)} · ',
        if (rate >= 1)
          '1 ${foreign.currency} = ${format.money(rate)}'
        else
          '1 ${region.currency} = ${fieldFormat.money((100 / rate).round() / 100)} ${foreign.currency}',
        if (fetched != null && fetched.stale && !typedRate)
          t(' (del {date})', {'date': shortDate(parseIsoDay(fetched.date), region)}),
      ].join();
    } else {
      conversion = t('No pudimos traer la tasa. Escríbela abajo.');
    }
    final rateMissing = foreign != null && _tried && !(foreign.rate > 0);
    // Lo creó otra sección (RIN-009): aquí solo se cambian descripción, categoría y reflexión.
    final link = _saved?.link;

    final String saveLabel;
    if (confirming) {
      saveLabel = _editing
          ? t('Sí, guardar')
          : t('Sí, guardar {converted}', {'converted': format.money(inMain ?? amount!)});
    } else if (_editing) {
      saveLabel = t('Guardar cambios');
    } else {
      final base = _expense ? t('Guardar gasto') : t('Guardar ingreso');
      saveLabel = inMain != null && inMain > 0 ? '$base · ${format.money(inMain)}' : base;
    }

    // «Pagado con» y «Cuotas» (Anotar.jsx:684-714, TransactionForm.jsx:216-231). Cuotas solo con una
    // tarjeta elegida de la lista.
    final paidWith = <Widget>[
      if (cards != null && cards.isNotEmpty && link == null) ...[
        const SizedBox(height: RindeSpace.s5),
        PaidWithPicker(
          cards: cards,
          value: card,
          error: problem('card'),
          onChanged: (id) => _edit('card', () => _card = id),
        ),
        if (card != null && cards.any((c) => c.id == card)) ...[
          const SizedBox(height: RindeSpace.s5),
          RindeTextField(
            controller: _installments,
            focusNode: _installmentsFocus,
            enabled: !_saving,
            label: t('Cuotas'),
            // La ayuda solo está en Anotar (en la edición de la web va sin ella).
            helper: _editing ? null : t('De 1 a 48. A más de una cuota el banco suele cobrar intereses.'),
            keyboardType: TextInputType.number,
            // 3 cifras: «120» se ve y recibe su error en vez de quedar «12» en silencio.
            maxLength: 3,
            serverError: problem('installments'),
            onChanged: (_) => _edit('installments', () {}),
          ),
        ],
      ],
    ];

    final date = _DateQuickPick(
      key: _dateKey,
      value: _date,
      today: _today(),
      region: region,
      error: problem('date'),
      onChanged: (d) => _edit('date', () => _date = d),
    );

    final form = <Widget>[
      if (link != null) ...[
        RindeBanner(tone: RindeBannerTone.info, message: t(linkedMovementMessage(link))),
        const SizedBox(height: RindeSpace.s5),
      ],
      // Arriba de todo, como TransactionEdit.jsx: se lee antes de tocar el monto.
      if (_saved?.original case final original?) ...[
        RindeBanner(
          tone: RindeBannerTone.info,
          message:
              '${t('Lo pagaste en')} ${original.currency}${t('. Si cambias el monto, queda en')} '
              '${region.currency} ${t('sin la conversión.')}',
        ),
        const SizedBox(height: RindeSpace.s5),
      ],
      RindeSegmented<MovementType>(
        semanticLabel: t('Tipo de movimiento'),
        options: {MovementType.expense: t('Gasto'), MovementType.income: t('Ingreso')},
        value: _type,
        onChanged: _saving || link != null ? null : _pickType,
      ),
      const SizedBox(height: RindeSpace.s5),
      // La fecha va segunda, a la vista: anotar lo de ayer no debe esconderse ni quedar al final.
      if (link == null) ...[date, const SizedBox(height: RindeSpace.s5)],
      // De viaje: se paga en la moneda de allá (por defecto) o en la propia (Anotar.jsx).
      if (local != null && link == null) ...[
        RindeSegmented<String>(
          semanticLabel: t('Moneda del gasto'),
          options: {local: local, region.currency: region.currency},
          value: foreign?.currency ?? region.currency,
          onChanged: _saving
              ? null
              : (next) => setState(() {
                  _currency = next;
                  _rate.clear();
                  _editingRate = false;
                }),
        ),
        const SizedBox(height: RindeSpace.s3),
      ],
      RindeMoneyField(
        value: _amount,
        format: fieldFormat,
        label: _editing ? '${t('Monto')} (${region.currency})' : '${t('Monto')} *',
        semanticLabel: t('Monto'),
        prominent: true,
        focusNode: _amountFocus,
        autofocus: !_editing,
        enabled: !_saving && link == null,
        textInputAction: TextInputAction.next,
        onSubmitted: (_) => _descriptionFocus.requestFocus(),
        errorText: problem('amount'),
        message: hint?.message,
        messageTone: hint?.tone ?? RindeMoneyMessageTone.info,
        onChanged: _editing ? (raw) => _edit('amount', () => _amount = raw) : _typeAmount,
      ),
      // En otra moneda: cuánto es en la propia y con qué tasa. La tasa se puede corregir.
      if (foreign != null) ...[
        const SizedBox(height: RindeSpace.s2),
        Semantics(
          liveRegion: true,
          child: Wrap(
            spacing: RindeSpace.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(conversion!, style: RindeType.meta.copyWith(color: p.ink.withValues(alpha: 0.7))),
              if (!_editingRate && foreign.rate > 0)
                RindeTextLink(label: t('Corregir tasa'), onPressed: _saving ? null : _fixRate),
            ],
          ),
        ),
        if (_editingRate || (foreign.fetched.hasError && !foreign.fetched.isLoading)) ...[
          const SizedBox(height: RindeSpace.s3),
          RindeTextField(
            controller: _rate,
            focusNode: _rateFocus,
            enabled: !_saving,
            label: '1 ${foreign.currency} ${t('= ¿cuántos')} ${region.currency}?',
            hint: foreign.fetched.value == null
                ? null
                : '${foreign.fetched.value!.rate}'.replaceAll('.', format.decimal),
            helper: rateMissing ? null : t('La de tu banco o casa de cambio, si la sabes.'),
            serverError: rateMissing ? t('Escribe la tasa para poder convertir.') : null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ],
      // «2 almuerzos de 12 mil»: ¿el precio o el total? (Anotar.jsx).
      if (_options.length > 1) ...[
        const SizedBox(height: RindeSpace.s2),
        Semantics(
          container: true,
          label: t('¿Cuál es el monto?'),
          child: Wrap(
            spacing: RindeSpace.s2,
            runSpacing: RindeSpace.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                t('¿Cuál es el monto?'),
                style: RindeType.meta.copyWith(color: p.ink.withValues(alpha: 0.7)),
              ),
              for (final value in _options)
                ChoiceChipButton(
                  label: fieldFormat.money(value),
                  selected: amount == value,
                  onTap: () => _pickOption(value),
                ),
            ],
          ),
        ),
      ],
      const SizedBox(height: RindeSpace.s5),
      RindeTextField(
        controller: _description,
        // Al anotar, la chispa: aquí se entiende cómo se habla («almuerzo 15 mil»).
        leading: _editing ? null : RindeIcon(RindeIcons.sparkles, size: 20, color: p.brand),
        suffix: _editing
            ? null
            : IconButton(
                tooltip: t('Dictarlo'),
                onPressed: _saving ? null : _dictate,
                icon: RindeIcon(RindeIcons.mic, size: 20, color: p.brand),
              ),
        helper: _editing
            ? null
            : _expense
            ? t('O toca el micrófono y dilo: «almuerzo 15 mil» llena las dos casillas.')
            : t('O toca el micrófono y dilo: «me pagaron 300 mil» llena las dos casillas.'),
        focusNode: _descriptionFocus,
        enabled: !_saving,
        label: _editing ? t('Descripción') : '${t(_expense ? '¿En qué fue?' : '¿De qué fue?')} *',
        hint: _editing
            ? t('Almuerzo en el restaurante')
            : t(_expense ? 'almuerzo, taxi, arriendo…' : 'salario, venta, freelance…'),
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        serverError: problem('description'),
        onChanged: _editing ? (_) => _edit('description', () {}) : _write,
      ),
      if (_incomeCue case final cue? when !_typeTouched && !_expense) ...[
        const SizedBox(height: RindeSpace.s2),
        RindeBanner(
          tone: RindeBannerTone.info,
          message: t('Lo marcamos como ingreso por «{phrase}».', {'phrase': cue}),
          action: RindeTextLink(
            label: t('Era un gasto'),
            onPressed: _saving ? null : () => _pickType(MovementType.expense),
          ),
        ),
      ],
      const SizedBox(height: RindeSpace.s5),
      MovementCategoryPicker(
        type: _type,
        value: _category,
        editing: _editing,
        error: problem('category'),
        onChanged: (c) => _edit('category', () => _category = c),
      ),
      if (_editing) ...paidWith,
      if (!_editing) ...[
        const SizedBox(height: RindeSpace.s5),
        _Details(
          open: _details,
          summary: _detailsSummary(t, card: card),
          onToggle: () => setState(() => _details = !_details),
          children: [
            ...paidWith,
            if (widget.onFilesChanged case final changed?)
              AttachmentPicker(
                files: _files,
                onChanged: (files) {
                  setState(() => _files = files);
                  changed(files);
                },
              ),
          ],
        ),
      ],
      // Al editar, los soportes se suben o borran al instante (TransactionEdit.jsx).
      if (_saved case final saved? when _editing) AttachmentsPanel(movementId: saved.id),
    ];

    final footer = <Widget>[
      if (_error case final error?) ...[
        RindeBanner(message: t(error)),
        const SizedBox(height: RindeSpace.s3),
      ],
      if (confirming) ...[
        BigAmountWarning(
          // Lo que se va a guardar: de viaje, ya convertido a la moneda principal.
          question: '${t('¿Seguro que son')} ${format.money(inMain ?? amount!)}?',
          detail: t(
            'Es un monto muy alto: revisa que no sobre un cero. Si está bien, toca de nuevo para guardar.',
          ),
        ),
        const SizedBox(height: RindeSpace.s3),
      ],
      RindeButton(label: saveLabel, loading: _saving, loadingLabel: t('Guardando…'), onPressed: _save),
      if (_editing) ...[
        const SizedBox(height: RindeSpace.s2),
        RindeButton(
          label: t('Cancelar'),
          variant: RindeButtonVariant.outline,
          onPressed: _saving ? null : _close,
        ),
      ],
    ];

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s2, RindeSpace.s4, RindeSpace.s6),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: RindeSpace.readableColumn),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: form),
              ),
            ),
          ),
        ),
        // Fijo abajo, siempre a la vista; con letra grande se desplaza en vez de tapar el formulario.
        DecoratedBox(
          decoration: BoxDecoration(
            color: p.canvas,
            border: Border(top: BorderSide(color: p.line)),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s3, RindeSpace.s4, RindeSpace.s4),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: RindeSpace.readableColumn),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: footer),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Píldora elegible de 48 de alto (ChipGroup y los botones de categoría de la web).
class ChoiceChipButton extends StatelessWidget {
  const ChoiceChipButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.semanticsLabel,
    this.pill = false,
    this.leading,
  });

  final String label;

  /// Píldora blanca con borde; la elegida en violeta claro con letra violeta (ChipGroup.jsx): Fecha
  /// y «Pagado con». Sin ella, el botón de categoría de Anotar.
  final bool pill;

  /// Ícono antes del texto (la chispa de «Que la elija la IA»).
  final RindeIcons? leading;

  /// Lo que oye el lector en vez de [label] (con montos ocultos, `money.spoken(label)`).
  final String? semanticsLabel;
  final bool selected;

  /// null: deshabilitada (atenuada, y el lector la dice no disponible).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg = pill
        ? (selected ? p.brand : p.ink.withValues(alpha: 0.7))
        : (selected ? RindeBrand.white : p.ink);
    final shape = pill
        ? StadiumBorder(side: BorderSide(color: selected ? p.brand : p.ink.withValues(alpha: 0.12)))
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(RindeRadius.sm));
    final chip = Semantics(
      container: true,
      button: true,
      selected: selected,
      enabled: onTap == null ? false : null,
      child: Material(
        color: pill ? (selected ? p.brandSoft : p.surface) : (selected ? p.brandSolid : p.brandSoft),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: RindeSize.tapTarget, minWidth: RindeSize.tapTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s3, vertical: RindeSpace.s2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: RindeSpace.s1,
                children: [
                  if (leading case final icon?) RindeIcon(icon, size: 14, color: fg),
                  Flexible(
                    child: Text(
                      label,
                      semanticsLabel: semanticsLabel,
                      style: pill
                          ? RindeType.small.w(FontWeight.w500).copyWith(color: fg)
                          : RindeType.meta.w(FontWeight.w600).copyWith(color: fg),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return onTap == null ? Opacity(opacity: 0.5, child: chip) : chip;
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: RindeSpace.s2),
    child: Semantics(
      header: true,
      child: Text(text, style: RindeType.eyebrow.copyWith(color: context.palette.inkMuted)),
    ),
  );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: RindeSpace.s2),
    child: Semantics(
      liveRegion: true,
      child: Text(text, style: RindeType.small.copyWith(color: context.palette.negative)),
    ),
  );
}

/// Categoría: «Que la elija la IA» (null, la decide el servidor al guardar) o una del catálogo. Las
/// usadas hace poco van primero; «Ver todas» abre la hoja con todas, con su ícono.
class MovementCategoryPicker extends ConsumerWidget {
  const MovementCategoryPicker({
    super.key,
    required this.type,
    required this.value,
    required this.editing,
    required this.onChanged,
    this.error,
  });

  final MovementType type;
  final String? value;
  final bool editing;
  final String? error;
  final ValueChanged<String?> onChanged;

  Future<void> _showAll(BuildContext context, Tr t, List<CategoryOption> catalog) async {
    // Un registro: elegir «Sugerir con IA» (null) no es lo mismo que cerrar la hoja.
    final picked = await showAccountSheet<({String? key})>(
      context,
      title: t('Todas las categorías'),
      child: Builder(
        builder: (sheet) => CategoryGrid(
          options: catalog,
          value: value,
          allowAuto: true,
          createType: type == MovementType.income ? 'ingreso' : 'gasto',
          autoLabel: t('Que la elija la IA'),
          onChanged: (key) => Navigator.of(sheet).pop((key: key)),
        ),
      ),
    );
    if (picked != null) onChanged(picked.key);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final categories = ref.watch(movementCategoriesProvider(ref.watch(accountProvider)));
    final catalog = categories.value?.of(type) ?? const <CategoryOption>[];
    final recent = RecentCategories.of(ref.watch(recentCategoriesProvider).value ?? const [], type);
    final list = [
      for (final key in recent) ...catalog.where((c) => c.key == key),
      ...catalog.where((c) => !recent.contains(c.key)),
    ];
    // Una elegida que ya no está en el catálogo (se borró) sigue a la vista.
    final missing = value != null && !list.any((c) => c.key == value) && categories.hasValue;
    final visible = list.take(_visibleCategories).toList();
    // La elegida en «Ver todas» se ve aunque no esté entre las primeras.
    if (!visible.any((c) => c.key == value)) visible.addAll(list.where((c) => c.key == value));
    String name(CategoryOption c) => c.custom ? c.name : t(c.name);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Legend(t('Categoría')),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChipButton(
              leading: RindeIcons.sparkles,
              label: t('Que la elija la IA'),
              selected: value == null,
              onTap: () => onChanged(null),
            ),
            if (missing) ChoiceChipButton(label: value!, selected: true, onTap: () {}),
            for (final c in visible)
              ChoiceChipButton(label: name(c), selected: c.key == value, onTap: () => onChanged(c.key)),
            if (list.length > _visibleCategories)
              RindeTextLink(
                button: true,
                label: t('Ver todas'),
                style: RindeType.meta.w(FontWeight.w600),
                onPressed: () => _showAll(context, t, catalog),
              ),
            // Crear una propia sin salir; queda elegida (NewCategoryDialog de Anotar.jsx).
            RindeTextLink(
              button: true,
              label: t('Nueva'),
              leading: RindeIcons.plus,
              style: RindeType.meta.w(FontWeight.w600),
              onPressed: () async {
                final key = await showNewCategorySheet(
                  context,
                  type: type == MovementType.income ? 'ingreso' : 'gasto',
                );
                if (key != null) onChanged(key);
              },
            ),
          ],
        ),
        if (categories.isLoading)
          // Del alto de una fila de categorías: al llegar, el formulario no salta.
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              container: true,
              label: t('Cargando…'),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: p.ink),
                child: const RindeSkeleton(width: double.infinity, height: 36, radius: RindeRadius.pill),
              ),
            ),
          )
        else if (categories.hasError && !categories.hasValue)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: RindeTextLink(
              label: t('Reintentar'),
              onPressed: () => ref.invalidate(movementCategoriesProvider),
            ),
          ),
        if (editing && value == null)
          Padding(
            padding: const EdgeInsets.only(top: RindeSpace.s2),
            child: Row(
              spacing: RindeSpace.s1,
              children: [
                RindeIcon(RindeIcons.sparkles, size: 14, color: p.brand),
                Expanded(
                  child: Text(
                    t('La clasificamos por ti al guardar.'),
                    style: RindeType.small.copyWith(color: p.inkMuted),
                  ),
                ),
              ],
            ),
          ),
        if (error != null) _ErrorText(error!),
      ],
    );
  }
}

/// «Pagado con»: «Efectivo o débito» (null) o una tarjeta, con la etiqueta de la lista de Tarjetas.
/// También lo usa la hoja «Confirmar pago» de Por confirmar.
class PaidWithPicker extends ConsumerWidget {
  const PaidWithPicker({
    super.key,
    required this.cards,
    required this.value,
    required this.onChanged,
    this.error,
  });

  final List<CreditCard> cards;
  final String? value;
  final String? error;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Legend(t('Pagado con')),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChipButton(
              pill: true,
              label: t('Efectivo o débito'),
              selected: value == null,
              onTap: () => onChanged(null),
            ),
            for (final c in cards)
              ChoiceChipButton(
                pill: true,
                label: cardListLabel(t, network: c.network, name: c.name, last4: c.last4),
                selected: value == c.id,
                onTap: () => onChanged(c.id),
              ),
          ],
        ),
        if (error != null) _ErrorText(error!),
      ],
    );
  }
}

/// DateQuickPick: «Hoy», «Ayer» u «Otra fecha» (hasta hoy).
class _DateQuickPick extends ConsumerStatefulWidget {
  const _DateQuickPick({
    super.key,
    required this.value,
    required this.today,
    required this.region,
    required this.onChanged,
    this.error,
  });

  final String value;
  final String today;
  final Region region;
  final String? error;
  final ValueChanged<String> onChanged;

  @override
  ConsumerState<_DateQuickPick> createState() => _DateQuickPickState();
}

class _DateQuickPickState extends ConsumerState<_DateQuickPick> {
  String get _yesterday => _dayBefore(widget.today);

  Future<void> _pick() async {
    final last = DateTime.parse(widget.today);
    final current = DateTime.parse(widget.value);
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(last) ? last : current,
      firstDate: DateTime(2000),
      lastDate: last,
      helpText: ref.read(trProvider)('Fecha del movimiento'),
    );
    if (picked == null || !mounted) return;
    widget.onChanged(isoDay(picked));
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    // El chip sale solo de la fecha: si cambia al escribir o dictar («ayer taxi»), el chip la sigue.
    final mode = widget.value == widget.today
        ? 'today'
        : widget.value == _yesterday
        ? 'yesterday'
        : 'other';
    final year = widget.value.substring(0, 4);
    final label =
        '${dayAndMonth(widget.value, widget.region)}'
        '${year == widget.today.substring(0, 4) ? '' : ' $year'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Legend(t('Fecha')),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChipButton(
              pill: true,
              label: t('Hoy'),
              selected: mode == 'today',
              onTap: () => widget.onChanged(widget.today),
            ),
            ChoiceChipButton(
              pill: true,
              label: t('Ayer'),
              selected: mode == 'yesterday',
              onTap: () => widget.onChanged(_yesterday),
            ),
            ChoiceChipButton(pill: true, label: t('Otra fecha'), selected: mode == 'other', onTap: _pick),
          ],
        ),
        if (mode == 'other')
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Semantics(
              label: t('Fecha del movimiento'),
              child: RindeTextLink(
                button: true,
                label: label,
                leading: RindeIcons.calendarRange,
                style: RindeType.bodyMedium,
                onPressed: _pick,
              ),
            ),
          ),
        if (widget.error != null) _ErrorText(widget.error!),
      ],
    );
  }
}

/// «Más detalles»: plegado, con el resumen de lo que lleva.
class _Details extends ConsumerWidget {
  const _Details({required this.open, required this.summary, required this.onToggle, required this.children});

  final bool open;
  final String summary;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: RindeRadius.brX2,
        border: Border.all(color: p.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              onTap: onToggle,
              borderRadius: RindeRadius.brX2,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: RindeSize.tapTarget),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: t('Más detalles'),
                            style: RindeType.control.w(FontWeight.w600).copyWith(color: p.ink),
                            children: [
                              TextSpan(
                                text: ' · $summary',
                                style: RindeType.control.copyWith(color: p.inkMuted),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: RindeSpace.s2),
                      RotatedBox(
                        quarterTurns: open ? 2 : 0,
                        child: RindeIcon(RindeIcons.chevronDown, size: 20, color: p.ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (open) ...[
            Divider(height: 1, color: p.line),
            Padding(
              padding: const EdgeInsets.all(RindeSpace.s4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ],
        ],
      ),
    );
  }
}

/// «¿Seguro que son…?» (BigAmountWarning.jsx): precaución en amarillo con el triángulo.
class BigAmountWarning extends StatelessWidget {
  const BigAmountWarning({super.key, required this.question, required this.detail});

  final String question;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.caution.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(RindeRadius.sm),
          border: Border.all(color: p.caution.withValues(alpha: 0.4)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(RindeSpace.s3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: RindeSpace.s3,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: RindeIcon(RindeIcons.triangleAlert, size: 20, color: p.caution),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: question,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: ' $detail'),
                    ],
                  ),
                  style: RindeType.small.copyWith(color: p.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// El día anterior a [iso] (AAAA-MM-DD), en días de calendario: restar 24 horas falla el día después
/// del cambio de hora (en Nueva York, el 9 de marzo menos 24 h cae el 7 a las 23:00).
String _dayBefore(String iso) {
  final d = parseIsoDay(iso);
  return isoDay(DateTime(d.year, d.month, d.day - 1));
}
