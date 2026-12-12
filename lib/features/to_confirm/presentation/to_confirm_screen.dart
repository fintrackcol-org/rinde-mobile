import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/region/region_provider.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/confirm_inline.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_skeleton.dart';
import '../../../design/widgets/rinde_text_field.dart';
import '../../auth/application/session_controller.dart';
import '../../cards/application/cards_providers.dart' show cardsProvider;
import '../../cards/data/card_models.dart' show CreditCard;
import '../../home/application/home_providers.dart' show todayProvider;
import '../../home/data/home_models.dart' show readMoney;
import '../../home/presentation/widgets/home_money.dart';
import '../../home/presentation/widgets/home_tap.dart' show HomeSurface;
import '../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../movements/presentation/list/movement_dates.dart';
import '../../movements/application/movements_controller.dart' show movementCategoriesProvider;
import '../../movements/presentation/record/movement_form.dart' show PaidWithPicker;
import '../../shell/presentation/pushed_frame.dart';
import '../../shell/presentation/rinde_tab_scaffold.dart' show RindeTab, toConfirmTab;
import '../application/to_confirm_writer.dart';
import '../data/to_confirm_repository.dart';
import '../../movements/presentation/widgets/category_grid.dart';
import '../../../design/widgets/rinde_sheet.dart';
import '../../../core/network/online.dart';

/// `/app/por-confirmar` (PendingPayments.jsx): pagos con Apple Pay que esperan aprobación (FT-0047).
/// Confirmar anota el gasto (hoja «Confirmar pago»); descartar no anota nada. Sin pantalla anterior,
/// atrás va a Planear en el iPhone y al Inicio en Android (de donde se abre).
class ToConfirmScreen extends ConsumerStatefulWidget {
  const ToConfirmScreen({super.key});

  @override
  ConsumerState<ToConfirmScreen> createState() => _ToConfirmScreenState();
}

class _ToConfirmScreenState extends ConsumerState<ToConfirmScreen> {
  /// Anotado (nivel 2 del Punto 9, violeta) o descartado (neutro: no se guardó nada).
  (String, RindeBannerTone)? _notice;

  /// Los que ya se confirmaron o descartaron: salen de la lista sin esperar a que llegue la recarga.
  final _resolved = <String>{};

