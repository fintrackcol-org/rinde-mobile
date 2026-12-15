import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/i18n/tr.dart';
import '../../../core/region/region_provider.dart';
import '../../../design/tokens/rinde_colors.dart';
import '../../../design/tokens/rinde_layout.dart';
import '../../../design/tokens/rinde_typography.dart';
import '../../../design/widgets/confirm_inline.dart';
import '../../../design/widgets/rinde_button.dart';
import '../../../design/widgets/rinde_circle_actions.dart';
import '../../../design/widgets/rinde_feedback.dart';
import '../../../design/widgets/rinde_art.dart';
import '../../../design/widgets/rinde_icon.dart';
import '../../../design/widgets/rinde_line.dart';
import '../../../design/widgets/rinde_skeleton.dart';
import '../../auth/application/session_controller.dart';
import '../../home/application/home_providers.dart' show todayProvider;
import '../../home/domain/home_dates.dart';
import '../../home/presentation/widgets/hero_card.dart' show HeroFrame, HeroSkin;
import '../../home/presentation/widgets/home_money.dart';
import '../../home/presentation/widgets/home_tap.dart' show HomeLink, HomeSectionTitle, HomeSurface;
import '../../money/presentation/widgets/income_overview_card.dart' show moneyOf;
import '../../money/presentation/widgets/paid_button.dart' show moneyErrorText;
import '../../shell/presentation/pushed_frame.dart';
import '../application/debts_providers.dart';
import '../application/debts_writer.dart';
import '../data/debt_models.dart';
import '../domain/debt_rules.dart';
import 'debts_screen.dart' show debtReview;
import 'widgets/debt_card.dart';
import 'widgets/debt_payment_list.dart';
import 'widgets/debt_payment_sheet.dart';
import 'widgets/debt_sheet.dart';
import 'widgets/settle_sheet.dart';

/// `/app/cuentas/:id`: una cuenta de cerca. Cuánto falta y el % pagado, la próxima cuota, sus datos, las
/// acciones (abonar, editar, saldar), los abonos con «Borrar abono» y «Borrar deuda». Una saldada se ve
/// en solo lectura. Lee la cuenta de la misma lista de Deudas (GET /debts), sin pedir nada nuevo.
class DebtDetailScreen extends ConsumerStatefulWidget {
  const DebtDetailScreen({super.key, required this.debtId});

  final String debtId;

  @override
  ConsumerState<DebtDetailScreen> createState() => _DebtDetailScreenState();
}

class _DebtDetailScreenState extends ConsumerState<DebtDetailScreen> {
  (String, RindeBannerTone)? _notice;
  final _scroll = ScrollController();

  /// La copia en memoria de una visita anterior: no se muestra hasta volver a pedirla.
  late bool _stale = ref.read(debtsProvider(ref.read(accountProvider)).exists);

