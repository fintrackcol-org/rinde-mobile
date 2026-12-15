import '../../../../app/routes.dart';
import '../../domain/movement.dart';

/// Por qué un movimiento vinculado no se corrige desde Movimientos (los mismos textos con que
/// responde el servidor su 409 `LINKED_MOVEMENT`). Va por `t()`.
String linkedMovementMessage(MovementLink link) => switch (link.kind) {
  'vaca_contribution' => 'Este movimiento es un aporte a una meta: cambia el monto o bórralo desde la meta',
  'debt_payment' => 'Este movimiento es un abono a una cuenta: corrígelo desde la cuenta',
  'debt_settlement' => 'Este movimiento salió de saldar una cuenta: corrígelo desde la cuenta',
  'business_withdrawal' => 'Este movimiento es un retiro de un negocio: corrígelo desde el negocio',
  'card_adjustment' => 'Este movimiento es un ajuste de tu tarjeta: corrígelo desde la tarjeta',
  _ => 'Este movimiento lo creó otra sección: su monto y su fecha se corrigen desde allá',
};

/// A dónde ir a corregirlo y cómo se llama el botón. null si la app no tiene esa sección (negocios).
({String label, String route})? linkedOrigin(MovementLink link) => switch (link.kind) {
  'vaca_contribution' => (label: 'Ir a la meta', route: Routes.vaca(link.parentId)),
  'debt_payment' || 'debt_settlement' => (label: 'Ir a tus cuentas', route: Routes.debt(link.parentId)),
  'card_adjustment' => (label: 'Ir a la tarjeta', route: Routes.card(link.parentId)),
  _ => null,
};
