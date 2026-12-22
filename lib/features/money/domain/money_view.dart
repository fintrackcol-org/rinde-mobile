import '../../home/data/home_models.dart';
import '../../home/domain/home_dates.dart';
import '../../home/domain/home_view.dart';
import '../../home/domain/runway.dart';
import '../data/money_models.dart';
import 'commitment_rules.dart';

/// Qué mostrar arriba de Mi plata («¿Hasta cuándo te alcanza?», MiPlataMobile.jsx) según lo que llegó.
/// Función pura, como `buildHomeView`. La cifra es la del servidor: la del plan si está listo y
/// vigente; si no, la del perfil. Aquí solo se presenta: NUNCA se pinta un cero por un dato que falta.

sealed class MoneyLeft {
  const MoneyLeft();
}

/// Aún no se sabe qué cifra va.
class MoneyLeftLoading extends MoneyLeft {
  const MoneyLeftLoading();
}

/// La plata que tienes hoy y, si hay gastos del mes con qué medir el ritmo, hasta cuándo alcanza.
class MoneyLeftValue extends MoneyLeft {
  const MoneyLeftValue(this.money, {this.runway, this.alert});
  final num money;
  final Runway? runway;

  /// El plan del Inicio dice «Te faltan» o «Estás en negativo»: Mi plata dice lo mismo, en rojo, y no
  /// muestra el alcance (contaría como libre la plata apartada para los pagos).
  final HeroPlan? alert;
}

/// No hay cifra: «—» y el porqué.
class MoneyLeftUnknown extends MoneyLeft {
  const MoneyLeftUnknown(this.reason);
  final UnknownReason reason;
}

class MyMoneyView {
  const MyMoneyView({
    required this.left,
    this.free,
    required this.totals,
    required this.warn,
    required this.stale,
    required this.loadError,
  });

  final MoneyLeft left;

  /// «Libre hasta tu próximo ingreso», igual que en el Inicio. null: todavía no se da.
  final HomeHero? free;

  /// Ingresos y gastos del mes en curso; null si no llegaron (la línea no sale).
  final MonthTotals? totals;

  /// «Ojo con el …»: el primer cobro que a este ritmo no alcanza.
  final Occurrence? warn;

  /// Hay cifras a la vista que no se pudieron actualizar.
  final bool stale;

  /// El perfil no se pudo traer: aviso con «Reintentar».
  final bool loadError;

  bool get negative => switch (left) {
    MoneyLeftValue(:final money) => money < 0,
    _ => false,
  };
}

MyMoneyView buildMyMoneyView({
  required Block<MoneyProfile> profile,
  required Block<MoneyPlan> plan,
  required Block<MonthTotals> totals,

  /// null: manda el aviso del plan, como antes.
  HomeHero? free,
  required DateTime today,
}) {
  final p = profile.value;
  // Un resumen de otro mes (la app quedó abierta a medianoche del último día) no es «este mes».
  final month = totals.value?.month == isoMonth(today) ? totals.value : null;
  // Un plan que falló (o sin conexión) puede estar viejo: se usa la plata del perfil.
  final freshPlan = plan.failed ? null : plan.value;
  UnknownReason failure() => profile.offline ? UnknownReason.offline : UnknownReason.error;

  // Con «libre hasta tu próximo ingreso», lo que falta lo dice esa cifra: nunca las dos (B03-1 §6.6).
  final alert =
      free == null && freshPlan != null && freshPlan.ready && (freshPlan.short || freshPlan.negative)
      ? HeroPlan(freshPlan)
      : null;
  final MoneyLeft left;
  if (freshPlan != null && freshPlan.ready) {
    left = MoneyLeftValue(freshPlan.money);
  } else if ((freshPlan == null && plan.loading && !plan.failed) || (p == null && profile.loading)) {
    // Se espera al plan: así la cifra no salta de la del perfil a la del plan.
    left = const MoneyLeftLoading();
  } else if (p == null) {
    left = MoneyLeftUnknown(failure());
  } else if (p.money case final money?) {
    left = MoneyLeftValue(money);
  } else {
    // «No sabemos cuánta plata tienes» solo lo puede decir una respuesta vigente.
    left = MoneyLeftUnknown(profile.failed ? failure() : UnknownReason.noBalance);
  }

  final money = left is MoneyLeftValue ? left.money : null;
  // Con alerta, sin alcance ni «Ojo con el…»: los pagos ya están en lo que falta. Mientras carga lo
  // libre tampoco: podría decir «alcanza» y enseguida «te faltan».
  final short = alert != null || free is HeroLoading || (free is HeroFree && free.negative);
  final r = money == null || totals.failed || short
      ? null
      : runway(balance: money, monthExpense: month?.expense, today: today);
  return MyMoneyView(
    left: money == null ? left : MoneyLeftValue(money, runway: r, alert: alert),
    free: free,
    totals: month,
    warn: firstUncovered(p?.commitments ?? const [], r, today),
    stale: (profile.failed && p != null) || (totals.failed && month != null),
    loadError: profile.failed && !profile.expired,
  );
}