  Future<void> _confirm(IncomingPayment payment) async {
    setState(() => _notice = null);
    final description = await showRindeSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ConfirmSheet(payment: payment),
    );
    if (description == null || !mounted) return;
    final t = ref.read(trProvider);
    _resolved.add(payment.id);
    setState(
      () => _notice = (
        t('Anotado: {description}, {amount}.', {
          'description': description,
          'amount': moneyOf(ref)(payment.amount),
        }),
        RindeBannerTone.confirm,
      ),
    );
  }

  /// Lo llama la confirmación en línea de la fila, que muestra la espera y el error si falla.
  Future<void> _discard(IncomingPayment payment) async {
    final t = ref.read(trProvider);
    setState(() => _notice = null);
    await ref.read(toConfirmWriterProvider).discard(payment);
    _resolved.add(payment.id);
    if (mounted) {
      setState(
        () => _notice = (
          t('Descartado: {merchant}. No se anotó nada.', {'merchant': payment.merchant}),
          RindeBannerTone.neutral,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final async = ref.watch(toConfirmListProvider(account));
    final money = moneyOf(ref);
    final items = async.value?.where((p) => !_resolved.contains(p.id)).toList();
    final online = isOnline(ref);

    final children = <Widget>[
      Text(
        t('Pagos con Apple Pay que llegaron desde tu iPhone.'),
        style: RindeType.body.copyWith(color: p.inkMuted),
      ),
      const SizedBox(height: RindeSpace.s4),
      // PendingPayments.jsx: sin red no se puede ver ni confirmar; los botones se apagan antes de fallar.
      if (!online) ...[
        Semantics(
          liveRegion: true,
          child: Text(
            t('Necesitas conexión para ver o confirmar tus pagos.'),
            style: RindeType.small.copyWith(color: p.inkMuted),
          ),
        ),
        const SizedBox(height: RindeSpace.s3),
      ],
      if (async.hasError && !async.isLoading && items == null)
        RindeBanner(
          message: moneyErrorText(async.error!, t),
          action: RindeTextLink(
            label: t('Reintentar'),
            onPressed: () => ref.invalidate(toConfirmListProvider(account)),
          ),
        )
      else if (items == null)
        const RindeSkeletonList()
      else ...[
        if (_notice case (final notice, final tone)) ...[
          RindeBanner(
            tone: tone,
            message: notice,
            semanticsLabel: money.spoken(notice),
            action: RindeTextLink(label: t('Ver movimientos'), onPressed: () => context.go(Routes.movements)),
          ),
          const SizedBox(height: RindeSpace.s4),
        ],
        if (items.isEmpty)
          HomeSurface(
            padding: const EdgeInsets.all(RindeSpace.s5),
            child: Text(
              t(
                'No hay pagos por revisar. Cuando pagues con Apple Pay, el pago llega aquí y tú decides si se anota.',
              ),
              textAlign: TextAlign.center,
              style: RindeType.body.copyWith(color: p.inkMuted),
            ),
          )
        else ...[
          HomeSurface(
            padding: const EdgeInsets.all(RindeSpace.s5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  items.length == 1
                      ? t('1 pago sin revisar')
                      : t('{length} pagos sin revisar', {'length': items.length}),
                  style: RindeType.small.copyWith(color: p.inkMuted),
                ),
                const SizedBox(height: RindeSpace.s1),
                MoneyText(
                  money(readMoney(items.fold(0, (sum, i) => sum + (i.amount * 100).round()) / 100)!),
                  money: money,
                  style: RindeType.figure.w(FontWeight.w600).copyWith(color: p.ink),
                ),
              ],
            ),
          ),
          const SizedBox(height: RindeSpace.s4),
          Semantics(
            key: const ValueKey('pagos-por-confirmar'),
            container: true,
            label: t('Pagos por confirmar'),
            // Cada pago con sus botones: si no, TalkBack lee todos los pagos y después todos los «Confirmar».
            explicitChildNodes: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: RindeSpace.s2,
              children: [
                for (final payment in items)
                  _PaymentRow(
                    key: ValueKey(payment.id),
                    payment: payment,
                    money: money,
                    online: online,
                    onConfirm: () => _confirm(payment),
                    onDiscard: () => _discard(payment),
                  ),
              ],
            ),
          ),
        ],
      ],
    ];

    return PushedFrame(
      title: t('Por confirmar'),
      fallback: toConfirmTab() == RindeTab.plan ? Routes.plan : Routes.app,
      child: RefreshIndicator(
        color: p.brandSolid,
        backgroundColor: p.surface,
        onRefresh: () async {
          ref.invalidate(toConfirmListProvider(account));
          await ref.read(toConfirmListProvider(account).future).then((_) {}, onError: (_) {});
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s2, RindeSpace.s4, RindeSpace.s6),
          children: children,
        ),
      ),
    );
  }
}

/// Un pago de la lista (PaymentRow de la web). «Descartar» no se puede deshacer: pregunta antes, en
/// el lugar de los botones, para que un toque de más junto a «Confirmar» no borre el pago.
class _PaymentRow extends ConsumerStatefulWidget {
  const _PaymentRow({
    super.key,
    required this.payment,
    required this.money,
    required this.online,
    required this.onConfirm,
    required this.onDiscard,
  });

  final IncomingPayment payment;
  final HomeMoney money;

  /// Sin red los dos botones se apagan (sin la rueda de «cargando»).
  final bool online;
  final VoidCallback onConfirm;
  final Future<void> Function() onDiscard;

  @override
  ConsumerState<_PaymentRow> createState() => _PaymentRowState();
}

