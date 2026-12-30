/// Pasos de la bienvenida (pages/app/Welcome.jsx) y en qué orden van.
library;

/// Cómo se entra: completa (cuenta nueva), sin cuenta (las preguntas, sin saludo, País ni recorrido:
/// el saludo es la pantalla de entrada) o solo las tres preguntas de plata (cuenta que ya tiene
/// movimientos y llega desde la invitación del inicio). En la web es `?paso=preguntas`.
enum OnboardingMode { full, guest, questions }

/// Cada número identifica un paso; NO dice su lugar. El lugar lo da [order].
abstract final class OnboardingSteps {
  static const hello = 0;
  static const country = 1;
  static const tour = 2;
  static const tourLength = 5;
  static const income = tour + tourLength; // 7
  static const balance = 8;
  static const payments = 9;
  static const enough = 10;

  /// Sin cuenta, después de las preguntas: el resumen (P03B) y el resultado. No están en [order].
  static const summary = 11;
  static const result = 12;

  /// Con qué nombre se guarda cada paso en el borrador.
  static const names = {
    hello: 'saludo',
    country: 'pais',
    tour: 'gira1',
    tour + 1: 'gira2',
    tour + 2: 'gira3',
    tour + 3: 'gira4',
    tour + 4: 'gira5',
    enough: 'alcanza',
    income: 'ingresos',
    balance: 'saldo',
    payments: 'pagos',
    summary: 'resumen',
    result: 'resultado',
  };

  static bool isTour(int position) => position >= tour && position < tour + tourLength;

  static bool isPlan(int position) => position == summary || position == result;

  /// Los pasos en orden, sin el saludo. El de las preguntas depende del objetivo (contrato B04-1 §2.5);
  /// sin objetivo van primero los pagos. «Solo las preguntas» no cambia: ni objetivo ni «¿te alcanza?».
  static List<int> order(OnboardingMode mode, String? improveFirst) {
    const moneyFirst = [income, balance, payments];
    if (mode == OnboardingMode.questions) return moneyFirst;
    return [
      if (mode == OnboardingMode.full) ...[country, for (var i = 0; i < tourLength; i++) tour + i],
      enough,
      if (improveFirst == 'ahorro' || improveFirst == 'gastos')
        ...moneyFirst
      else ...[
        payments,
        income,
        balance,
      ],
    ];
  }

  /// Lee el paso de un borrador: el nombre, o el número que se guardaba antes (0 a 9). Lo que no sirve
  /// vuelve al saludo.
  static int read(Object? value) => switch (value) {
    final int n when n >= hello && n <= payments => n,
    _ => names.entries.where((e) => e.value == value).firstOrNull?.key ?? hello,
  };
}
