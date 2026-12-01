import 'package:flutter_test/flutter_test.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/features/movements/domain/conflict_message.dart';

const _t = Tr('es', {});

({bool warning, String text}) _message(
  String resolution,
  String op, {
  bool removed = false,
  String name = 'Almuerzo',
}) => conflictMessage(op: op, resolution: resolution, removed: removed, name: name, t: _t);

/// Los mismos casos de conflictMessage.test.js de la web.
void main() {
  test('server_wins al editar: avisa que la edición no se aplicó', () {
    expect(_message('server_wins', 'update'), (
      warning: true,
      text: 'Tu edición de «Almuerzo» no se aplicó: otro dispositivo lo cambió después. Quedó la versión más reciente.',
    ));
  });

  test('server_wins al editar algo que se borró (o ya no existe): lo dice y no se aplica', () {
    expect(_message('server_wins', 'update', removed: true), (
      warning: true,
      text: '«Almuerzo» se eliminó en otro dispositivo; tu edición no se aplicó.',
    ));
  });

  test('server_wins al eliminar: no se eliminó porque otro dispositivo lo modificó', () {
    expect(_message('server_wins', 'delete'), (
      warning: true,
      text: 'No se eliminó «Almuerzo»: otro dispositivo lo modificó después.',
    ));
  });

  test('eliminar algo que ya no existía en el servidor no es una pérdida: tono informativo', () {
    expect(_message('server_wins', 'delete', removed: true), (
      warning: false,
      text: '«Almuerzo» ya no existía en el servidor; no había nada que eliminar.',
    ));
  });

  test('client_wins: gana la persona, tono informativo', () {
    expect(_message('client_wins', 'update'), (
      warning: false,
      text: 'Tu edición de «Almuerzo» reemplazó un cambio hecho en otro dispositivo.',
    ));
    expect(_message('client_wins', 'delete', removed: true), (
      warning: false,
      text: 'Eliminaste «Almuerzo», que otro dispositivo había modificado.',
    ));
  });

  test('sin nombre usa «el movimiento» y arranca la oración con mayúscula', () {
    expect(
      _message('server_wins', 'update', removed: true, name: '').text,
      'El movimiento se eliminó en otro dispositivo; tu edición no se aplicó.',
    );
    expect(
      _message('server_wins', 'delete', name: '').text,
      'No se eliminó el movimiento: otro dispositivo lo modificó después.',
    );
  });
}