  @override
  void initState() {
    super.initState();
    // Como Deudas: la copia puede ser de antes de un abono hecho en otro lado y «Registrar abono» lo
    // repetiría. Tras el primer cuadro: Riverpod no deja invalidar mientras se construye.
    if (_stale) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Sin `asReload`: la lista de atrás no pasa al esqueleto ni pierde por dónde iba.
        ref.invalidate(debtsProvider(ref.read(accountProvider)));
        setState(() => _stale = false);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// El aviso va arriba del todo: se sube hasta él para que se vea aunque se haya tocado abajo
  /// («Borrar deuda», «Borrar abono»).
  void _say((String, RindeBannerTone)? notice) {
    setState(() => _notice = notice);
    if (notice == null || !_scroll.hasClients) return;
    if (MediaQuery.of(context).disableAnimations) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  Future<void> _refresh() =>
      ref.refresh(debtsProvider(ref.read(accountProvider)).future).then<void>((_) {}, onError: (_) {});

  Future<void> _open(Future<(String, RindeBannerTone)?> Function() sheet) async {
    setState(() => _notice = null);
    final notice = await sheet();
    if (mounted) _say(notice);
  }

  void _leave() => context.canPop() ? context.pop() : context.go(Routes.debts);

  void _openMovement(String id) {
    setState(() => _notice = null);
    context.push(Routes.movement(id));
  }

  /// Los errores salen arriba, no en la confirmación: en duda el escritor recarga la lista, el detalle
  /// pasa por la carga y la confirmación que lo esperaba ya no está.
  Future<void> _deletePayment(Debt debt, DebtPayment payment) async {
    final t = ref.read(trProvider);
    setState(() => _notice = null);
    try {
      await ref.read(debtsWriterProvider).deletePayment(debt, payment);
      if (mounted) _say((t('Abono borrado.'), RindeBannerTone.success));
    } catch (e) {
      if (mounted) _say((moneyErrorText(e, t), RindeBannerTone.error));
    }
  }

  Future<void> _deleteDebt(Debt debt) async {
    setState(() => _notice = null);
    try {
      await ref.read(debtsWriterProvider).delete(debt.id);
    } catch (e) {
      if (mounted) _say((moneyErrorText(e, ref.read(trProvider)), RindeBannerTone.error));
      return;
    }
    // Si ya salió con atrás mientras respondía, no saca también la lista.
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
    final t = ref.read(trProvider);
    // Vuelve a la lista con un aviso breve: la cuenta ya no está a la vista (Punto 9, nivel 3).
    showRindeNotice(context, t('Deuda de {person} borrada.', {'person': debt.person}));
    _leave();
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    final account = ref.watch(accountProvider);
    final async = _stale ? const AsyncLoading<DebtsList>() : ref.watch(debtsProvider(account));
    // Tras abonar o saldar se recarga con la carga, no con la cifra vieja.
    // (y al abrirlo, mientras llega la lista al día: no se abona sobre una copia vieja).
    final data = async.isLoading ? null : async.value;
    final debt = data?.items.where((d) => d.id == widget.debtId).firstOrNull;
    final money = moneyOf(ref);
    final today = isoDay(ref.watch(todayProvider));

    Widget retry() => RindeBanner(
      message: moneyErrorText(async.error!, t),
      action: RindeTextLink(label: t('Reintentar'), onPressed: () => ref.invalidate(debtsProvider(account))),
    );

    final children = <Widget>[];
    if (_notice case (final notice, final tone) when debt != null) {
      children.addAll([
        Semantics(
          container: true,
          liveRegion: true,
          label: money.spoken(notice),
          excludeSemantics: true,
          child: RindeBanner(message: notice, tone: tone),
        ),
        const SizedBox(height: RindeSpace.s4),
      ]);
    }
    if (data == null && async.hasError && !async.isLoading) {
      children.add(retry());
    } else if (data == null) {
      children.add(const _Loading());
    } else if (debt == null) {
      // Se borró en otro lado (o el enlace es viejo).
      children.add(
        RindeStateView(
          icon: RindeIcons.circleAlert,
          title: t('Esta deuda ya no existe.'),
          actions: [RindeButton(label: t('Volver a Deudas'), onPressed: () => context.go(Routes.debts))],
        ),
      );
    } else {
      // La recarga falló: lo de abajo es lo último que llegó y sus montos no son verdad; las acciones se
      // esconden hasta recargar, como en la lista.
      final stale = async.hasError;
      if (stale) {
        children.addAll([
          retry(),
          const SizedBox(height: RindeSpace.s2),
          Semantics(
            liveRegion: true,
            child: Text(
              t('Lo que ves puede estar desactualizado: es lo último que llegó.'),
              style: RindeType.small.copyWith(color: p.inkMuted),
            ),
          ),
          const SizedBox(height: RindeSpace.s4),
        ]);
      }
      children.addAll(_content(t, p, debt, money, today, stale: stale));
    }

    return PushedFrame(
      title: debt?.person ?? t('Deudas'),
      fallback: Routes.debts,
      child: RefreshIndicator(
        color: p.brandSolid,
        backgroundColor: p.surface,
        onRefresh: _refresh,
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(RindeSpace.s4, RindeSpace.s2, RindeSpace.s4, RindeSpace.s6),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                // Cada texto, su propio nodo: si no, la lista los junta en uno y TalkBack los lee antes que
                // los títulos y botones de arriba.
                child: Semantics(
                  explicitChildNodes: true,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(
    Tr t,
    RindePalette p,
    Debt debt,
    HomeMoney money,
    String today, {
    required bool stale,
  }) {
    final region = ref.read(appRegionProvider);
    final words = debtWords(t, debt.kind);
    final next = debt.settled ? null : debtNextText(t, debt, money, today, region);
    final back = t('Volver a la deuda');
    final settledOn = debt.settledAt == null ? null : DateTime.tryParse(debt.settledAt!)?.toLocal();
    final installments = debt.installments;
    return [
      // La cifra que guía la decisión va en la tarjeta violeta (una sola por pantalla); saldada, sobria.
      HeroFrame(
        skin: debt.settled ? HeroSkin.neutral : HeroSkin.violet,
        gap: RindeSpace.s1,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: RindeSpace.s1,
                  children: [
                    Text(
                      (debt.settled ? t('Saldada') : words.left).toUpperCase(),
                      semanticsLabel: debt.settled ? t('Saldada') : words.left,
                      style: RindeType.eyebrow.copyWith(color: debt.settled ? p.inkMuted : RindeBrand.white),
                    ),
                    MoneyText(
                      money(debt.settled ? debt.amount : debt.pending),
                      money: money,
                      fit: true,
                      style: RindeType.display.copyWith(color: debt.settled ? p.ink : RindeBrand.white),
                    ),
                  ],
                ),
              ),
              // Con la letra agrandada el ancho es para el monto: el dibujo se quita primero.
              if (!largeText(context)) ...[
                const SizedBox(width: RindeSpace.s3),
                const RindeArtImage(RindeArt.debt, size: 64),
              ],
            ],
          ),
        ],
      ),
      const SizedBox(height: RindeSpace.s2),
      if (settledOn != null)
        Text(
          t('Saldada el {date}', {'date': debtShortDate(isoDay(settledOn), today, region)}),
          style: RindeType.small.copyWith(color: p.inkMuted),
        ),
      const SizedBox(height: RindeSpace.s4),
      RindeLine(value: debtPaidShare(debt)),
      const SizedBox(height: RindeSpace.s2),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: RindeSpace.s3,
        children: [
          Text(
            t('{n} % pagado', {'n': debtPaidPercent(debt)}),
            style: RindeType.small.w(FontWeight.w600).copyWith(color: p.ink),
          ),
          // Saldada sin abonos diría «Pagado $0 de …»: lo que faltaba se pagó al saldar.
          if (!debt.settled)
            MoneyText(
              debtProgressText(t, debt, money.call),
              money: money,
              style: RindeType.small.copyWith(color: p.ink.withValues(alpha: 0.7)),
            ),
        ],
      ),
      if (next != null) ...[
        const SizedBox(height: RindeSpace.s3),
        DecoratedBox(
          decoration: BoxDecoration(
            color: next.late ? p.negative.withValues(alpha: 0.1) : p.wash,
            borderRadius: RindeRadius.brXl,
          ),
          child: Padding(
            padding: const EdgeInsets.all(RindeSpace.s3),
            child: DebtNextLine(next: next, money: money, dateOnly: debt.installments == null),
          ),
        ),
      ],
      if (!debt.settled && !stale) ...[
        const SizedBox(height: RindeSpace.s5),
        RindeCircleActions(
          label: t('Acciones de la deuda'),
          actions: [
            RindeCircleAction(
              label: t('Abonar'),
              icon: RindeIcons.circleDollarSign,
              primary: true,
              onTap: () => _open(() => debtReview(showDebtPaymentSheet(context, debt: debt, back: back))),
            ),
            RindeCircleAction(
              label: t('Editar'),
              icon: RindeIcons.pencil,
              onTap: () => _open(() => showDebtSheet(context, initial: debt)),
            ),
            RindeCircleAction(
              label: debtSettleLabel(t, debt),
              icon: RindeIcons.circleCheck,
              onTap: () => _open(() => debtReview(showSettleSheet(context, debt: debt, back: back))),
            ),
          ],
        ),
      ],
      if (debt.transactionId case final id?) ...[
        const SizedBox(height: RindeSpace.s3),
        HomeLink(label: t('Ver el movimiento'), onTap: () => _openMovement(id)),
      ],
      const SizedBox(height: RindeSpace.s5),
      HomeSectionTitle(t('Datos')),
      const SizedBox(height: RindeSpace.s2),
      HomeSurface(
        padding: const EdgeInsets.symmetric(horizontal: RindeSpace.s4, vertical: RindeSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Fact(label: t('Monto original'), value: money(debt.amount), money: money),
            _Fact(label: t('Abonado'), value: money(debt.paid), money: money),
            if (installments != null)
              _Fact(
                label: t('Cuotas'),
                value:
                    '${t('{v2} de {installments}', {'v2': debt.paidInstallments, 'installments': installments})}'
                    '${debt.frequency == null ? '' : ' · ${frequencyLabel(t, debt.frequency!).toLowerCase()}'}',
                money: money,
              ),
            if (installments != null)
              _Fact(
                label: t('Última cuota'),
                value: switch (debtLastInstallmentDate(debt)) {
                  final last? => debtShortDate(last, today, region),
                  null => t('Sin fecha final confirmada'),
                },
                money: money,
              ),
            if (debt.loanDate case final loan?)
              _Fact(label: t('Fecha del préstamo'), value: debtShortDate(loan, today, region), money: money),
            if (debt.note case final note? when note.isNotEmpty)
              _Fact(label: t('Nota'), value: note, money: money),
          ],
        ),
      ),
      const SizedBox(height: RindeSpace.s5),
      HomeSectionTitle(t('Abonos')),
      if (debt.payments.isEmpty) ...[
        const SizedBox(height: RindeSpace.s2),
        Text(t('Aún no hay abonos.'), style: RindeType.small.copyWith(color: p.inkMuted)),
      ] else ...[
        if (debt.settled) ...[
          const SizedBox(height: RindeSpace.s2),
          Text(
            t('Esta deuda está saldada: sus abonos ya no se pueden borrar.'),
            style: RindeType.small.copyWith(color: p.inkMuted),
          ),
        ],
        DebtPaymentList(
          debt: debt,
          money: money,
          today: today,
          onOpenMovement: _openMovement,
          onDelete: debt.settled || stale ? null : (payment) => _deletePayment(debt, payment),
        ),
      ],
      // Saldada: solo lectura, como antes en la lista (sin editar ni borrar).
      if (!stale && !debt.settled) ...[
        const SizedBox(height: RindeSpace.s6),
        ConfirmInline(
          label: t('Borrar deuda'),
          question: t(
            '¿Borrar la deuda de {person}? Se borra la deuda y sus abonos. Los movimientos que ya anotaste se conservan. No se puede deshacer.',
            {'person': debt.person},
          ),
          confirmLabel: t('Sí, borrar'),
          cancelLabel: t('Cancelar'),
          onConfirm: () => _deleteDebt(debt),
          errorText: (e) => moneyErrorText(e, t),
        ),
      ],
    ];
  }
}

/// Una fila de «Datos»: el nombre a la izquierda y el valor a la derecha (abajo con la letra grande).
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, required this.money});

  final String label;
  final String value;
  final HomeMoney money;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: RindeSpace.s2),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: RindeSpace.s3,
        children: [
          Text(label, style: RindeType.small.copyWith(color: p.inkMuted)),
          MoneyText(
            value,
            money: money,
            style: RindeType.small.w(FontWeight.w500).tabular.copyWith(color: p.ink),
          ),
        ],
      ),
    );
  }
}

class _Loading extends ConsumerWidget {
  const _Loading();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    container: true,
    label: ref.watch(trProvider)('Cargando…'),
    child: const ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RindeSkeleton(width: 140, height: 16),
          SizedBox(height: RindeSpace.s2),
          RindeSkeleton(width: 220, height: 40),
          SizedBox(height: RindeSpace.s5),
          RindeSkeleton(width: double.infinity, height: 88),
          SizedBox(height: RindeSpace.s5),
          RindeSkeleton(width: double.infinity, height: 160),
        ],
      ),
    ),
  );
}
