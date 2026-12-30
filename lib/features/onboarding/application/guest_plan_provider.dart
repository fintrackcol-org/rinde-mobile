import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/guest_plan.dart';

/// El resumen y el resultado sin cuenta (B04-2). Lo enciende B04-10 al conectar el cálculo; apagado, las
/// preguntas sin cuenta terminan en el registro.
final guestPlanEnabledProvider = Provider<bool>((_) => false);

/// El cálculo del invitado. Se pide de nuevo cada vez que se abre el resultado.
/// shortcut: sin conectar, siempre falla; B04-10 pone aquí POST /liquidity/free/guest.
final guestPlanProvider = FutureProvider.autoDispose<GuestPlan>(
  (_) => throw UnimplementedError('B04-10'),
  retry: (_, _) => null,
);
