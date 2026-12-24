import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/routes.dart';
import '../../../../core/i18n/tr.dart';
import '../../../../design/tokens/rinde_colors.dart';
import '../../../../design/tokens/rinde_layout.dart';
import '../../../../design/tokens/rinde_typography.dart';
import '../../../../design/widgets/rinde_button.dart';
import '../../../../design/widgets/rinde_icon.dart';
import '../../../rin/rin.dart';
import '../../../rin/rin_motion.dart' show RinPose;
import '../../../rin_home/domain/rin_state.dart';
import 'home_tap.dart';

/// Estado vacío del Inicio (dashboard/DashboardEmpty.jsx): quien aún no anota nada ve una sola acción
/// clara. En vez de la «r» de la web saluda Rin, una vez por sesión de la app; es su única aparición
/// en el Inicio.
class HomeEmpty extends ConsumerWidget {
  const HomeEmpty({super.key, required this.rin});

  /// Su cara, y el saludo si le toca (`rinStateFor`): con un pago en riesgo no saluda.
  final RinState rin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(trProvider);
    final p = context.palette;
    return HomeSurface(
      radius: RindeRadius.brX3,
      padding: const EdgeInsets.all(RindeSpace.s6),
      child: Column(
        children: [
          _GreetingRin(rin),
          const SizedBox(height: RindeSpace.s5),
          Semantics(
            header: true,
            child: Text(
              t('Anota tu primer gasto'),
              textAlign: TextAlign.center,
              style: RindeType.title.copyWith(color: p.ink),
            ),
          ),
          const SizedBox(height: RindeSpace.s2),
          Text(
            t(
              'Empieza con lo que gastaste hoy, aunque sea un tinto. Pon cuánto fue y en qué, y Rinde lo organiza.',
            ),
            textAlign: TextAlign.center,
            style: RindeType.lead.copyWith(color: p.ink.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: RindeSpace.s6),
          RindeButton(
            label: t('Anotar mi primer gasto'),
            pill: true,
            expand: false,
            leading: const RindeIcon(RindeIcons.plus, size: 16, color: RindeBrand.white),
            onPressed: () => context.push(Routes.recordExpense),
          ),
          const SizedBox(height: RindeSpace.s2),
          HomeLink(label: t('O anota lo que te entró'), onTap: () => context.push(Routes.recordIncome)),
        ],
      ),
    );
  }
}

/// Si Rin ya saludó. Vive lo que la app abierta, no lo que la pestaña ni la tarjeta.
final _greetedProvider = Provider((ref) => _Greeted());

class _Greeted {
  bool value = false;
}

/// Rin hace su saludo la primera vez que le toca y luego se queda quieto: en reposo pediría un cuadro
/// tras otro sin parar. Quedarse quieto por otra razón no gasta el saludo.
class _GreetingRin extends ConsumerStatefulWidget {
  const _GreetingRin(this.rin);

  final RinState rin;

  @override
  ConsumerState<_GreetingRin> createState() => _GreetingRinState();
}

class _GreetingRinState extends ConsumerState<_GreetingRin> {
  bool _moving = false;
  Timer? _rest;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_GreetingRin old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final gesture = widget.rin.gesture;
    if (gesture == null || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _rest?.cancel();
      _moving = false;
      return;
    }
    final greeted = ref.read(_greetedProvider);
    if (greeted.value) return;
    greeted.value = _moving = true;
    // Lo que dura el saludo más lo que tarda en bajar el brazo.
    _rest = Timer(gesture.duration! + RinPose.transition, () => setState(() => _moving = false));
  }

  @override
  void dispose() {
    _rest?.cancel();
    super.dispose();
  }

  // Decorativo: sin etiqueta. `compact`: sin billetes la pila no dibuja nada y dejaba un hueco encima
  // de él.
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      height: 96,
      child: Rin(
        compact: true,
        emotion: widget.rin.emotion,
        gesture: _moving ? widget.rin.gesture : null,
        animate: _moving,
      ),
    ),
  );
}
