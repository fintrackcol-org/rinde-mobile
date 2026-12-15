import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/widgets/rinde_art.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../auth/application/session_controller.dart';
import '../../application/movements_controller.dart';
import '../../domain/movement.dart' show CategoryOption;

// Tonos 500 de Tailwind (categoryStyles.js de la web): el ícono en el tono y el fondo al 15 %.
const _orange = Color(0xFFF97316);
const _sky = Color(0xFF0EA5E9);
const _amber = Color(0xFFF59E0B);
const _rose = Color(0xFFF43F5E);
const _teal = Color(0xFF14B8A6);
const _fuchsia = Color(0xFFD946EF);
const _indigo = Color(0xFF6366F1);
const _emerald = Color(0xFF10B981);

/// Ícono, color y dibujo de cada categoría del catálogo (`db/init/02_seed_categorias.sql`).
const _catalog = <String, (RindeIcons, Color, RindeArt, String)>{
  'alimentacion': (RindeIcons.utensilsCrossed, _orange, RindeArt.pizza, 'orange'),
  'transporte': (RindeIcons.bus, _sky, RindeArt.bus, 'sky'),
  'vivienda': (RindeIcons.house, _amber, RindeArt.home, 'amber'),
  'servicios_publicos': (RindeIcons.lightbulb, Color(0xFFCA8A04), RindeArt.power, 'amber'), // yellow-600
  'salud': (RindeIcons.heartPulse, _rose, RindeArt.health, 'rose'),
  'educacion': (RindeIcons.graduationCap, _teal, RindeArt.study, 'sky'),
  'entretenimiento': (RindeIcons.clapperboard, _fuchsia, RindeArt.fun, 'fuchsia'),
  'ropa_accesorios': (RindeIcons.shirt, Color(0xFFEC4899), RindeArt.shirt, 'fuchsia'), // pink-500
  'tecnologia': (RindeIcons.laptop, _indigo, RindeArt.laptop, 'indigo'),
  'ahorro_inversion': (RindeIcons.piggyBank, _emerald, RindeArt.save, 'emerald'),
  'otros': (RindeIcons.shapes, Color(0xFF64748B), RindeArt.box, 'amber'), // slate-500
  'salario': (RindeIcons.wallet, _emerald, RindeArt.cash, 'emerald'),
  'freelance': (RindeIcons.briefcaseBusiness, Color(0xFF06B6D4), RindeArt.laptop, 'sky'), // cyan-500
  'inversion_rendimientos': (RindeIcons.trendingUp, Color(0xFF65A30D), RindeArt.forecast, 'teal'), // lime
  'otros_ingresos': (RindeIcons.coins, Color(0xFF22C55E), RindeArt.wallet, 'indigo'), // green-500
};

/// El dibujo de los íconos elegibles que tienen uno; los demás siguen con su trazo de Lucide.
const kCategoryArt = <String, RindeArt>{
  'car': RindeArt.car,
  'coffee': RindeArt.coffee,
  'pizza': RindeArt.pizza,
  'shopping-cart': RindeArt.market,
  'smartphone': RindeArt.phone,
  'piggy-bank': RindeArt.save,
  'book': RindeArt.study,
  'plane': RindeArt.trip,
};

/// El ícono que se guarda cuando el dibujo sale del nombre («Bici» → bicicleta).
// shortcut: el servidor solo admite 20 íconos, así que el dibujo se deduce del nombre en cada
// teléfono; ampliar CATEGORY_ICONS del backend cuando se quiera elegir cualquiera a mano.
const kNamedArtIcon = 'sparkles';

/// Nombre de cada dibujo que puede salir del nombre, para la sugerencia y el lector.
const kArtLabels = <RindeArt, String>{
  RindeArt.bike: 'Bicicleta',
  RindeArt.bus: 'Buseta',
  RindeArt.moto: 'Moto',
  RindeArt.car: 'Carro',
  RindeArt.coffee: 'Café',
  RindeArt.market: 'Mercado',
  RindeArt.home: 'Casa',
  RindeArt.pizza: 'Comida',
  RindeArt.health: 'Botiquín',
  RindeArt.fun: 'Cine',
  RindeArt.study: 'Libros',
  RindeArt.save: 'Ahorro',
  RindeArt.shop: 'Compras',
  RindeArt.power: 'Servicios',
  RindeArt.phone: 'Celular',
  RindeArt.trip: 'Viaje',
  RindeArt.shirt: 'Ropa',
  RindeArt.laptop: 'Portátil',
  RindeArt.food: 'Almuerzo',
};

