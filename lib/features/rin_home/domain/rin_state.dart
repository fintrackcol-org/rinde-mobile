import '../../home/domain/home_notice.dart';
import '../../home/domain/home_view.dart';
import '../../rin/rin_motion.dart';

/// La cara de Rin en el Inicio y el gesto que hace una vez; sin gesto es null.
class RinState {
  const RinState(this.emotion, [this.gesture]);

  final RinEmotion emotion;
  final RinGesture? gesture;
}

/// Qué cara pone Rin según lo que ya muestra el Inicio. Función pura, como `buildHomeView`.
///
/// Cada rama es una fila de `fintrack/ml/reglas/estados-rin.md` (B10-2) y gana la primera que se cumple:
/// el orden es parte de la regla.
///
/// [hasOffer]: hay una lección que se puede ofrecer ahora. Quien llama lo pasa en falso con datos viejos
/// o con un error de carga (regla O1). [muted]: la persona silenció a Rin.
RinState rinStateFor(HomeView view, {required bool hasOffer, required bool muted}) {
  const calm = RinState(RinEmotion.tranquilo);
  const caring = RinState(RinEmotion.empatico);
  final atRisk = _paymentAtRisk(view.hero);

  return switch (view) {
    _ when muted => const RinState(RinEmotion.dormido), // E1
    HomeView(hero: HeroLoading()) => calm, // E2
    HomeView(offline: true) => calm, // E3
    HomeView(notice: HomeNotice()) => calm, // E4
    HomeView(empty: true) when atRisk => caring, // E5
    HomeView(empty: true, stale: false, loadError: false) => const RinState(
      RinEmotion.feliz,
      RinGesture.saludar,
    ), // E6
    HomeView(empty: true) => calm, // E6b
    _ when atRisk => caring, // E7 a E10: con lección o sin ella, la misma cara
    HomeView(hero: HeroUnknown() || HeroMissing()) => calm, // E11
    _ when hasOffer => const RinState(RinEmotion.curioso, RinGesture.asentir), // E12 y E13
    _ => calm, // E14 y E15
  };
}

/// Si se sabe que hay un pago en riesgo (R1 de B10-2). Que falte el dato no es un sí.
///
/// [HeroFree] y [HeroMissing] son posteriores a la tabla: van como el plan y como el saldo sin decir.
bool _paymentAtRisk(HomeHero hero) => switch (hero) {
  HeroPlan(:final tone) => tone != PlanTone.free,
  HeroFree(:final negative) => negative,
  HeroMoney(:final money) => money < 0,
  HeroLoading() || HeroMissing() || HeroUnknown() => false,
};
