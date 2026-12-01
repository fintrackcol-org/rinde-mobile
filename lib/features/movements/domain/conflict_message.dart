import '../../../core/i18n/tr.dart';

/// Texto del aviso cuando un cambio hecho sin conexión chocó con uno de otro dispositivo
/// (conflictMessage.js de la web). El servidor resuelve con «gana el último cambio»; lo que le importa
/// a la persona es si SU cambio se perdió, así que el tono depende de quién ganó.
///
/// [op]: `update` o `delete`, lo que hizo sin conexión. [resolution]: `server_wins` o `client_wins`.
/// [removed]: en el servidor ya no existe o quedó borrado. [warning]: su cambio no se aplicó.
({bool warning, String text}) conflictMessage({
  required String op,
  required String resolution,
  required bool removed,
  required String name,
  required Tr t,
}) {
  final subject = name.isEmpty ? 'el movimiento' : '«$name»';
  // Primera letra en mayúscula, para empezar la oración con el nombre.
  final capital = subject[0].toUpperCase() + subject.substring(1);

  if (resolution == 'client_wins') {
    return op == 'delete'
        ? (
            warning: false,
            text: t('Eliminaste {subject}, que otro dispositivo había modificado.', {'subject': subject}),
          )
        : (
            warning: false,
            text: t('Tu edición de {subject} reemplazó un cambio hecho en otro dispositivo.', {
              'subject': subject,
            }),
          );
  }
  if (op == 'delete') {
    // Sin versión en el servidor no hay nada que conservar: quedó como la persona quería.
    return removed
        ? (
            warning: false,
            text: t('{subject} ya no existía en el servidor; no había nada que eliminar.', {
              'subject': capital,
            }),
          )
        : (
            warning: true,
            text: t('No se eliminó {subject}: otro dispositivo lo modificó después.', {'subject': subject}),
          );
  }
  return removed
      ? (
          warning: true,
          text: t('{subject} se eliminó en otro dispositivo; tu edición no se aplicó.', {'subject': capital}),
        )
      : (
          warning: true,
          text: t(
            'Tu edición de {subject} no se aplicó: otro dispositivo lo cambió después. Quedó la versión más reciente.',
            {'subject': subject},
          ),
        );
}