// Palabras (sin tildes, en minúscula) que llevan a cada dibujo, en español, inglés y portugués.
const _artWords = <RindeArt, List<String>>{
  RindeArt.bike: ['bici', 'bicicleta', 'cicla', 'bike', 'bicycle'],
  RindeArt.bus: ['bus', 'buses', 'buseta', 'pasaje', 'pasajes', 'transmilenio', 'sitp', 'metro', 'onibus'],
  RindeArt.moto: ['moto', 'motos', 'motocicleta', 'domicilios', 'motorbike'],
  RindeArt.car: ['carro', 'taxi', 'uber', 'parqueadero', 'peaje', 'car'],
  RindeArt.coffee: ['tinto', 'tintos', 'cafe', 'cafes', 'cafecito', 'cafecitos', 'coffee'],
  RindeArt.market: ['mercado', 'supermercado', 'plaza', 'fruver', 'groceries', 'tienda'],
  RindeArt.home: ['arriendo', 'casa', 'apartamento', 'hogar', 'rent', 'aluguel'],
  RindeArt.pizza: ['pizza', 'comida', 'domicilio', 'rappi', 'hamburguesa'],
  RindeArt.food: ['almuerzo', 'almuerzos', 'corrientazo', 'restaurante', 'lunch', 'almoco'],
  RindeArt.health: ['salud', 'medico', 'medicina', 'drogueria', 'farmacia', 'eps', 'health'],
  RindeArt.fun: ['cine', 'pelicula', 'peliculas', 'netflix', 'streaming', 'ocio', 'movies'],
  RindeArt.study: ['matricula', 'universidad', 'semestre', 'libros', 'estudio', 'fotocopias', 'tuition'],
  RindeArt.shop: ['compras', 'regalos', 'shopping'],
  RindeArt.power: ['luz', 'energia', 'servicios', 'gas', 'agua', 'utilities'],
  RindeArt.phone: ['celular', 'plan', 'datos', 'recarga', 'recargas', 'phone'],
  RindeArt.trip: ['viaje', 'viajes', 'paseo', 'vacaciones', 'trip', 'viagem'],
  RindeArt.shirt: ['ropa', 'zapatos', 'tenis', 'clothes', 'roupa'],
  RindeArt.laptop: ['portatil', 'computador', 'laptop', 'software'],
  RindeArt.save: ['ahorro', 'ahorros', 'alcancia', 'savings', 'poupanca'],
};

const _plain = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ã': 'a', 'õ': 'o', 'ç': 'c'};

/// El dibujo que sugiere el nombre de una categoría propia, o null si ninguna palabra coincide o
/// coinciden varios (ante la duda no se fuerza). Solo cambia cómo se ve: no clasifica nada.
RindeArt? suggestCategoryArt(String name) {
  final words = name
      .toLowerCase()
      .split('')
      .map((c) => _plain[c] ?? c)
      .join()
      .split(RegExp(r'[^a-zñ0-9]+'))
      .where((w) => w.isNotEmpty)
      .toSet();
  RindeArt? found;
  for (final MapEntry(key: art, value: list) in _artWords.entries) {
    if (!list.any(words.contains)) continue;
    if (found != null) return null;
    found = art;
  }
  return found;
}

/// Fondo del cuadro de cada color elegible: pastel en claro, el tono al 18 % en oscuro.
const _pastel = <String, Color>{
  'orange': Color(0xFFFFE2C9),
  'sky': Color(0xFFD5EEFF),
  'amber': Color(0xFFFFEDBC),
  'rose': Color(0xFFFFDCE7),
  'teal': Color(0xFFC8F3EE),
  'fuchsia': Color(0xFFF6DAFF),
  'indigo': Color(0xFFE3DCFF),
  'emerald': Color(0xFFC6F6DC),
};

Color categoryTileColor(BuildContext context, String colorKey) =>
    Theme.of(context).brightness == Brightness.light
    ? _pastel[colorKey]!
    : kCategoryColors[colorKey]!.withValues(alpha: 0.18);

/// El dibujo de una categoría propia: el de su ícono o, si se guardó con [kNamedArtIcon], el que
/// sugiere su nombre.
RindeArt? customCategoryArt({required String? icon, required String name}) =>
    icon == kNamedArtIcon ? suggestCategoryArt(name) : kCategoryArt[icon];

/// Íconos que se pueden elegir para una categoría propia (`CATEGORY_ICONS` del backend).
const kCategoryIcons = <String, RindeIcons>{
  'paw-print': RindeIcons.pawPrint,
  'dumbbell': RindeIcons.dumbbell,
  'gift': RindeIcons.gift,
  'plane': RindeIcons.plane,
  'baby': RindeIcons.baby,
  'car': RindeIcons.car,
  'fuel': RindeIcons.fuel,
  'coffee': RindeIcons.coffee,
  'pizza': RindeIcons.pizza,
  'beer': RindeIcons.beer,
  'gamepad': RindeIcons.gamepad2,
  'music': RindeIcons.music,
  'book': RindeIcons.bookOpen,
  'shopping-cart': RindeIcons.shoppingCart,
  'heart': RindeIcons.heart,
  'smartphone': RindeIcons.smartphone,
  'scissors': RindeIcons.scissors,
  'briefcase': RindeIcons.briefcase,
  'piggy-bank': RindeIcons.piggyBank,
  'sparkles': RindeIcons.sparkles,
};

