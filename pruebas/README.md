# Pruebas en el celular con Maestro

[Maestro](https://docs.maestro.dev) toca la app como una persona en un celular Android real: abre la
app, toca botones, escribe y comprueba lo que se ve en la pantalla. Los recorridos están en
`pruebas/maestro/` y se corren antes de cada versión, sin que nadie tenga que repetirlos a mano.

Esta guía va desde un PC con Windows sin nada instalado hasta tener el recorrido pasando
**3 veces seguidas** en un celular, con la evidencia guardada. Síguela en orden: cada paso termina
con una comprobación. No pases al siguiente hasta que la comprobación salga como se indica.

> **Regla fija: nunca cuentas ni datos reales.** El recorrido de anotar usa el modo demostración
> (`DEMO_MODE=true`), que no sale a la red ni usa el servidor. El de la bienvenida corre contra QA, sin
> crear cuentas y con montos ficticios que quedan solo en el celular. Ningún YAML lleva correos,
> contraseñas, nombres, teléfonos, montos o descripciones reales. Ninguna captura que se comparta
> puede mostrar datos personales.

## Recorridos

| Archivo | Qué comprueba | Duración aprox. |
|---|---|---|
| `maestro/anotar_gasto_demo.yaml` | Entra en demo («Plan listo: libre para gastar»), anota un gasto de 12.000 y ve «Gasto guardado» | 65 s |
| `maestro/b01_bienvenida.yaml` | Elige un objetivo, responde 2 preguntas sin cuenta, cierra la app y al abrirla sigue donde iba. Usa otro APK: `flutter build apk --profile --dart-define-from-file=config/qa.json` | 83 s |

## Contenido

0. [Antes de empezar](#0-antes-de-empezar)
1. [Clonar el repo](#1-clonar-el-repo)
2. [Java](#2-java-17-o-superior)
3. [Android Studio y Android SDK](#3-android-studio-y-android-sdk)
4. [Flutter](#4-flutter)
5. [Maestro](#5-maestro)
6. [Comprobación general](#6-comprobación-general)
7. [Preparar el celular](#7-preparar-el-celular)
8. [Compilar e instalar el APK demo](#8-compilar-e-instalar-el-apk-demo)
9. [Correr el recorrido una vez](#9-correr-el-recorrido-una-vez)
10. [Correr 3 veces seguidas y guardar la evidencia](#10-correr-3-veces-seguidas-y-guardar-la-evidencia)
11. [Problemas comunes](#11-problemas-comunes)
12. [Escribir o arreglar un recorrido](#12-escribir-o-arreglar-un-recorrido)

---

## 0. Antes de empezar

**Necesitas:**

| Qué | Detalle |
|---|---|
| PC | Windows 10 u 11, con permisos para instalar programas |
| Espacio en disco | Unos 15 GB libres (Android Studio, SDK, NDK, Flutter y la primera compilación) |
| Internet | Las descargas suman varios GB. La primera compilación descarga además las dependencias de Gradle |
| Celular | Android **de prueba, sin la app de Rinde de la tienda** (el de referencia del equipo es el **Galaxy A21s**). El APK de prueba usa el mismo paquete que la app real: no se instala encima de ella y el recorrido borra los datos de la app (`clearState`) |
| Cable USB | **De datos**, no solo de carga. Si `adb devices` no ve el celular, prueba con otro cable |
| GitHub | Acceso al repo `fintrackcol-org/rinde-mobile` (para clonar basta con lectura) |

**Tiempo aproximado:** de 1 a 2 horas la primera vez, casi todo en descargas. Las siguientes
veces, solo los pasos 8 a 10 (unos 10 minutos).

**Sobre la terminal:**

- Usa **PowerShell** (menú Inicio → «PowerShell»). Todos los comandos de esta guía son de PowerShell.
- **No uses WSL.** La guía de Maestro lo desaconseja en Windows.
- **Cada vez que cambies una variable de entorno (PATH, JAVA_HOME, ANDROID_HOME), cierra la
  terminal y abre una nueva.** Las terminales que ya estaban abiertas no ven el cambio y dirán que
  el comando «no se reconoce». Ese error no significa que la instalación esté mal.

---

## 1. Clonar el repo

Si no tienes Git, instálalo desde <https://git-scm.com/download/win> con las opciones por defecto.

```powershell
git clone https://github.com/fintrackcol-org/rinde-mobile.git $env:USERPROFILE\Documents\rinde
```

```powershell
cd $env:USERPROFILE\Documents\rinde
```

La app está en la **raíz** del repo, así que no hay una subcarpeta `rinde/` dentro. En esta guía,
«la raíz del repo» es la carpeta donde están `pubspec.yaml`, `lib/` y `pruebas/`.

**Comprobación:** con `dir pubspec.yaml` el archivo existe.

---

## 2. Java 17 o superior

Maestro y la compilación de Android necesitan un JDK 17 o superior. Se probó con el **JDK 21**.

1. Mira si ya tienes uno:

   ```powershell
   Get-ChildItem 'C:\Program Files\Java' -Name
   ```

   Si aparece una carpeta `jdk-17…`, `jdk-21…` o superior, ya lo tienes. Si no, descarga e instala
   el JDK 21 (Oracle o Eclipse Temurin, <https://adoptium.net>) con las opciones por defecto.

2. Define `JAVA_HOME` con el nombre **exacto** de la carpeta que viste. Por ejemplo, `jdk-21.0.12`,
   no `jdk-21`, si esa carpeta no existe:

   ```powershell
   [Environment]::SetEnvironmentVariable('JAVA_HOME','C:\Program Files\Java\jdk-21.0.12','User')
   ```

3. Cierra la terminal, abre una nueva y comprueba:

   ```powershell
   Test-Path "$env:JAVA_HOME\bin\java.exe"
   ```

   ```powershell
   java -version
   ```

**Comprobación:** `Test-Path` responde `True` y `java -version` muestra 17 o superior.

> Si `Test-Path` responde `False`, revisa **Variables de entorno → Variables del sistema**. Puede
> haber un `JAVA_HOME` viejo que apunta a una carpeta que no existe. La variable de usuario manda
> sobre la del sistema, pero conviene corregir o borrar la del sistema (con permisos de administrador).

---

## 3. Android Studio y Android SDK

### 3.1 Instalar Android Studio

1. Descarga Android Studio de <https://developer.android.com/studio> e instálalo con las opciones
   por defecto.
2. Ábrelo una vez y deja que el asistente descargue el SDK. Queda en
   `%LOCALAPPDATA%\Android\Sdk` (es decir, `C:\Users\<tu usuario>\AppData\Local\Android\Sdk`).
3. En **More Actions → SDK Manager → pestaña SDK Tools**, marca
   **Android SDK Command-line Tools (latest)** y **Android SDK Platform-Tools**, y dale **Apply**.

### 3.2 Variables de entorno

```powershell
[Environment]::SetEnvironmentVariable('ANDROID_HOME',"$env:LOCALAPPDATA\Android\Sdk",'User')
```

```powershell
[Environment]::SetEnvironmentVariable('Path',[Environment]::GetEnvironmentVariable('Path','User')+";$env:LOCALAPPDATA\Android\Sdk\platform-tools",'User')
```

### 3.3 Paquetes que pide el proyecto: SDK 36, Build-Tools 36 y NDK 28.2

Flutter pide **Android SDK 36**, y la compilación pide el **NDK 28.2.13676358** (unos 700 MB de
descarga y 2 GB instalado).

`sdkmanager` ahora redirige a la nueva **Android CLI** (`android.exe`), que nombra los paquetes con
**`/`**, no con `;`. Si usas la forma vieja (`"platforms;android-36"`), responde
«Package platforms not found» y no instala nada. Usa esta:

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\cmdline-tools\latest\bin\android.exe" sdk install platforms/android-36 build-tools/36.0.0 ndk/28.2.13676358 --no-metrics
```

`--no-metrics` evita que la herramienta envíe datos de uso a Google. Es opcional.

> **El NDK hay que instalarlo a mano.** Si no lo haces, la primera compilación falla con
> «Android sdkmanager did not install NDK 28.2.13676358». Gradle intenta instalarlo solo con
> `sdkmanager` y choca con el mismo cambio a la Android CLI.

**Comprobación** (en una terminal nueva):

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\cmdline-tools\latest\bin\android.exe" sdk list --no-metrics
```

En la lista deben aparecer `platforms/android-36`, `build-tools/36.0.0`, `ndk/28.2.13676358` y
`platform-tools`. Además, `adb version` debe responder.

---

## 4. Flutter

El proyecto pide **Dart 3.14 o superior** (`pubspec.yaml`). Se probó con Flutter **3.50.3** estable
(Dart 3.14.3).

1. Instala Flutter estable en `C:\src\flutter`. No lo pongas en `Program Files`, que exige
   permisos de administrador. Hay dos formas:

   - **Con Git (recomendada, fácil de actualizar):**

     ```powershell
     git clone https://github.com/flutter/flutter.git -b stable C:\src\flutter
     ```

   - **Con el zip:** descárgalo de <https://docs.flutter.dev/get-started/install/windows> y
     descomprímelo para que quede `C:\src\flutter\bin\flutter.bat`.

2. Agrégalo al PATH:

   ```powershell
   [Environment]::SetEnvironmentVariable('Path',[Environment]::GetEnvironmentVariable('Path','User')+';C:\src\flutter\bin','User')
   ```

3. Cierra la terminal, abre una nueva y comprueba. La primera vez tarda unos minutos, porque
   descarga sus herramientas:

   ```powershell
   flutter --version
   ```

   ```powershell
   flutter doctor
   ```

**Comprobación:** `flutter --version` muestra Dart 3.14 o superior, y en `flutter doctor` salen con
`[√]` las líneas **Flutter** y **Android toolchain**. Las de Chrome y Visual Studio no hacen falta
para estas pruebas.

> Si **Android toolchain** sale con `[!]` y dice «Flutter requires Android SDK 36», vuelve al
> paso 3.3. Si pide aceptar licencias, corre `flutter doctor --android-licenses` y acepta con `y`.

---

## 5. Maestro

Se probó con Maestro **2.13.0**.

1. Abre <https://github.com/mobile-dev-inc/maestro/releases>. En la última versión, baja hasta
   **Assets** y descarga **`maestro.zip`**.
2. Descomprímelo en `C:\`. El zip ya trae una carpeta `maestro` adentro, así que debe quedar
   **`C:\maestro\bin\maestro.bat`**. Revisa que no te quede doble (`C:\maestro\maestro\bin`).
3. Agrégalo al PATH:

   ```powershell
   [Environment]::SetEnvironmentVariable('Path',[Environment]::GetEnvironmentVariable('Path','User')+';C:\maestro\bin','User')
   ```

4. Cierra la terminal, abre una nueva y comprueba:

   ```powershell
   maestro --version
   ```

**Comprobación:** `maestro --version` muestra la versión (por ejemplo, `2.13.0`). `maestro --help`
muestra la lista de comandos.

---

## 6. Comprobación general

Antes de conectar el celular, en una terminal nueva:

```powershell
foreach ($c in 'git','java','adb','flutter','maestro') { '{0,-8} {1}' -f $c, ((Get-Command $c -ErrorAction SilentlyContinue).Source) }
```

Las cinco líneas deben mostrar una ruta. Una línea vacía quiere decir que esa herramienta no está
en el PATH: vuelve a su paso.

---

## 7. Preparar el celular

### 7.1 Activar las opciones de desarrollador y la depuración USB

1. **Ajustes → Acerca del teléfono** y toca **7 veces «Número de compilación»**. Si te lo pide,
   escribe el PIN. Debe salir «Ahora eres desarrollador».
   - **Samsung (A21s):** Ajustes → Acerca del teléfono → **Información de software** → Número de compilación.
   - **ZTE:** Ajustes → Acerca del teléfono → **Versión** (o Información del software) → Número de compilación.
2. Entra a **Opciones de desarrollador** (Samsung: al final de Ajustes; otros: Ajustes → Sistema;
   o búscalo con la lupa de Ajustes) y activa:
   - **Depuración USB** (obligatorio).
   - **Instalar vía USB**, si aparece. En algunas marcas, sin esto `adb install` falla.
   - **Pantalla activa** («Stay awake»): la pantalla no se apaga mientras carga. Si se apaga, el
     recorrido falla.
   - Recomendado: baja a **0,5x** la *escala de animación de ventana*, la de *transición* y la de
     *duración del animador*. Los recorridos quedan más estables.
3. **Idioma del celular: Español** (Ajustes → Administración general o Sistema → Idioma). Los
   recorridos buscan los textos en español; con el celular en inglés o portugués la app cambia de
   idioma y el recorrido falla desde el paso 1.

### 7.2 Conectar

1. Conecta el celular con el cable USB de datos. Si pregunta el modo USB, elige **Transferencia de archivos**.
2. Desbloquéalo. Cuando aparezca **«¿Permitir depuración USB?»**, marca *Permitir siempre desde
   este equipo* y toca **Permitir**.
3. En la PC:

   ```powershell
   adb devices
   ```

**Comprobación:** aparece una línea con un número de serie y la palabra **`device`**:

```
List of devices attached
0123456789ABCDEF    device
```

| Si ves… | Haz esto |
|---|---|
| Nada en la lista | Prueba con otro cable o puerto USB. En Samsung, instala el **Samsung Android USB Driver** (de la web de desarrolladores de Samsung) y vuelve a conectar |
| `unauthorized` | Desbloquea el celular y acepta el aviso de depuración USB. Si no aparece, en Opciones de desarrollador toca **Revocar autorizaciones de depuración USB** y reconecta |
| `offline` | Desconecta y conecta otra vez, o corre `adb kill-server` y luego `adb devices` |

### 7.3 Mantener la pantalla encendida desde la PC (opcional)

Si no encuentras «Pantalla activa», puedes hacer lo mismo desde la PC: la pantalla queda encendida
mientras el celular esté conectado por USB.

```powershell
adb shell svc power stayon usb
```

Para volver a la configuración normal al terminar:

```powershell
adb shell svc power stayon false
```

Para despertar la pantalla si se apagó:

```powershell
adb shell input keyevent KEYCODE_WAKEUP
```

---

## 8. Compilar e instalar el APK demo

Todo desde la raíz del repo:

```powershell
cd $env:USERPROFILE\Documents\rinde
```

1. Descarga las dependencias:

   ```powershell
   flutter pub get
   ```

2. Compila el APK de depuración en modo demo. La **primera vez tarda entre 5 y 10 minutos**
   (Gradle descarga sus dependencias); las siguientes, entre 1 y 2:

   ```powershell
   flutter build apk --debug --dart-define=DEMO_MODE=true
   ```

   **Comprobación:** termina con `√ Built build\app\outputs\flutter-apk\app-debug.apk`. El archivo
   pesa unos 175 MB, lo normal en una versión de depuración.

3. Instálalo en el celular. `-r` reemplaza una versión anterior si ya estaba instalada:

   ```powershell
   adb install -r build/app/outputs/flutter-apk/app-debug.apk
   ```

   **Comprobación:** responde `Success`. Si el celular muestra un aviso de seguridad, acéptalo.

> **¿Por qué de depuración y no *release*?** El modo demo nunca se activa en una versión *release*,
> aunque se compile con `DEMO_MODE=true` (`AppConfig.demoMode` en `lib/core/config/app_config.dart`).
> Así es imposible que llegue a la tienda.

**Cuándo recompilar:** cada vez que traigas cambios nuevos de `main` (`git pull`). El YAML no
necesita recompilar: si solo cambias el recorrido, vuelve a correrlo.

---

## 9. Correr el recorrido una vez

Con el celular **conectado, desbloqueado y con la pantalla encendida**:

```powershell
maestro test pruebas/maestro/anotar_gasto_demo.yaml
```

**No toques el celular mientras corre.** Maestro abre la app desde cero (borra sus datos), entra en
la demo y anota el gasto solo. Tarda alrededor de un minuto.

**Comprobación:** todas las líneas terminan en **COMPLETED** y el comando termina sin error:

```
Running on 0123456789ABCDEF
 > Flow Anotar un gasto (demo)
Launch app "online.rindecol.app" with clear state...COMPLETED
Scrolling DOWN until "Probar sin servidor \(demo\)" is visible...COMPLETED
Take screenshot capturas/anotar_gasto_demo/01_bienvenida...COMPLETED
Tap on "Probar sin servidor \(demo\)"...COMPLETED
...
Tap on "Guardar gasto.*"...COMPLETED
Assert that "Gasto guardado" is visible...COMPLETED
Take screenshot capturas/anotar_gasto_demo/08_gasto_guardado...COMPLETED
```

Si un paso dice **FAILED**, Maestro se detiene ahí y muestra la carpeta con la evidencia del fallo.
Ve a [Problemas comunes](#11-problemas-comunes).

### Qué hace el recorrido, paso a paso

| # | Pantalla | Qué hace Maestro | Captura |
|---|---|---|---|
| 1 | Bienvenida | Baja hasta «Probar sin servidor (demo)» y lo toca | `01_bienvenida` |
| 2 | Hoja de escenarios | Toca «Plan listo: libre para gastar» | `02_escenarios` |
| 3 | Inicio con el tour | Si aparece el tour, toca «Omitir» | `03_tour` |
| 4 | Inicio | Toca «Anotar» en la barra de abajo | `04_inicio` |
| 5 | Anotar un gasto | Toca «Monto» y escribe 12000 | `05_formulario`, `06_monto` |
| 6 | Anotar un gasto | Toca «¿En qué fue?», escribe «Almuerzo de prueba» y oculta el teclado | `07_descripcion` |
| 7 | Anotar un gasto | Toca «Guardar gasto · $ 12.000» | — |
| 8 | Gasto guardado | Comprueba que dice «Gasto guardado» | `08_gasto_guardado` |

### Aclaración: qué no comprueba

La demo **no tiene servidor**, así que no recalcula nada. En «Gasto guardado», «Tu saldo ahora»
sigue en **$ 412.300** después de anotar el gasto, porque en el escenario «Plan listo» el saldo es
una cifra fija (`lib/features/home/data/demo_home_repository.dart`, `_plan`). El recorrido comprueba
que el flujo de anotar funciona de punta a punta en el celular, no los cálculos del saldo ni del
plan: esos dependen del servidor y se prueban contra él.

---

## 10. Correr 3 veces seguidas y guardar la evidencia

El recorrido se da por bueno cuando pasa **3 veces seguidas sin tocar el celular**. Este bloque
corre las 3 veces, se detiene si una falla y, por cada corrida, guarda la salida de la terminal y las
8 capturas del celular en `Documentos\evidencias_maestro\<fecha_hora>`, **fuera del repo**.

Cópialo completo y pégalo en PowerShell, desde la raíz del repo:

```powershell
$ev = Join-Path $env:USERPROFILE ("Documents\evidencias_maestro\anotar_gasto_demo_" + (Get-Date -Format 'yyyy-MM-dd_HHmm'))
New-Item -ItemType Directory -Force $ev | Out-Null
adb shell input keyevent KEYCODE_WAKEUP
foreach ($i in 1..3) {
  $antes = Get-ChildItem "$env:USERPROFILE\.maestro\tests" -Directory -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name
  $inicio = Get-Date
  $salida = & cmd /c "maestro --no-ansi test pruebas/maestro/anotar_gasto_demo.yaml 2>&1"
  $codigo = $LASTEXITCODE
  $fin = Get-Date
  $titulo = "# Corrida $i de 3 - inicio $($inicio.ToString('yyyy-MM-dd HH:mm:ss')) - fin $($fin.ToString('HH:mm:ss')) - $([int]($fin-$inicio).TotalSeconds) s - codigo de salida $codigo"
  @("> maestro test pruebas/maestro/anotar_gasto_demo.yaml", $titulo, "") + $salida | Out-File -Encoding utf8 "$ev\corrida_${i}_terminal.txt"
  $nueva = Get-ChildItem "$env:USERPROFILE\.maestro\tests" -Directory -ErrorAction SilentlyContinue | Where-Object { $antes -notcontains $_.Name } | Select-Object -First 1
  if ($nueva) {
    $capturas = Join-Path $nueva.FullName 'Anotar un gasto (demo)\takeScreenshot\capturas\anotar_gasto_demo'
    New-Item -ItemType Directory -Force "$ev\corrida_${i}_capturas" | Out-Null
    if (Test-Path $capturas) { Copy-Item "$capturas\*.png" "$ev\corrida_${i}_capturas" }
    $n = @(Get-ChildItem "$ev\corrida_${i}_capturas\*.png" -ErrorAction SilentlyContinue).Count
    if ($n -lt 8) { "FALTAN CAPTURAS en la corrida ${i}: $n de 8 (¿cambió el name: del YAML?)" }
  }
  "Corrida $i -> codigo $codigo ($([int]($fin-$inicio).TotalSeconds) s)"
  if ($codigo -ne 0) { "FALLO: revisa $ev\corrida_${i}_terminal.txt y $($nueva.FullName)"; break }
}
"Evidencia en: $ev"
```

**Comprobación:** las tres líneas dicen `codigo 0`:

```
Corrida 1 -> codigo 0 (67 s)
Corrida 2 -> codigo 0 (65 s)
Corrida 3 -> codigo 0 (65 s)
Evidencia en: C:\Users\<tu usuario>\Documents\evidencias_maestro\anotar_gasto_demo_2026-12-13_1719
```

La carpeta de evidencia queda así:

```
anotar_gasto_demo_<fecha_hora>\
  corrida_1_terminal.txt        salida completa de Maestro, con hora y código de salida
  corrida_1_capturas\           01_bienvenida.png … 08_gasto_guardado.png
  corrida_2_terminal.txt
  corrida_2_capturas\
  corrida_3_terminal.txt
  corrida_3_capturas\
```

### Dónde guarda Maestro sus propios resultados

Además de la copia anterior, cada corrida deja todo en la carpeta de Maestro:

```
%USERPROFILE%\.maestro\tests\<fecha_hora>\Anotar un gasto (demo)\
  takeScreenshot\capturas\anotar_gasto_demo\   las capturas de cada paso
  screenshots\                                 captura del momento en que falló un paso
  screen-hierarchy\                            árbol de elementos que leyó Maestro al fallar
  commands.json                                cada paso con su estado
```

### Antes de compartir la evidencia

- Las capturas solo deben mostrar datos de la demo. Desde la captura 03, la franja roja «DEMO · SIN BACKEND» lo confirma
  (la 01 y la 02 son la bienvenida y la hoja de escenarios, que no la tienen).
- Revisa que la **barra de notificaciones** del celular no muestre nada personal (mensajes,
  nombres). Si lo muestra, silencia las notificaciones y vuelve a correr.
- Anota en el reporte el **modelo del celular**, la **fecha** y el **commit** del repo
  (`git log -1 --oneline`).

---

## 11. Problemas comunes

| Síntoma | Causa | Solución |
|---|---|---|
| `'flutter'` (o `maestro`, `adb`) «no se reconoce como nombre de un cmdlet» | La terminal se abrió antes de cambiar el PATH | Ciérrala y abre una nueva. Si sigue, revisa el paso 6 |
| `sdkmanager … "platforms;android-36"` responde «Package platforms not found» | La nueva Android CLI usa `/` en vez de `;` | Usa `android.exe sdk install platforms/android-36` (paso 3.3) |
| `flutter doctor`: «Flutter requires Android SDK 36» | Falta la plataforma 36 | Paso 3.3 |
| La compilación falla con «Android sdkmanager did not install NDK 28.2.13676358» | Gradle no puede instalar el NDK por sí solo | `android.exe sdk install ndk/28.2.13676358` (paso 3.3) y vuelve a compilar |
| La compilación falla con un error de Java o JAVA_HOME | `JAVA_HOME` apunta a una carpeta que no existe | Paso 2: `Test-Path "$env:JAVA_HOME\bin\java.exe"` debe dar `True` |
| `adb devices` no muestra nada, o muestra `unauthorized` | Cable, driver o permiso | Tabla del paso 7.2 |
| `adb install` falla con `INSTALL_FAILED_USER_RESTRICTED` | El celular bloquea las instalaciones por USB | Activa **Instalar vía USB** en Opciones de desarrollador |
| El primer paso falla (no encuentra «Probar sin servidor \(demo\)» al bajar) y la captura sale **negra** | La pantalla estaba apagada o bloqueada | `adb shell input keyevent KEYCODE_WAKEUP`, desbloquea y deja **Pantalla activa** (paso 7.1 o 7.3) |
| «Element not found» desde el paso 1 y la app se ve en inglés o portugués | El celular no está en español | Paso 7.1, punto 3 |
| `adb install` falla con `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | En el celular está la app de Rinde de la tienda (mismo paquete, otra firma) | Usa un celular de prueba. **No desinstales la app real de un celular personal**: perderías la sesión y sus datos |
| El primer paso falla y la captura muestra la bienvenida **sin** «Probar sin servidor (demo)» | El APK instalado no es el de modo demo | Recompila con `--dart-define=DEMO_MODE=true` y reinstala (paso 8) |
| Falla «Element not found» en un paso | El texto o nombre accesible cambió en la app, o la pantalla tardó más de lo esperado | Abre `screen-hierarchy\` en la carpeta del fallo y busca el nombre real del elemento. Si es por tiempos, sube el `timeout` de su `extendedWaitUntil` |
| Termina con «Gasto guardado en tu celular» en vez de «Gasto guardado» | El gasto quedó pendiente de envío | En demo no debería pasar: repórtalo como hallazgo de la app |
| Pasa en un celular y falla en el A21s | El A21s es más lento | Sube los `timeout`. Nunca uses pausas fijas |

---

## 12. Escribir o arreglar un recorrido

- **Los textos son expresiones regulares.** `(`, `)`, `?`, `*`, `.` y `+` se escapan con `\`
  (`'Probar sin servidor \(demo\)'`) o se usan a propósito (`'Guardar gasto.*'`). Escribe los
  textos entre comillas simples para que YAML no toque las `\`.
- **Busca los textos en el código y compruébalos en el árbol**, no los copies de la pantalla. Maestro
  lee el árbol de accesibilidad (Semantics) de Flutter, y el nombre accesible a veces no es el texto
  que se ve. El árbol real queda en `screen-hierarchy\` cuando un paso falla, y también se puede ver
  en vivo con `maestro studio`.
- **Espera con `extendedWaitUntil`**, no con pausas fijas: el A21s es lento y los tiempos varían.
- **Lo que la app abre sola** (tour, avisos) se cierra con pasos `optional: true` para que el
  recorrido no dependa de que aparezca.
- **Una captura por paso** con `takeScreenshot: capturas/<recorrido>/<NN>_<paso>`, para que la
  evidencia se lea en orden.
- Antes de correr un recorrido nuevo, valida su sintaxis:

  ```powershell
  maestro check-syntax pruebas/maestro/<recorrido>.yaml
  ```

### Por qué `anotar_gasto_demo.yaml` está escrito así

| Paso | Por qué es así |
|---|---|
| `launchApp` con `clearState: true` | Cada corrida empieza sin sesión ni datos: el resultado no depende de la anterior |
| Cierra el tour con «Omitir» (opcional) | El escenario «Plan listo» no tiene el tutorial hecho y `clearState` borra el «ya lo vi»: el tour se abre en cada corrida y tapa la barra de abajo |
| `tapOn: 'Monto.*'` | El campo se ve como «Monto \*» y su nombre accesible es «Monto» |
| Escribe una descripción | Es obligatoria. Sin ella, el gasto no se guarda |
| `tapOn: '(?s)¿En qué fue\?.*'` | Su nombre accesible es «¿En qué fue?», un salto de línea y la pista («almuerzo, taxi, arriendo…»), sin el «\*» que se ve. `(?s)` deja que `.*` cruce el salto de línea |
| `hideKeyboard` antes de guardar | Que el teclado no tape el botón |
| `tapOn: 'Guardar gasto.*'` | Con monto, el botón dice «Guardar gasto · $ 12.000» |
| `assertVisible: 'Gasto guardado'` exacto | «Gasto guardado en tu celular» quiere decir que quedó pendiente de envío: en demo no debería salir |

---

## Versiones con que se probó

Probado el 13-dic-2026 en un ZTE Blade V50 Vita: 3 de 3 corridas seguidas en verde, con la bienvenida
anterior. **Pendiente:** volver a correr las 3 seguidas con la bienvenida P01A (el paso 1 ahora baja
hasta el enlace con `scrollUntilVisible`) y hacerlo en el Galaxy A21s de referencia.

| Herramienta | Versión |
|---|---|
| Windows | 11 |
| Java (JDK) | 21.0.12 |
| Flutter / Dart | 3.50.3 estable / 3.14.3 |
| Android SDK Platform / Build-Tools | 36 / 36.0.0 |
| Android NDK | 28.2.13676358 |
| Maestro | 2.13.0 |
