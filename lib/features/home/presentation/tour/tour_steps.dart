import '../../../../core/i18n/tr.dart';
import '../tour_anchors.dart';

/// Tramos del tutorial: el recorrido corto (lo esencial), la pregunta de si ver lo demás, y el
/// largo (lo menos visible).
enum TourSection { corto, pregunta, largo }

class CoachStep {
  const CoachStep(this.section, this.target, this.title, this.text, {this.needs});

  final TourSection section;

  /// Lo que se resalta. null = nada: la tarjeta sale en el centro y el paso se explica igual.
  final TourTarget? target;

  /// Lo que el paso nombra y debe estar dibujado: si el Inicio no lo muestra, el paso se salta.
  final TourTarget? needs;
  final String title;
  final String text;
}

/// Los 8 pasos de TOUR_STEPS (CoachTour.jsx de Rinde Web), con los mismos textos, en el idioma de [t].
List<CoachStep> coachSteps(Tr t) => [
  CoachStep(
    TourSection.corto,
    TourTarget.saldo,
    t('Así vas de plata'),
    t('Esta tarjeta te dice cómo vas hoy. Tócala para ver el detalle.'),
  ),
  CoachStep(
    TourSection.corto,
    TourTarget.anotar,
    t('Anota en dos toques'),
    t(
      'Pon cuánto fue y en qué, o dilo con el micrófono: «taxi 9 mil» llena las dos casillas y la IA elige la categoría. También puedes anotar por WhatsApp.',
    ),
  ),
  CoachStep(
    TourSection.corto,
    TourTarget.totales,
    t('Ingresos y Gastos se tocan'),
    t('Ábrelos para ver en qué se fue cada peso y cuánto te entró este mes.'),
    needs: TourTarget.totales,
  ),
  // En la web resalta «graficos», que solo existe en el Inicio de computador: en celular la web
  // también lo explica con la tarjeta en el centro.
  CoachStep(
    TourSection.corto,
    null,
    t('En qué gastas y cómo van tus topes'),
    t(
      'Toca Gastos para ver en qué se fue cada peso; tus topes están en Planear › Presupuestos. Si te pasas de uno, se pone rojo.',
    ),
    needs: TourTarget.totales,
  ),
  CoachStep(
    TourSection.corto,
    TourTarget.planear,
    t('Lo que viene, en Planear'),
    t(
      'Tus deudas, tus pagos fijos, tus metas y tus gastos, cada uno en su grupo, y más herramientas: consejos y renta. Ponle fecha a una meta y Rinde te dice cuánto apartar.',
    ),
  ),
  CoachStep(
    TourSection.pregunta,
    null,
    t('¿Quieres ver lo demás?'),
    t('Toca tu saldo para ver Mi plata: hasta cuándo te alcanza, tus presupuestos y los pagos del mes.'),
  ),
  CoachStep(
    TourSection.largo,
    TourTarget.saldo,
    t('Mi plata reúne lo demás'),
    t(
      'Tu saldo, hasta cuándo te alcanza, tus presupuestos, los pagos del mes y cómo te entra la plata. Todo a un toque.',
    ),
  ),
  CoachStep(
    TourSection.largo,
    TourTarget.cuenta,
    t('Yo: tu cuenta'),
    t('Conecta WhatsApp, elige tus avisos, cambia a modo oscuro o repite este tutorial cuando quieras.'),
  ),
];