/// Colores que se pueden elegir (`CATEGORY_COLORS` del backend).
const kCategoryColors = <String, Color>{
  'orange': _orange,
  'sky': _sky,
  'amber': _amber,
  'rose': _rose,
  'teal': _teal,
  'fuchsia': _fuchsia,
  'indigo': _indigo,
  'emerald': _emerald,
};

/// El dibujo de cada casilla del selector de ícono. «Otro» muestra el que sugiere el nombre solo si
/// ninguna otra casilla lo tiene ya («Tintos» → la del café, no dos cafés).
RindeArt? iconChoiceArt(String icon, String name) {
  final art = customCategoryArt(icon: icon, name: name);
  return icon == kNamedArtIcon && kCategoryArt.containsValue(art) ? null : art;
}

/// Cómo se ve una categoría del catálogo o propia: dibujo (si tiene), ícono de trazo y color.
({RindeArt? art, RindeIcons icon, String? colorKey}) categoryLook(CategoryOption c) {
  if (_catalog[c.key] case (final icon, _, final art, final colorKey)) {
    return (art: art, icon: icon, colorKey: colorKey);
  }
  return (
    art: customCategoryArt(icon: c.icon, name: c.name),
    icon: kCategoryIcons[c.icon] ?? RindeIcons.circleHelp,
    colorKey: kCategoryColors.containsKey(c.color) ? c.color : null,
  );
}

/// Cuadro redondeado con el ícono y el color de una categoría (CategoryIcon.jsx). Es decorativo: el
/// nombre siempre va en texto al lado. Las propias toman el ícono y el color que eligió la persona;
/// sin clasificar o desconocida, el signo de pregunta en gris.
class CategoryIcon extends ConsumerWidget {
  const CategoryIcon({super.key, required this.category, this.size = 40});

  final String? category;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final key = category;
    final fixed = key == null ? null : _catalog[key];
    if (fixed case (_, _, final art, final colorKey)) {
      return CategoryBadge(art: art, colorKey: colorKey, size: size);
    }
    if (key != null) {
      final lists = ref.watch(movementCategoriesProvider(ref.watch(accountProvider))).value;
      final own = lists == null
          ? null
          : [...lists.expense, ...lists.income].where((c) => c.custom && c.key == key).firstOrNull;
      if (own != null) {
        return CategoryBadge(
          art: customCategoryArt(icon: own.icon, name: own.name),
          icon: kCategoryIcons[own.icon] ?? RindeIcons.circleHelp,
          colorKey: kCategoryColors.containsKey(own.color) ? own.color : null,
          size: size,
        );
      }
    }
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.ink.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: RindeIcon(RindeIcons.circleHelp, size: size / 2, color: p.ink.withValues(alpha: 0.6)),
      ),
    );
  }
}

/// El cuadro en sí: el dibujo si hay, o el ícono de trazo en el tono del color. Lo comparten la
/// lista, el selector y la vista previa para que una categoría se vea igual en todas partes.
class CategoryBadge extends StatelessWidget {
  const CategoryBadge({super.key, this.art, this.icon, required this.colorKey, this.size = 40});

  final RindeArt? art;
  final RindeIcons? icon;

  /// Uno de [kCategoryColors]; null (color desconocido) deja el cuadro gris.
  final String? colorKey;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = kCategoryColors[colorKey] ?? p.ink.withValues(alpha: 0.6);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colorKey == null ? p.ink.withValues(alpha: 0.1) : categoryTileColor(context, colorKey!),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: art != null
            ? RindeArtImage(art!, size: size * 0.8)
            : RindeIcon(icon ?? RindeIcons.circleHelp, size: size / 2, color: tone),
      ),
    );
  }
}

/// El objeto de un compromiso por su tipo (Calendario y Próximos días); el estado va siempre en texto.
class CommitmentBadge extends StatelessWidget {
  const CommitmentBadge({super.key, required this.kind, required this.name, this.size = 40});

  final String kind;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (art, color) = switch (kind) {
      'ingreso' || 'cobro' => (RindeArt.cash, 'emerald'),
      'vaca' => (RindeArt.group, 'fuchsia'),
      'card' || 'corte' || 'limite' => (RindeArt.card, 'indigo'),
      'cuenta' || 'deuda' => (RindeArt.debt, 'indigo'),
      _ => (suggestCategoryArt(name) ?? RindeArt.receipt, 'sky'),
    };
    return CategoryBadge(art: art, colorKey: color, size: size);
  }
}
