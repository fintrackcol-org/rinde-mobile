import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Dibujos con volumen de la identidad de Rinde (assets/illustrations). Son a color: no se tiñen como
/// los de [RindeIcon]. Para categorías, destinos de Planear y metas; los controles siguen con Lucide.
enum RindeArt {
  bell,
  bike,
  box,
  bus,
  calendar,
  car,
  card,
  cash,
  chart,
  coffee,
  debt,
  food,
  forecast,
  fun,
  group,
  health,
  home,
  laptop,
  market,
  moto,
  phone,
  pizza,
  power,
  receipt,
  save,
  shield,
  shirt,
  shop,
  star,
  study,
  trip,
  wallet;

  String get asset => 'assets/illustrations/$name.svg';
}

/// Siempre decorativo: el nombre va en texto al lado.
class RindeArtImage extends StatelessWidget {
  const RindeArtImage(this.art, {super.key, this.size = 40});

  final RindeArt art;
  final double size;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.asset(art.asset, width: size, height: size, excludeFromSemantics: true);
}
