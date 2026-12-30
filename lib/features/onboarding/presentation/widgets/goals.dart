import '../../../../core/i18n/tr.dart';
import '../../../../design/widgets/rinde_icon.dart';

/// Los objetivos de P01A, en orden, con su valor del contrato B04-1.
List<(String, RindeIcons, String)> goalOptions(Tr t) => [
  ('llegar', RindeIcons.calendarDays, t('Llegar al próximo pago')),
  ('deudas', RindeIcons.creditCard, t('Organizar mis cuotas')),
  ('ahorro', RindeIcons.piggyBank, t('Empezar a ahorrar')),
  ('gastos', RindeIcons.chartPie, t('Entender mis gastos')),
];
