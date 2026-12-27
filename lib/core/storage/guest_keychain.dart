import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Id de quien usa la app sin cuenta: su sesión, su borrador y su cola de movimientos.
const anonDraftId = 'anon';

/// Lo del invitado es el único ejemplar: va en su propio espacio del llavero de Android. En el de siempre,
/// si la llave de cifrado no cuadra, el paquete borra todo lo guardado (`resetOnError`), y eso puede pasar al
/// leer solo el tema. En iOS el espacio no cambia.
const guestKeychain = FlutterSecureStorage(
  aOptions: AndroidOptions(storageNamespace: 'rinde_invitado', resetOnError: false),
);