class _PaymentRowState extends ConsumerState<_PaymentRow> {
  bool _asking = false;

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final payment = widget.payment;
    final money = widget.money;
    final online = widget.online;
    final day = relativeDay(payment.date, ref.watch(todayProvider), region, t);
    final buttons = [
      RindeButton(
        label: t('Confirmar'),
        size: RindeButtonSize.sm,
        leading: const RindeIcon(RindeIcons.check, size: 16, color: Colors.white),
        onPressed: online ? widget.onConfirm : null,
      ),
      RindeButton(
        label: t('Descartar'),
        semanticsLabel: t('Descartar el pago en {merchant}', {'merchant': payment.merchant}),
        size: RindeButtonSize.sm,
        variant: RindeButtonVariant.ghost,
        leading: RindeIcon(RindeIcons.x, size: 16, color: p.inkMuted),
        onPressed: online ? () => setState(() => _asking = true) : null,
      ),
    ];
    return HomeSurface(
      padding: const EdgeInsets.all(RindeSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(payment.merchant, style: RindeType.bodyMedium.copyWith(color: p.ink)),
              ),
              const SizedBox(width: RindeSpace.s3),
              MoneyText(
                money(payment.amount),
                money: money,
                style: RindeType.bodyMedium.w(FontWeight.w600).copyWith(color: p.ink),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            payment.card == null ? day : '$day · ${payment.card}',
            style: RindeType.small.copyWith(color: p.inkMuted),
          ),
          if (payment.possibleDuplicate) ...[
            const SizedBox(height: RindeSpace.s1),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: RindeIcon(RindeIcons.triangleAlert, size: 16, color: p.caution),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    t('Puede que ya lo hayas anotado: hay un gasto igual por esos días.'),
                    style: RindeType.small.w(FontWeight.w500).copyWith(color: p.caution),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: RindeSpace.s3),
          if (_asking)
            ConfirmInline(
              startConfirming: true,
              icon: RindeIcons.x,
              label: t('Descartar'),
              question: t('¿Descartar este pago? No se anota y no lo puedes recuperar.'),
              confirmLabel: t('Sí, descartar'),
              cancelLabel: t('Cancelar'),
              onCancel: () => setState(() => _asking = false),
              onConfirm: widget.onDiscard,
              errorText: (e) => moneyErrorText(e, t),
            )
          // Con la letra agrandada, uno debajo del otro: a 320 de ancho «Confirmar» se partía.
          else if (largeText(context))
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: RindeSpace.s2, children: buttons)
          else
            Row(
              spacing: RindeSpace.s2,
              children: [for (final b in buttons) Expanded(child: b)],
            ),
        ],
      ),
    );
  }
}

/// Hoja «Confirmar pago» (ConfirmForm de la web): la descripción (el comercio, editable), la
/// categoría (o que la elija la IA) y «Pagado con», como en Anotar: con tarjeta el gasto no resta de
/// Mi plata hasta pagarla. Arranca con la tarjeta de Wallet si coincide sin duda ([walletCardMatch]);
/// si no, «Efectivo o débito». Devuelve la descripción anotada al confirmar.
class _ConfirmSheet extends ConsumerStatefulWidget {
  const _ConfirmSheet({required this.payment});
  final IncomingPayment payment;

