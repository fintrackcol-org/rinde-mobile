import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/design/widgets/rinde_art.dart';
import 'package:rinde_mobile/features/movements/presentation/widgets/category_icon.dart';

void main() {
  test('el nombre sugiere el dibujo, con tildes y variantes; ante la duda, ninguno', () {
    expect(suggestCategoryArt('Bici'), RindeArt.bike);
    expect(suggestCategoryArt('la cicla'), RindeArt.bike);
    expect(suggestCategoryArt('Buseta'), RindeArt.bus);
    expect(suggestCategoryArt('Cafecitos de la universidad'), isNull); // café y estudio: no se fuerza
    expect(suggestCategoryArt('Tinto'), RindeArt.coffee);
    expect(suggestCategoryArt('Matrícula'), RindeArt.study);
    expect(suggestCategoryArt('Arriendo'), RindeArt.home);
    expect(suggestCategoryArt('Mascotas'), isNull);
    expect(suggestCategoryArt(''), isNull);
    // Una palabra dentro de otra no cuenta: «busca» no es «bus».
    expect(suggestCategoryArt('Busca'), isNull);
  });

  test('una propia respeta el ícono elegido; solo «Otro» toma el dibujo del nombre', () {
    expect(customCategoryArt(icon: 'car', name: 'Bici'), RindeArt.car);
    expect(customCategoryArt(icon: kNamedArtIcon, name: 'Bici'), RindeArt.bike);
    expect(customCategoryArt(icon: 'paw-print', name: 'Bici'), isNull);
    expect(customCategoryArt(icon: kNamedArtIcon, name: 'Varios'), isNull);
    // En el selector, «Otro» no repite un dibujo que ya tiene su casilla.
    expect(iconChoiceArt(kNamedArtIcon, 'Tintos'), isNull);
    expect(iconChoiceArt('coffee', 'Tintos'), RindeArt.coffee);
    expect(iconChoiceArt(kNamedArtIcon, 'Bici'), RindeArt.bike);
  });

  test('cada dibujo que sale del nombre tiene etiqueta para la sugerencia', () {
    for (final name in [
      'bici',
      'bus',
      'moto',
      'taxi',
      'tinto',
      'mercado',
      'arriendo',
      'pizza',
      'almuerzo',
      'salud',
      'cine',
      'matricula',
      'compras',
      'luz',
      'celular',
      'viaje',
      'ropa',
      'portatil',
      'ahorro',
    ]) {
      expect(kArtLabels[suggestCategoryArt(name)], isNotNull, reason: name);
    }
  });
}
