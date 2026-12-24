# Rinde Mobile

App de **Rinde** para Android e iOS, hecha en Flutter. Rinde ayuda a manejar la plata a quienes
tienen ingresos irregulares: universitarios, independientes y trabajadores por días.

La app móvil **no reemplaza a Rinde Web**: las dos conviven y usan el mismo backend.

| | |
|---|---|
| Identificador (Android e iOS) | `online.rindecol.app` |
| Nombre visible | Rinde |
| Paquete Dart | `rinde_mobile` |
| Web y backend | [fintrackcol-org/fintrack](https://github.com/fintrackcol-org/fintrack) (React + Vite y API Node/Express) |

## Requisitos

- Flutter estable 3.50 o superior (Dart 3.14).
- Android Studio con el SDK de Android 36 y licencias aceptadas (`flutter doctor --android-licenses`).
- iOS: un Mac con Xcode. Desde Windows no se puede compilar ni probar iOS.

Comprueba el entorno con:

```bash
flutter doctor -v
```

## Primeros pasos

```bash
flutter pub get
```

### Ambientes y secretos

La app no tiene URLs del servidor escritas en el código. Se pasan al compilar:

```bash
cp config/example.json config/qa.json      # edita la URL de la API de QA
flutter run --dart-define-from-file=config/qa.json
```

| Variable | Para qué |
|---|---|
| `APP_ENV` | `local`, `qa` o `production` |
| `API_BASE_URL` | URL del backend, sin `/api/v1` |
| `WEB_URL` | Sitio web (términos y privacidad). Por defecto `https://www.rindecol.online` |

Reglas:

- `config/*.json` está en `.gitignore`; solo se sube `config/example.json`. **El repositorio es público.**
- Ninguna clave privada va en la app: todo lo que se compila dentro de un APK o IPA se puede extraer.
  Los secretos viven en el backend.
- Si `API_BASE_URL` apunta a producción (`api.rindecol.online`) y `APP_ENV` no es `production`,
  la app se niega a conectarse. Así nadie prueba contra datos reales por error.
- Sin `API_BASE_URL`, la app abre, pero no hace ninguna petición al servidor y lo explica en pantalla.
- Las sesiones se guardan cifradas (Keystore en Android, Keychain en iOS).
- Las llaves de firma (`*.jks`, `*.keystore`, `key.properties`) y los certificados de iOS
  nunca se suben.

### Notificaciones push (Firebase)

La app compila y funciona sin Firebase: las notificaciones quedan apagadas. Para activarlas:

1. En la consola de Firebase del proyecto de Rinde, agrega (o abre) la app Android
   `online.rindecol.app` y descarga su `google-services.json`.
2. Déjalo en `android/app/google-services.json`. **No se sube**: está en `.gitignore` (también
   `ios/Runner/GoogleService-Info.plist`). Con el archivo presente, Gradle aplica el plugin
   `com.google.gms.google-services`; sin él, lo omite.
3. El servidor necesita la variable `FIREBASE_SERVICE_ACCOUNT` (la cuenta de servicio de ese mismo
   proyecto de Firebase) para poder enviar los avisos.

Cómo se comporta la app:

- La primera vez que alguien entra al Inicio después de iniciar sesión, el teléfono pregunta si permite
  notificaciones (una sola vez por instalación). Con permiso, registra el token del teléfono en
  `POST /push/devices` en cada apertura y cuando Firebase lo renueva.
- Al cerrar sesión, quita el token con `DELETE /push/devices` antes de salir. Si falla, la sesión se
  cierra igual.
- Tocar un aviso abre la ruta de su `data.url` (por ejemplo `/app/tarjetas/{id}`) cuando la app la
  conoce; si no, abre la bandeja de notificaciones. Con la app abierta, un aviso nuevo actualiza la campana.
- Los avisos de Android usan el canal `avisos` («Avisos de Rinde»), que crea `MainActivity`.
- En modo demostración no se pide ni se registra nada.

### Reportes de fallos (Crashlytics)

Usa el mismo `google-services.json`: con el archivo presente, Gradle aplica también
`com.google.firebase.crashlytics`. Solo la versión publicada (`--release`) envía reportes: el error, la
pila y el modelo del teléfono, nada de la cuenta. Se ven en la consola de Firebase → Crashlytics.

### Iniciar sesión con Google

El botón «Continuar con Google» se enciende al compilar con `GOOGLE_SERVER_CLIENT_ID`. Sin ese valor, dice
«Próximamente». Todo está en el proyecto de Google Cloud **rinde-514719**:

- `GOOGLE_SERVER_CLIENT_ID` es el cliente **«Rinde web»** (`280684796924-962kcugfid4iuqsqbti5b2oieoigodhp.apps.googleusercontent.com`).
  Es público, el mismo que usa el servidor en `GOOGLE_CLIENT_ID`. La app le pide a Google un token para
  ese cliente, y el servidor lo acepta.
- Android necesita además un cliente de tipo **Android** con el paquete `online.rindecol.app` y la huella
  **SHA-1 de la llave que firma la app**. Hoy existe «Rinde Android», con la SHA-1 de la llave de
  depuración con la que se firman los APK de prueba, y «Rinde Android (subida)», con la SHA-1 de la
  llave de subida (`D2:89:22:BB:65:7F:29:75:49:AA:F3:95:B3:ED:A4:03:B6:F4:E9:84`) para la versión
  release instalada por cable. Sin ese cliente, Google responde error al elegir la cuenta.
- **Al publicar en Google Play**, la tienda vuelve a firmar la app con su propia llave. Hay que crear
  otro cliente Android con la SHA-1 de Play (Play Console → Integridad de la app → Firma de apps); si
  no, Google no funciona en la versión de la tienda.
- En QA, el servidor necesita `GOOGLE_CLIENT_ID` con el mismo valor para aceptar el token.
- iOS: en la 1.0 el botón no sale en iPhone (guía 4.8 de Apple). Para mostrarlo faltan «Iniciar sesión con
  Apple» y el cliente de iOS (`GOOGLE_IOS_CLIENT_ID`).

Ejemplo de compilación para producción:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://api.rindecol.online   --dart-define=APP_ENV=production --dart-define=GOOGLE_SERVER_CLIENT_ID=280684796924-962kcugfid4iuqsqbti5b2oieoigodhp.apps.googleusercontent.com
```

## Ejecutar en Android

```bash
flutter emulators --launch Medium_Phone_API_36   # o conecta un teléfono con depuración USB
flutter run --dart-define-from-file=config/qa.json
```

APK de prueba:

```bash
flutter build apk --debug --dart-define-from-file=config/qa.json
```

### Firmar la versión para Google Play

La versión release se firma con la **llave de subida** (alias `upload`), que nunca entra al repositorio
(es público). La llave (`rinde-subida.jks`) y su clave están en el gestor de contraseñas del equipo, a
cargo de dos custodios. Para compilar:

1. Guarda la llave **fuera del repositorio**, por ejemplo en `C:/Users/<tú>/rinde-llaves/`.
2. Crea `android/key.properties` (ya está en `android/.gitignore`). En la ruta van barras `/`:

   ```properties
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=C:/Users/<tú>/rinde-llaves/rinde-subida.jks
   ```

3. `flutter build appbundle --release --dart-define-from-file=config/production.json`

Sin `key.properties`, la versión release se firma con la llave de depuración: sirve para probar, pero
Google Play la rechaza. Para ver con qué llave quedó firmado un `.aab`:

```bash
keytool -J-Duser.language=en -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

## Pruebas

```bash
flutter analyze      # debe quedar en cero
flutter test
```

### Demostración sin servidor

```bash
flutter run --dart-define=DEMO_MODE=true
```

En la bienvenida aparece «Probar sin servidor (demo)». La franja roja abre el panel de escenarios,
fallas, región y tema. Nunca funciona en una versión *release*.

### Textos y regiones

```bash
node tool/export_l10n.mjs <fintrack>/frontend/src/locales
node tool/export_region.mjs <fintrack>/frontend/src/lib/region.js
```

Los textos propios de la app y las correcciones de traducción van en `tool/l10n_mobile/`, no en
`assets/l10n/` (se genera). El informe de la etapa actual está en `docs/ETAPA_02_DASHBOARD.md`.

## Estructura

```
lib/
  app/         arranque, rutas y navegación con guardas de sesión (go_router)
  core/        configuración de ambientes, cliente HTTP (dio), errores de la API, sesión segura
  design/      sistema visual de Rinde: tokens (colores, tipografía, espacios, movimiento) y componentes
  features/    una carpeta por módulo, separada en data / domain / application / presentation
    auth/      login, registro, recuperar contraseña y sesión
    welcome/   bienvenida sin sesión
    entry/     arranque, términos y entrada a la app
    onboarding/ bienvenida de 10 posiciones, borrador cifrado y demostración
    home/      Inicio financiero: modelos, reglas puras, estado, pantalla y tutorial
    shell/     barra de pestañas y destinos «En desarrollo»
    rin/       la mascota Rin, dibujada y animada igual que en la web
assets/        fuente Inter Tight (OFL), logo oficial, íconos lucide (ISC)
test/          pruebas unitarias y de widgets, con la misma estructura de lib/
```

Decisiones:

- Estado e inyección de dependencias con **Riverpod**.
- Navegación con **go_router**.
- HTTP con **dio**: renueva la sesión con el mismo contrato que la web.
- **flutter_secure_storage** para los tokens.
- **flutter_svg** para el logo y los íconos.
- **url_launcher** para abrir términos y privacidad.

## Fuentes de verdad

1. El frontend React **más reciente aprobado** (rama `main` de `fintrackcol-org/fintrack`). Es la
   referencia de pantallas, textos, validaciones y diseño.
2. Las auditorías en `docs/levantamiento-frontend/` de ese repositorio: sirven de trazabilidad.
3. El prototipo v5 y el Figma v4 son solo referencias secundarias.

Las fórmulas financieras viven en el backend. La app las muestra, no las recalcula.

## Reglas para no tocar Rinde Web

- Este repositorio es **solo** de la app móvil. Rinde Web se usa como referencia de **solo lectura**:
  desde aquí no se modifica su código, su Git, su backend ni su base de datos.
- Si la app necesita algo del backend que hoy no existe (por ejemplo, aceptar el login de Google
  nativo), se propone como cambio aparte en el repositorio de la web, con su propio PR y su revisión.
- Nunca se prueba contra producción ni con datos financieros reales.

## Licencias de recursos

- Inter Tight: SIL Open Font License 1.1 (`assets/fonts/OFL.txt`).
- Íconos Lucide: ISC (`assets/icons/LICENSE-lucide.txt`).
