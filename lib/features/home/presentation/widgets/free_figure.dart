import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/i18n/tr.dart';
import '../../../../core/region/region_provider.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_skeleton.dart';
import '../../domain/home_view.dart';
import 'hero_card.dart';
import 'home_money.dart';
import 'home_tap.dart';

/// «Libre para gastar» en Mi plata y en el calendario: la cifra y los textos del Inicio, en un panel
/// (R21 del contrato B03-1). Solo dibuja lo que trae [hero]: aquí no se calcula nada.
class FreeFigure extends ConsumerWidget {
  const FreeFigure({super.key, required this.hero, required this.money, this.here});

  final HomeHero hero;
  final HomeMoney money;

  /// La ruta de la pantalla que lo muestra: si el dato que falta se completa ahí mismo, no hay enlace.
  final String? here;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    Widget note(String text) => Text(text, style: RindeType.small.copyWith(color: p.inkMuted));
    final dash = ExcludeSemantics(
      child: Text('—', style: RindeType.figure.copyWith(color: p.ink)),
    );

    final (String title, List<Widget> body) = switch (hero) {
      final HeroFree free => () {
        final texts = freeTexts(free, t, ref.watch(appRegionProvider), money);
        return (
          texts.title,
          [
            MoneyText(
              texts.amount,
              money: money,
              fit: true,
              style: RindeType.figure.copyWith(color: free.negative ? p.negative : p.ink),
            ),
            note(texts.detail),
          ],
        );
      }(),
      HeroMissing(:final what) => () {
        final (why, route) = missingTexts(what, t);
        return (
          t('Libre para gastar'),
          [dash, route == here ? note(why) : HomeLink(label: why, onTap: () => context.push(route))],
        );
      }(),
      HeroUnknown(:final reason) => (
        t('Libre para gastar'),
        [
          dash,
          note(
            reason == UnknownReason.offline
                ? t('No pudimos traer tu plata porque no hay conexión.')
                : t('No pudimos traer tu plata.'),
          ),
        ],
      ),
      _ => (
        t('Libre para gastar'),
        [
          Semantics(
            label: t('Cargando…'),
            child: const ExcludeSemantics(child: RindeSkeleton(width: 160, height: 28)),
          ),
        ],
      ),
    };

    return MergeSemantics(
      child: SizedBox(
        width: double.infinity,
        child: HomeSurface(
          padding: const EdgeInsets.all(RindeSpace.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: RindeType.caption.copyWith(color: p.inkMuted)),
              const SizedBox(height: RindeSpace.s1),
              ...body,
            ],
          ),
        ),
      ),
    );
  }
}
