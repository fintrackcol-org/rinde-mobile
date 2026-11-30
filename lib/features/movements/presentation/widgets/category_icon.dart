import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../auth/application/session_controller.dart';
import '../../application/movements_controller.dart';

// Tonos 500 de Tailwind (categoryStyles.js de la web): el ícono en el tono y el fondo al 15 %.
const _orange = Color(0xFFF97316);
const _sky = Color(0xFF0EA5E9);
const _amber = Color(0xFFF59E0B);
const _rose = Color(0xFFF43F5E);
const _teal = Color(0xFF14B8A6);
const _fuchsia = Color(0xFFD946EF);
const _indigo = Color(0xFF6366F1);
const _emerald = Color(0xFF10B981);

/// Ícono y color de cada categoría del catálogo (`db/init/02_seed_categorias.sql`).
const _catalog = <String, (RindeIcons, Color)>{
  'alimentacion': (RindeIcons.utensilsCrossed, _orange),
  'transporte': (RindeIcons.bus, _sky),
  'vivienda': (RindeIcons.house, _amber),
  'servicios_publicos': (RindeIcons.lightbulb, Color(0xFFCA8A04)), // yellow-600
  'salud': (RindeIcons.heartPulse, _rose),
  'educacion': (RindeIcons.graduationCap, _teal),
  'entretenimiento': (RindeIcons.clapperboard, _fuchsia),
  'ropa_accesorios': (RindeIcons.shirt, Color(0xFFEC4899)), // pink-500
  'tecnologia': (RindeIcons.laptop, _indigo),
  'ahorro_inversion': (RindeIcons.piggyBank, _emerald),
  'otros': (RindeIcons.shapes, Color(0xFF64748B)), // slate-500
  'salario': (RindeIcons.wallet, _emerald),
  'freelance': (RindeIcons.briefcaseBusiness, Color(0xFF06B6D4)), // cyan-500
  'inversion_rendimientos': (RindeIcons.trendingUp, Color(0xFF65A30D)), // lime-600
  'otros_ingresos': (RindeIcons.coins, Color(0xFF22C55E)), // green-500
};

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
    var style = key == null ? null : _catalog[key];
    if (key != null && style == null) {
      final lists = ref.watch(movementCategoriesProvider(ref.watch(accountProvider))).value;
      final own = lists == null
          ? null
          : [...lists.expense, ...lists.income].where((c) => c.custom && c.key == key).firstOrNull;
      if (own != null) {
        style = (
          kCategoryIcons[own.icon] ?? RindeIcons.circleHelp,
          kCategoryColors[own.color] ?? p.ink.withValues(alpha: 0.6),
        );
      }
    }
    final (icon, color) = style ?? (RindeIcons.circleHelp, p.ink.withValues(alpha: 0.6));
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: style == null ? p.ink.withValues(alpha: 0.1) : color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: RindeIcon(icon, size: size / 2, color: color),
      ),
    );
  }
}
