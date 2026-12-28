/// Rutas de Rinde Mobile. Las de acceso usan los mismos nombres que Rinde Web.
abstract final class Routes {
  /// Mientras se lee la sesión guardada.
  static const boot = '/arranque';

  /// Primera pantalla sin sesión (en la web, el cierre de la landing).
  static const welcome = '/bienvenida';

  /// Las preguntas de la bienvenida SIN cuenta (contrato B04-1): pública, por eso va fuera de /app.
  static const welcomeQuestions = '/bienvenida/preguntas';
  static const login = '/login';
  static const register = '/registro';
  static const forgot = '/recuperar';

  /// Dentro de la app (con sesión).
  static const app = '/app';

  /// Bienvenida completa (cuenta nueva) y solo las preguntas de plata (cuenta con movimientos).
  /// Las dos exigen sesión: están bajo /app.
  static const onboarding = '/app/bienvenida';
  static const onboardingQuestions = '/app/bienvenida/preguntas';

  // Destinos del Inicio y de la barra de pestañas. Mismos nombres que Rinde Web.
  static const movements = '/app/movimientos';
  static const plan = '/app/planear';
  static const account = '/app/cuenta';

  /// «Guardar en mi cuenta»: adonde llega el invitado cuando algo necesita una cuenta.
  static const saveAccount = '/app/guardar';

  /// Yo con la hoja de WhatsApp ya abierta (el `/app/cuenta#whatsapp` de la web).
  static const accountWhatsapp = '$account?abrir=whatsapp';

  // Ayuda de «Yo» (LINKS de Account.jsx).
  static const invite = '/app/invitar';
  static const plans = '/app/planes';
  static const roadmap = '/app/lo-que-viene';
  static const record = '/app/anotar';
  static const recordExpense = '/app/anotar?tipo=gasto';
  static const recordIncome = '/app/anotar?tipo=ingreso';
  static const notifications = '/app/notificaciones';
  static const myMoney = '/app/mi-plata';
  static const payments = '/app/mi-plata/pagos';
  static const fixBalance = '/app/mi-plata/corregir';
  static const income = '/app/ingresos';
  static const expenses = '/app/gastos';
  static const toConfirm = '/app/por-confirmar';
  static const budgets = '/app/presupuestos';

  /// Detalle de un presupuesto: `/app/presupuestos/{categoría}?mes=AAAA-MM` (BudgetDetail.jsx).
  static String budget(String category, String month) =>
      '$budgets/${Uri.encodeComponent(category)}?mes=$month';
  static const goals = '/app/metas';
  static String goal(String id) => '$goals/${Uri.encodeComponent(id)}';
  static const vacas = '/app/vacas';
  static String vaca(String id) => '$vacas/${Uri.encodeComponent(id)}';

  /// A donde lleva el enlace de invitación (VacaJoin.jsx); en la app se llega con el código.
  static String vacaJoin(String code) => '$vacas/unirse/${Uri.encodeComponent(code)}';

  /// Una lección de Rin. La abren su tarjeta del Inicio (B10-4c) y los avisos.
  static String lesson(String id) => '/app/lecciones/${Uri.encodeComponent(id)}';

  static const cards = '/app/tarjetas';
  static String card(String id) => '/app/tarjetas/$id';

  // Herramientas de Planear (antes «Más de tu plata» de MiPlata.jsx).
  static const calendar = '/app/calendario';
  static const debts = '/app/cuentas';

  /// Deudas abierta en un lado: los enlaces de una cuota van a «Debo» (sin lado, abre el que tenga
  /// pendientes).
  static const debtsPayable = '$debts?lado=debo';
  static const debtsReceivable = '$debts?lado=me-deben';

  /// El detalle de una cuenta y el historial de todos los abonos.
  static String debt(String id) => '$debts/${Uri.encodeComponent(id)}';
  static const debtPayments = '$debts/abonos';
  static const insights = '/app/insights';
  static const export = '/app/transacciones/exportar';
  static const renta = '/app/renta';
  static const liquidity = '/app/liquidez';

  /// Detalle y edición de un movimiento (como la web).
  static String movement(String id) => '/app/transacciones/${Uri.encodeComponent(id)}';
  static String editMovement(String id) => '${movement(id)}/editar';
}
