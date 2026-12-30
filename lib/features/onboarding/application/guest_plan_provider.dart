import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../guest/data/guest_repository.dart';
import '../domain/guest_plan.dart';
import '../domain/onboarding_flow.dart';
import 'onboarding_controller.dart';

/// El resumen y el resultado sin cuenta (B04-2). Apagado, las preguntas sin cuenta terminan en el registro.
final guestPlanEnabledProvider = Provider<bool>((ref) => ref.watch(appConfigProvider).guestPlan);

/// El cálculo del invitado. Se pide de nuevo cada vez que se abre el resultado, y la respuesta queda en el
/// borrador para poder mostrarla sin red.
final guestPlanProvider = FutureProvider.autoDispose<GuestPlan>((ref) async {
  final questions = onboardingControllerProvider(OnboardingMode.guest);
  final plan = await ref.read(guestRepositoryProvider).plan(ref.read(questions).draft);
  if (ref.mounted) ref.read(questions.notifier).keepPlan(plan);
  return plan;
}, retry: (_, _) => null);
