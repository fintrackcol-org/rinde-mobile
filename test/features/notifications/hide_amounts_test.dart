import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/region/region.dart';
import 'package:rinde_mobile/features/home/presentation/widgets/home_money.dart';
import 'package:rinde_mobile/features/notifications/presentation/notifications_screen.dart';

HomeMoney _money(MoneyFormat format, {bool hidden = true}) =>
    HomeMoney(format: format, hidden: hidden, hiddenLabel: 'Monto oculto');

void main() {
  final pesos = formatFor(kDefaultRegion);
  // El aviso como lo escribe el servidor, con el formato real del peso.
  final visa = 'Tu Visa se paga el 3 de diciembre. Debes ${pesos.money(450000)}.';

  test('con los montos ocultos, la cifra del aviso pasa a la máscara y la fecha queda', () {
    final money = _money(pesos);
    final hidden = hideAmounts(visa, money);

    expect(hidden, 'Tu Visa se paga el 3 de diciembre. Debes ${money.mask}.');
    expect(hidden, contains('el 3 de diciembre'));
    expect(hidden, isNot(contains(pesos.money(450000))));
  });

  test('sin ocultar, el aviso no cambia', () {
    expect(hideAmounts(visa, _money(pesos, hidden: false)), visa);
  });

  test('con el símbolo después del número (euro), la cifra también pasa a la máscara', () {
    final euros = findCountry('ES')!.format;
    expect(euros.prefix, isEmpty);
    final money = _money(euros);
    final text = 'Debes ${euros.money(12.5)} de tu suscripción.';
    expect(text, contains('12,50'));

    expect(hideAmounts(text, money), 'Debes ${money.mask} de tu suscripción.');
  });
}
