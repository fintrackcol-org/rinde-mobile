# Identificadores de Maestro: contrato entre pantallas y recorridos

Este documento dice **con qué texto o etiqueta encuentra Maestro cada botón y campo** de Rinde.
Los recorridos de `pruebas/maestro/` dependen de estos textos: si uno cambia sin avisar, el
recorrido falla y no queda claro por qué.

**Regla:** quien cambie en `lib/` un texto marcado como **Fija** en este documento lo avisa en la PR
y actualiza en la misma PR el recorrido y esta tabla. Nicolás aprueba todo lo que toque `lib/`.

Tarjeta: B16-2 (absorbe B16-3). Revisado el 26-dic-2026 sobre `main` más el arreglo de la reapertura (#72); las preguntas sin cuenta, el 29-dic-2026 con B02-3; la lección, el 30-dic-2026 con B11-8a. Los números de línea son una ayuda: manda el archivo y el texto.

## Cómo busca Maestro en Flutter

- Maestro no ve los widgets de Flutter: lee el **árbol Semantics** (el mismo que usa TalkBack).
  Encuentra un elemento por su texto visible, por su `semanticLabel` o por la etiqueta de un
  `Semantics(label: ...)`. Ver https://docs.maestro.dev/platform-support/flutter.
- El selector `id:` de Maestro lee `Semantics(identifier: ...)`, que pide Flutter 3.19 o superior.
  El proyecto usa Flutter 3.50.3 (ver `pruebas/README.md`).
- Maestro compara el texto **completo** y sin distinguir mayúsculas («Anotar» también encuentra
  «anotar»).
- Maestro lee los textos como **expresiones regulares**: `(`, `)`, `?` y `*` van escapados
  (`'Probar sin servidor \(demo\)'`), y `.*` cubre lo que cambia (`'Guardar gasto.*'`).

## Limitaciones de hoy

1. **Solo los botones de la lección (B11-8a) tienen `identifier`.** Los recorridos de hoy dependen del texto.
   Un `RindeButton` lo recibe en su parámetro `identifier`.
2. **Casi todas las etiquetas pasan por `t(...)`**, así que cambian con el idioma. Las excepciones,
   escritas fijas en el código, son «Probar sin servidor (demo)» y los nombres de los escenarios demo
   («Plan listo: libre para gastar»).
   Por eso **los recorridos se corren con la app en español** y fallan si el teléfono está en otro
   idioma.
3. La entrada «Probar sin servidor (demo)» solo existe en el APK compilado con
   `--dart-define=DEMO_MODE=true` (ver `pruebas/README.md`).

## Estabilidad

- **Fija:** la usa un recorrido. No se cambia sin avisar y sin actualizar el recorrido. La columna B16-1
  dice si la usa `anotar_gasto_demo.yaml`; «(B01-3)», que la usa `b01_bienvenida.yaml`.
- **Puede cambiar:** hoy no la usa ningún recorrido. Queda registrada para los próximos. Si un
  recorrido empieza a usarla, pasa a **Fija** en la misma PR.

Las rutas son las de `lib/app/routes.dart`. Las rutas de archivo son relativas a `lib/`.

---

## Pantallas que ya existen

### Bienvenida · `/bienvenida` (P01A, B01-2)

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| ¡Hola! Soy Rin. | `'¡Hola! Soy Rin\.'` | Saludo | `features/welcome/presentation/welcome_screen.dart:153` | **Fija** (B01-3) | No |
| ¿Qué quieres resolver con tu plata hoy? | `'¿Qué quieres resolver con tu plata hoy\?'` | Título | `features/welcome/presentation/welcome_screen.dart:164` | **Fija** (B01-3) | No |
| Ya tengo cuenta | `'Ya tengo cuenta'` | Enlace de arriba | `features/welcome/presentation/welcome_screen.dart:120` | **Fija** (B01-3) | No |
| Llegar al próximo pago | `'Llegar al próximo pago'` | Tarjeta de objetivo (`llegar`) | `features/welcome/presentation/welcome_screen.dart:73` | Puede cambiar | No |
| Organizar mis cuotas | `'Organizar mis cuotas'` | Tarjeta de objetivo (`deudas`) | `features/welcome/presentation/welcome_screen.dart:74` | **Fija** (B01-3) | No |
| Empezar a ahorrar | `'Empezar a ahorrar'` | Tarjeta de objetivo (`ahorro`) | `features/welcome/presentation/welcome_screen.dart:75` | Puede cambiar | No |
| Entender mis gastos | `'Entender mis gastos'` | Tarjeta de objetivo (`gastos`) | `features/welcome/presentation/welcome_screen.dart:76` | Puede cambiar | No |
| Continuar | `'Continuar'` | Botón; apagado hasta elegir un objetivo | `features/welcome/presentation/welcome_screen.dart:195` | **Fija** (B01-3) | No |
| Probar sin servidor (demo) | `'Probar sin servidor \(demo\)'` | Texto del enlace (fijo, sin `t()`), al final de la pantalla | `features/welcome/presentation/welcome_screen.dart:333` | **Fija** | Sí |

> La tarjeta mencionaba «Crear cuenta gratis». Ese botón ya no existe: B01-1 lo cambió por
> «Empezar sin cuenta» y B01-2 por los cuatro objetivos y «Continuar».
> Con los cuatro objetivos, el enlace de demostración puede quedar debajo del borde en un celular
> pequeño: el recorrido lo busca con `scrollUntilVisible`.

### Escenarios demo · hoja sobre la bienvenida (sin ruta propia)

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| Plan listo: libre para gastar | `'Plan listo: libre para gastar'` | Nombre del escenario (fijo, sin `t()`) | `features/onboarding/data/demo_onboarding_repository.dart:40` | **Fija** | Sí |

### Preguntas de bienvenida sin cuenta · `/bienvenida/preguntas`

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| ¿Te suele alcanzar la plata hasta tu próximo ingreso? | `'(?s)¿Te suele alcanzar la plata hasta tu próximo ingreso\?.*'` | Título de la primera pregunta | `features/onboarding/presentation/steps/enough_step.dart:28` | **Fija** (B01-3) | No |
| Llego con lo justo | `'Llego con lo justo'` | Botón de opción | `features/onboarding/presentation/steps/enough_step.dart:43` | **Fija** (B01-3) | No |
| Prefiero no responder | `'Prefiero no responder'` | Otra salida de «¿Te suele alcanzar…?» | `features/onboarding/presentation/onboarding_screen.dart:232` | Puede cambiar | No |
| ¿Cómo te entra la plata? | `'(?s)¿Cómo te entra la plata\?.*'` | Título de Ingresos | `features/onboarding/presentation/steps/income_step.dart:40` | **Fija** (B01-3) | No |
| Sueldo | `'Sueldo'` | Casilla | `features/onboarding/presentation/steps/income_step.dart:42` | **Fija** (B01-3) | No |
| ¿Cuánta plata tienes hoy? | `'(?s)¿Cuánta plata tienes hoy\?.*'` | Título de Saldo y `semanticLabel` del campo, que abre con el foco | `features/onboarding/presentation/steps/balance_step.dart:48` | **Fija** (B01-3) | No |
| ¿Qué pagos tienes por delante? | `'(?s)¿Qué pagos tienes por delante\?.*'` | Título de Pagos sin pagos; con pagos dice «Tus próximos pagos» | `features/onboarding/presentation/steps/payments_step.dart:47` | **Fija** (B01-3) | No |
| Continuar | `'Continuar'` | Botón de «¿Te suele alcanzar…?», Ingresos y Saldo; apagado hasta responder | `features/onboarding/presentation/onboarding_screen.dart:229` | **Fija** (B01-3) | No |
| Completar después | `'Completar después'` | Otra salida de Saldo | `features/onboarding/presentation/onboarding_screen.dart:251` | Puede cambiar | No |
| No tengo pagos pendientes | `'No tengo pagos pendientes'` | Botón de Pagos sin pagos; con pagos dice «Confirmar mis pagos» | `features/onboarding/presentation/onboarding_screen.dart:259` | **Fija** (B01-3) | No |
| Lo reviso después | `'Lo reviso después'` | Otra salida de Pagos | `features/onboarding/presentation/onboarding_screen.dart:265` | Puede cambiar | No |
| Atrás | `'Atrás'` | Texto del botón | `features/onboarding/presentation/widgets/onboarding_shell.dart:89` | **Fija** (B01-3) | No |

> El orden depende del objetivo (B02-3). «Organizar mis cuotas» y «Llegar al próximo pago»: pagos, ingresos
> y saldo. «Empezar a ahorrar» y «Entender mis gastos»: ingresos, saldo y pagos.

### Inicio de sesión · `/login`

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| Correo electrónico | `'(?s)Correo electrónico.*'` | Etiqueta del campo | `features/auth/presentation/login_screen.dart:191` | **Fija** (B01-3) | No |
| Contraseña | `'(?s)Contraseña.*'` | Etiqueta del campo | `features/auth/presentation/login_screen.dart:202` | **Fija** (B01-3) | No |
| Iniciar sesión (botón) | ⚠️ repetida, ver «Etiquetas repetidas» | Texto del botón | `features/auth/presentation/login_screen.dart:245` | Puede cambiar | No |
| Iniciar sesión (selector de arriba) | ⚠️ repetida | Opción del selector | `features/auth/presentation/widgets/auth_switch.dart:62` | Puede cambiar | No |
| Crear cuenta (selector de arriba) | ⚠️ repetida en registro | Opción del selector | `features/auth/presentation/widgets/auth_switch.dart:67` | Puede cambiar | No |

### Registro · `/registro`

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| ¿Cómo te llamas? * | `'¿Cómo te llamas\? \*'` | Etiqueta del campo | `features/auth/presentation/register_screen.dart:235` | Puede cambiar | No |
| Correo * | `'Correo \*'` | Etiqueta del campo | `features/auth/presentation/register_screen.dart:251` | Puede cambiar | No |
| Contraseña * | `'Contraseña \*'` | Etiqueta del campo | `features/auth/presentation/register_screen.dart:267` | Puede cambiar | No |
| Crear cuenta (botón) | ⚠️ repetida, ver «Etiquetas repetidas» | Texto del botón | `features/auth/presentation/register_screen.dart:311` | Puede cambiar | No |
| Inicia sesión | `'Inicia sesión'` | Enlace del pie | `features/auth/presentation/register_screen.dart:220` | Puede cambiar | No |
| Ya confirmé mi correo | `'Ya confirmé mi correo'` | Botón de la vista «revisa tu correo» | `features/auth/presentation/register_screen.dart:155` | Puede cambiar | No |

> La tarjeta mencionaba «Ya lo confirmé, iniciar sesión». En `main` ese botón se llama ahora
> «Ya confirmé mi correo».

### Continuar con Google · en `/login` y `/registro`

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| Continuar con Google | `'Continuar con Google'` | `Semantics(label:)` del botón activo | `features/auth/presentation/widgets/google_section.dart:161` | Puede cambiar | No |
| Continuar con Google. Próximamente | `'Continuar con Google.*'` | `Semantics(label:)` del botón apagado, cuando no hay cliente de Google configurado; se arma por partes en el código (busca «Próximamente») | `features/auth/presentation/widgets/google_section.dart:153` | Puede cambiar | No |

> Las dos variantes nunca se ven juntas: depende de si el cliente de Google está configurado. En
> el APK demo se ve la apagada. `'Continuar con Google.*'` encuentra cualquiera de las dos; para
> comprobar que el botón está activo hay que usar el texto exacto.

### Inicio y tour · `/app`

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| Omitir | `'Omitir'` (paso opcional) | Botón del tour | `features/home/presentation/tour/coach_tour.dart:317` | **Fija** | Sí |

### Barra de abajo · todas las pestañas de `/app`

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| Anotar | `'Anotar'` | Botón central de la barra | `features/shell/presentation/rinde_tab_scaffold.dart:250` | **Fija** | Sí |

> Hay otros botones «Anotar» en `features/cards/presentation/cards_screen.dart:90`,
> `features/cards/presentation/card_detail_screen.dart:257` y
> `features/plan/presentation/budget_detail_screen.dart:253`. B16-1 toca «Anotar» desde el Inicio,
> donde solo está el de la barra. Un recorrido que lo toque desde Tarjetas o Presupuestos va a
> encontrar dos (ver «Etiquetas repetidas»).

### Anotar · `/app/anotar`

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| Monto | `'Monto.*'` | `semanticLabel` del campo (en pantalla se ve «Monto *») | `features/movements/presentation/record/movement_form.dart:814` | **Fija** | Sí |
| ¿En qué fue? * | `'(?s)¿En qué fue\?.*'` | Etiqueta del campo. Su nombre accesible es «¿En qué fue?», un salto de línea y la pista; `(?s)` deja que `.*` cruce el salto | `features/movements/presentation/record/movement_form.dart:902` | **Fija** | Sí |
| Guardar gasto | `'Guardar gasto.*'` | Texto del botón; con monto dice «Guardar gasto · $ 12.000» | `features/movements/presentation/record/movement_form.dart:727` | **Fija** | Sí |

### Gasto guardado · vista de cierre de Anotar (sin ruta propia)

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| Gasto guardado | `'Gasto guardado'` | Título de la vista | `features/movements/presentation/record/saved_view.dart:165` | **Fija** | Sí |
| Gasto guardado en tu celular | (no se usa) | Título cuando el gasto quedó pendiente de envío | `features/movements/presentation/record/saved_view.dart:166` | Puede cambiar | No |

> «Gasto guardado en tu celular» **no** cuenta como éxito. Hoy `assertVisible: 'Gasto guardado'` no
> la confunde con esa variante, porque Maestro exige que todo el texto coincida con la expresión.
> Por eso el recorrido no debe usar `'Gasto guardado.*'`.

### Lección · `/app/lecciones/:id` (B11-8a)

| Texto o etiqueta | Cómo lo escribe Maestro | Tipo | Archivo:línea | Estabilidad | B16-1 |
|---|---|---|---|---|---|
| Siguiente | `id: 'leccion_siguiente'` | Botón; sale en todas las pantallas menos la última | `features/lessons/presentation/lesson_screen.dart:110` | Puede cambiar | No |
| Terminar lección | `id: 'leccion_terminar'` | El mismo botón en la última pantalla | `features/lessons/presentation/lesson_screen.dart:110` | Puede cambiar | No |

> `/app/lecciones/demo` solo abre con la sesión de demostración; con una cuenta real va al Inicio.
> Falta ver estos `identifier` en un celular con `maestro hierarchy` (punto 2 de «Por confirmar»).

---

## Etiquetas repetidas

Una etiqueta repetida en la misma pantalla hace que Maestro toque la primera que encuentra, que
puede no ser la buena. No se arreglan editando `lib/` desde esta tarjeta: se le pide a Nicolás un
`identifier`.

| Pantalla | Texto repetido | Dónde aparece | `identifier` que se pide |
|---|---|---|---|
| `/login` | Iniciar sesión | Selector de arriba (`auth_switch.dart:62`) y botón de enviar (`login_screen.dart:245`). Los dos se ven a la vez: `AuthScaffold` muestra el selector cuando recibe `mode` (`auth_scaffold.dart:95`) | `login_enviar` en el botón y `auth_switch_login` en el selector |
| `/registro` | Crear cuenta | Selector de arriba (`auth_switch.dart:67`) y botón de enviar (`register_screen.dart:311`) | `registro_enviar` en el botón y `auth_switch_registro` en el selector |
| `/app/tarjetas`, `/app/tarjetas/:id`, detalle de presupuesto | Anotar | Barra de abajo (`rinde_tab_scaffold.dart:250`) y botón propio de la pantalla (ver arriba) | `barra_anotar` en el botón de la barra |
| País y recorrido de la bienvenida, y tour del Inicio | Omitir | Bienvenida con cuenta (`onboarding_screen.dart:168`) y tour del Inicio (`coach_tour.dart:317`). No se ven juntos, pero un recorrido que pase por los dos debe saber cuál espera | `bienvenida_omitir` y `tour_omitir` |

Mientras no haya `identifier`, un recorrido puede usar `index:` o `below:`/`above:` de Maestro, que
son frágiles. Por eso se pide el `identifier`.

---

## Pendientes: pantallas que aún no existen o están en curso

Para cada una se propone la etiqueta visible y el `identifier` que se le pedirá a quien la
construya. Lo decide Nicolás (ver «Por confirmar»).

| Pantalla | Tarjeta | Estado hoy | Etiqueta visible propuesta | `identifier` propuesto |
|---|---|---|---|---|
| Bienvenida sin cuenta (P01A) | B01-2 | Hecha (ver la tabla de Bienvenida) | «Continuar» y los cuatro objetivos | `bienvenida_continuar`, `bienvenida_objetivo_<valor>` (por ejemplo `bienvenida_objetivo_deudas`) y `bienvenida_ya_tengo_cuenta` |
| Preguntas sin cuenta: cerrar y reabrir sigue donde iba | B02 | B02-1 fusionada (#60). La pantalla `/bienvenida/preguntas` existe | «Continuar» | `preguntas_continuar` (y `preguntas_atras`, `preguntas_despues`) |
| Guarda tu plan | B04-2 | No existe | «Guardar mi plan» | `guardar_plan_crear_cuenta` (y `guardar_plan_ahora_no` si hay salida) |
| Planes | B13-10 | Ruta `/app/planes` existe; la pantalla nueva no | «Elegir plan» en cada plan | `plan_elegir_<id>`, con el id del plan (por ejemplo `plan_elegir_mensual`) |
| Tarjeta de Rin | B10-4c | No existe | «Entendido» | `rin_tarjeta_cerrar` (y `rin_tarjeta_accion` si lleva botón de acción) |

Convención propuesta para los `identifier`: minúsculas, sin tildes, `pantalla_accion` en español,
y que no cambien con el idioma ni con el texto visible.

---

## Por confirmar con Nicolás

1. **¿Se pide `Semantics(identifier: ...)` en las pantallas nuevas, en vez de depender del texto?**
   Para la lección, Nicolás dijo que sí (30-dic-2026, B11-8a). Falta decidirlo para las demás.
   Ventaja: los recorridos sirven en cualquier idioma y no se rompen al cambiar un texto. Costo: una
   línea más por botón. Lo decide Nicolás.
2. **¿`identifier` aparece en Android con Flutter 3.50.3?** Maestro lo pide desde 3.19. Para
   confirmarlo: agregar un `identifier` de prueba a un botón en una rama local, correr
   `maestro hierarchy` con el celular conectado y ver que aparece como `resource-id`.
3. **Las cuatro etiquetas repetidas de arriba:** ¿se agregan los `identifier` en una tarjeta aparte?

## Cómo comprobar este documento

- Cada etiqueta de las tablas aparece en `lib/` en el archivo indicado:
  `git grep -n "Guardar gasto" -- lib` (cambia el texto en cada caso).
- Cada texto que usa `pruebas/maestro/anotar_gasto_demo.yaml` está en la tabla con **B16-1 = Sí**.
- Si una línea cambió, se actualiza aquí. El número de línea es una ayuda: lo que manda es el
  archivo y el texto.