  @override
  ConsumerState<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends ConsumerState<_ConfirmSheet> {
  late final _description = TextEditingController(text: widget.payment.merchant);
  String? _category;

  /// La tarjeta que eligió la persona (null = «Efectivo o débito»); antes de tocar nada manda la de
  /// Wallet ([walletCardMatch]).
  String? _card;
  bool _cardTouched = false;
  String? _cardError;
  bool _busy = false;
  String? _error;
  String? _fieldError;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  /// Las tarjetas cargadas, o null mientras cargan o si fallaron: entonces «Pagado con» no aparece y
  /// el gasto va en efectivo, como en Anotar.
  static List<CreditCard>? _known(AsyncValue<List<CreditCard>> cards) =>
      cards.isLoading || cards.hasError ? null : cards.value;

  /// La tarjeta que se manda: solo una de la lista cargada.
  String? _selected(List<CreditCard>? cards) {
    if (cards == null || cards.isEmpty) return null;
    if (!_cardTouched) return walletCardMatch(widget.payment.card, cards);
    return cards.any((c) => c.id == _card) ? _card : null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final t = ref.read(trProvider);
    final text = _description.text.trim();
    if (text.isEmpty) {
      setState(() => _fieldError = t('Escribe una descripción'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => (_busy = true, _error = null, _fieldError = null));
    try {
      final card = _selected(_known(ref.read(cardsProvider(ref.read(accountProvider)))));
      await ref
          .read(toConfirmWriterProvider)
          .confirm(widget.payment, description: text, category: _category, card: card);
      if (mounted) Navigator.of(context).pop(text);
    } on ApiException catch (e) {
      final field = e.fields['description'];
      // Tarjeta ajena o borrada en otro dispositivo: la lista se pone al día y el campo lo dice.
      final cardField = e.fields['card'];
      if (cardField != null) ref.invalidate(cardsProvider);
      if (mounted) {
        setState(
          () => (
            _error = moneyErrorText(e, t),
            _fieldError = field == null ? null : t(field),
            _cardError = cardField == null ? null : t(cardField),
            _busy = false,
          ),
        );
      }
    } on Object catch (e) {
      if (mounted) setState(() => (_error = moneyErrorText(e, t), _busy = false));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final region = ref.watch(appRegionProvider);
    final money = moneyOf(ref);
    final payment = widget.payment;
    final cards = _known(ref.watch(cardsProvider(ref.watch(accountProvider))));
    return PopScope(
      canPop: !_busy,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s6, RindeSpace.s4, RindeSpace.s6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(t('Confirmar pago'), style: RindeType.title.copyWith(color: p.ink)),
              ),
              const SizedBox(height: RindeSpace.s4),
              MoneyText(
                '${t('Se anota un gasto de')} ${money(payment.amount)} ${t('con fecha')} '
                '${shortDate(parseIsoDay(payment.date), region)}.',
                money: money,
                style: RindeType.body.copyWith(color: p.ink),
              ),
              const SizedBox(height: RindeSpace.s5),
              RindeTextField(
                label: t('Descripción'),
                controller: _description,
                maxLength: 200,
                enabled: !_busy,
                textCapitalization: TextCapitalization.sentences,
                serverError: _fieldError,
                onChanged: (_) {
                  if (_fieldError != null) setState(() => _fieldError = null);
                },
              ),
              const SizedBox(height: RindeSpace.s5),
              // Todas las de gasto en cuadros con ícono, primero «Sugerir con IA» (PendingPayments.jsx).
              Text(t('Categoría'), style: RindeType.label.copyWith(color: p.ink.withValues(alpha: 0.8))),
              const SizedBox(height: RindeSpace.s2),
              if (ref.watch(movementCategoriesProvider(ref.watch(accountProvider))) case final categories
                  when !categories.hasValue)
                categories.hasError
                    ? Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: RindeTextLink(
                          label: t('Reintentar'),
                          onPressed: () => ref.invalidate(movementCategoriesProvider),
                        ),
                      )
                    // Dos filas de cuadros de categoría: el formulario no salta al llegar.
                    : Semantics(
                        container: true,
                        label: t('Cargando…'),
                        child: const RindeSkeleton(width: double.infinity, height: 176, radius: 16),
                      )
              else
                CategoryGrid(
                  options: ref.watch(movementCategoriesProvider(ref.watch(accountProvider))).value!.expense,
                  value: _category,
                  allowAuto: true,
                  enabled: !_busy,
                  onChanged: (c) => setState(() => _category = c),
                ),
              if (cards != null && cards.isNotEmpty) ...[
                const SizedBox(height: RindeSpace.s5),
                PaidWithPicker(
                  cards: cards,
                  value: _selected(cards),
                  error: _cardError,
                  onChanged: (id) => setState(() => (_card = id, _cardTouched = true, _cardError = null)),
                ),
              ],
              if (_error case final error?) ...[
                const SizedBox(height: RindeSpace.s4),
                RindeBanner(message: error),
              ],
              const SizedBox(height: RindeSpace.s5),
              RindeButton(
                label: t('Anotar el gasto'),
                loading: _busy,
                onPressed: isOnline(ref) ? _submit : null,
              ),
              const SizedBox(height: RindeSpace.s2),
              RindeButton(
                label: t('Cancelar'),
                variant: RindeButtonVariant.outline,
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
