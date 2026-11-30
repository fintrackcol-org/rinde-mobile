import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Íconos de lucide, la misma librería de Rinde Web (licencia ISC en assets/icons/).
/// Se agregan como SVG a medida que una pantalla los necesita.
enum RindeIcons {
  annoyed('annoyed'),
  arrowLeft('arrow-left'),
  arrowDownRight('arrow-down-right'),
  arrowRight('arrow-right'),
  arrowUp('arrow-up'),
  arrowUpRight('arrow-up-right'),
  baby('baby'),
  beer('beer'),
  bell('bell'),
  bike('bike'),
  bookOpen('book-open'),
  briefcase('briefcase'),
  briefcaseBusiness('briefcase-business'),
  bug('bug'),
  bus('bus'),
  calendarClock('calendar-clock'),
  calendarDays('calendar-days'),
  calendarRange('calendar-range'),
  camera('camera'),
  chartPie('chart-pie'),
  car('car'),
  chevronDown('chevron-down'),
  chevronLeft('chevron-left'),
  chevronRight('chevron-right'),
  chevronUp('chevron-up'),
  check('check'),

  /// Check con trazo 3: casilla y reglas de contraseña (strokeWidth 3 en la web).
  checkBold('check-bold'),
  circleAlert('circle-alert'),
  circleCheck('circle-check'),
  circleHelp('circle-help'),
  circleDollarSign('circle-dollar-sign'),
  clapperboard('clapperboard'),
  clock('clock'),
  cloudUpload('cloud-upload'),

  coffee('coffee'),
  coins('coins'),
  copy('copy'),
  creditCard('credit-card'),
  crown('crown'),
  database('database'),
  download('download'),
  dumbbell('dumbbell'),
  externalLink('external-link'),
  ellipsis('ellipsis'),
  ellipsisVertical('ellipsis-vertical'),
  eye('eye'),
  eyeOff('eye-off'),
  fileSearch('file-search'),
  fileSpreadsheet('file-spreadsheet'),
  fileText('file-text'),
  flag('flag'),
  frown('frown'),
  fuel('fuel'),
  gamepad2('gamepad-2'),
  gift('gift'),
  globe('globe'),
  graduationCap('graduation-cap'),
  handCoins('hand-coins'),
  heart('heart'),
  heartPulse('heart-pulse'),
  image('image'),
  house('house'),
  inbox('inbox'),
  info('info'),
  keyRound('key-round'),
  keyboard('keyboard'),
  landmark('landmark'),
  languages('languages'),
  laptop('laptop'),
  laugh('laugh'),
  lightbulb('lightbulb'),
  list('list'),
  loader('loader-circle'),
  lock('lock'),
  logOut('log-out'),
  mail('mail'),
  mailCheck('mail-check'),
  meh('meh'),
  messageCircle('message-circle'),
  mic('mic'),
  minus('minus'),
  paperclip('paperclip'),
  micOff('mic-off'),
  music('music'),
  octagonAlert('octagon-alert'),
  palette('palette'),
  pawPrint('paw-print'),
  pencil('pencil'),
  piggyBank('piggy-bank'),
  pizza('pizza'),
  plane('plane'),
  plus('plus'),
  refreshCw('refresh-cw'),
  repeat('repeat'),
  rotateCcw('rotate-ccw'),

  /// Ajuste de saldo: no es ingreso ni gasto.
  scale('scale'),
  scissors('scissors'),
  search('search'),
  shapes('shapes'),
  shieldAlert('shield-alert'),
  share2('share-2'),
  sheet('sheet'),
  shirt('shirt'),
  shoppingCart('shopping-cart'),
  smartphone('smartphone'),
  sparkles('sparkles'),
  tags('tags'),
  target('target'),
  trash2('trash-2'),
  trendingUp('trending-up'),
  triangleAlert('triangle-alert'),
  userPlus('user-plus'),
  userRound('user-round'),
  users('users'),
  utensilsCrossed('utensils-crossed'),
  wallet('wallet'),
  wifiOff('wifi-off'),
  x('x');

  const RindeIcons(this.file);
  final String file;
  String get asset => 'assets/icons/$file.svg';
}

class RindeIcon extends StatelessWidget {
  const RindeIcon(this.icon, {super.key, this.size = 20, this.color, this.semanticLabel});

  final RindeIcons icon;
  final double size;

  /// Por defecto, el color del texto que lo rodea.
  final Color? color;

  /// Solo para íconos que comunican algo por sí solos; los decorativos se ocultan al lector.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF000000);
    return SvgPicture.asset(
      icon.asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}
