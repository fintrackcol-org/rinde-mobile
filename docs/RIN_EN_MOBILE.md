# Rin en Rinde Mobile

Propuesta de excepción para la app móvil. **No cambia el manual visual de Rinde Web**
(`fintrack/docs/manual-visual.md`), que sigue siendo el documento oficial de marca.

Estado: **decidido el 22 de noviembre de 2026: opción B**, aplicada en el código de Rinde Mobile.
En diciembre de 2026 se agrega «Inicio y lecciones (Rinde 1.0)» (B10-6), que cambia la regla del Inicio.
Esa parte la aprueba Nicolás.

## Decisión vigente (opción B)

- **Bienvenida:** Rin aparece solo en el **saludo**, en la nota de **ingresos** y en la **celebración
  final**. No aparece en País, en las cinco escenas de «Cómo funciona», en Saldo ni en Pagos. Las notas
  de Saldo y Pagos se conservan sin el dibujo.
- **Entrada sin sesión:** grande, saluda una vez e invita a crear la cuenta (`welcome_screen.dart`,
  como el cierre de la landing).
- **Inicio y lecciones:** en la cuenta vacía, en una tarjeta que ofrece una lección y dentro de la lección.
  Las reglas están en [Inicio y lecciones (Rinde 1.0)](#inicio-y-lecciones-rinde-10).
- **Siempre:** dibujo oficial, gesto breve y quieto cuando el teléfono pide quitar las animaciones (en iPhone
  falta; ver [Siempre](#siempre)).
- El manual visual de Rinde Web no se modificó: esta decisión vale para Rinde Mobile.
- Pruebas que la fijan: `tour_test`, `hello_country_test` y `balance_payments_test`.

## Inicio y lecciones (Rinde 1.0)

Cómo se ve Rin en el Inicio y dentro de las lecciones. Qué cara pone, cuándo habla y cuándo calla lo
decide `fintrack/ml/reglas/estados-rin.md` (B10-2, v0.6); aquí está cómo se ve.

**Qué existe hoy:** solo el Rin de la cuenta vacía (`home_empty.dart`). La tarjeta (B10-4c) y la pantalla
de la lección (B11-8a) todavía no están programadas: sus imágenes son **maquetas**, con el sello puesto.

### La tarjeta del Inicio

- **Una sola tarjeta**, en su propia línea del Inicio.
- **Si el Inicio muestra un aviso, la tarjeta no sale** (fila E4 de B10-2).
- **Pendiente de decisión:** su lugar frente a la invitación, es decir, si va después de ella o si tampoco
  sale cuando hay invitación. B10-4b lo deja por confirmar y lo define Felipe en el contrato de lecciones
  (B11-1).
- **Una vez al día como máximo.** Con «Después» o «No me interesa» no vuelve ese día (B10-2 §4).
- Rin va en `compact`, con 96 de alto, como en la cuenta vacía. **Si su fila de B10-2 tiene gesto, lo hace
  una vez y queda quieto. Si no tiene, está quieto desde el comienzo.**
- Lleva el texto de la tabla y tres botones: «Ver ahora», «Después» y «No me interesa».
- **No muestra montos** ni nombra el tema de la lección.
- Se puede **silenciar** desde Cuenta, con el interruptor «Rin en el Inicio». Viene de las tarjetas B10-6,
  B10-4b (la fila en Cuenta › Preferencias) y B10-5a (que el interruptor funcione), del plan v3.3 aprobado
  por David. Todavía no está programado.
- No sale sin conexión, con la cuenta vacía ni si no se sabe si hay un pago en riesgo (B10-2).
- **Como invitado, la tarjeta de Rin no sale.** Lo aclaró David el 16-dic en B10-6: en el diseño aprobado,
  el Inicio del invitado (P04B) no lleva tarjeta de Rin, y sin cuenta no hay lecciones del servidor.

### La cuenta vacía

- **La regla vigente es B10-2: Rin saluda feliz.** Lo hace una vez por sesión, con los datos al día, y queda
  quieto.
- Con un pago en riesgo, datos viejos, un error o el Inicio cargando, está quieto y no saluda.

**La cara tranquila que se ve hoy al saludar no es una regla: es un pendiente.** La app todavía no sigue
B10-2, y lo corrige César en B10-3:

| | Regla vigente (B10-2) | Pendiente: así está hoy `home_empty.dart` |
|---|---|---|
| Cara al saludar | Feliz | Tranquilo |
| Cuándo saluda | Solo con los datos al día y sin un pago en riesgo | La primera vez que se ve la cuenta vacía en la sesión, sin mirar nada más |

### Dentro de la lección

- Rin está **pensativo** mientras explica.
- El gesto sale de la columna «Rin» de «Contratos y catálogos» §5.1. **Si la lección tiene gesto, Rin lo hace
  una vez y queda quieto. Si es «Neutral», está quieto desde el comienzo:**

| Gesto | Lecciones |
|---|---|
| Asentir | L01, L02, L09 y L24. L02 pide «señalar», que llega en B10-8; mientras tanto asiente |
| Saludar | L08 y L25 |
| Celebrar | L19, y L23 al liquidar una deuda |
| Toque | L11 y L22 |
| Sin gesto | L05 («Neutral») |

- **Nunca celebra con un pago en riesgo, ni cuando no se sabe si lo hay.** En esos casos solo asiente, si
  la lección lo pide; si pide otro gesto, no hace ninguno.
- Nunca queda sobre un campo, un botón ni el teclado.

### Siempre

- Dibujo oficial: el componente `Rin` de `lib/features/rin/`, sin cambiarle ojos, colores, proporciones ni
  brillo. Sin Rive, sin ojos blancos redondos y sin brillo exagerado.
- Solo los cuatro gestos que ya funcionan: asentir, saludar, celebrar y toque. Las chispas de celebrar son
  parte del gesto.
- El texto dice todo: para el lector de pantalla, el dibujo es decorativo.
- **Movimiento reducido:**
  - **Android:** con «Quitar animaciones» activo, Rin queda quieto y el texto dice lo mismo. `rin.dart` lee
    `MediaQuery.disableAnimations`.
  - **iPhone:** falta implementarlo. Según la documentación de Flutter (3.50.3), «Reducir movimiento» de iOS
    llega como `reduceMotion`, que solo existe en iOS, y `rin.dart` no lo consulta. Por eso hoy Rin se mueve
    en iPhone aunque esa opción esté activa. Lo debe corregir una tarjeta aparte: B10-6 no cambia código.
- Con letra 1,3 ningún botón se corta.

### Las caras y los gestos

Hechas con el componente `Rin` de la app, en `compact` y con 96 de alto. Las que tienen gesto están
tomadas cuando se nota; **después Rin queda quieto**, con la misma cara.

| | | |
|---|---|---|
| <img src="rin-inicio-lecciones/rin-empatico-sin-gesto.png" alt="Rin empático, sin gesto" width="150"><br>**A.** Empático, sin gesto | <img src="rin-inicio-lecciones/rin-curioso-asentir.png" alt="Rin curioso, asintiendo" width="150"><br>**B.** Curioso, asiente | <img src="rin-inicio-lecciones/rin-feliz-saludar.png" alt="Rin feliz, saludando" width="150"><br>**C.** Feliz, saluda |
| <img src="rin-inicio-lecciones/rin-tranquilo-sin-gesto.png" alt="Rin tranquilo, quieto" width="150"><br>**D.** Tranquilo, quieto | <img src="rin-inicio-lecciones/rin-dormido-sin-gesto.png" alt="Rin dormido, quieto" width="150"><br>**E.** Dormido, quieto | <img src="rin-inicio-lecciones/rin-pensativo-sin-gesto.png" alt="Rin pensativo, sin gesto" width="150"><br>**F.** Pensativo, sin gesto |
| <img src="rin-inicio-lecciones/rin-pensativo-asentir.png" alt="Rin pensativo, asintiendo" width="150"><br>**G.** Pensativo, asiente | <img src="rin-inicio-lecciones/rin-pensativo-saludar.png" alt="Rin pensativo, saludando" width="150"><br>**H.** Pensativo, saluda | <img src="rin-inicio-lecciones/rin-pensativo-celebrar.png" alt="Rin pensativo, celebrando con chispas" width="150"><br>**I.** Pensativo, celebra |
| <img src="rin-inicio-lecciones/rin-pensativo-toque.png" alt="Rin pensativo, con un toque" width="150"><br>**J.** Pensativo, toque | | |

### En pantalla

Hay dos clases de imágenes:

- **Capturas de la app:** la cuenta vacía (3 y 4), como está hoy.
- **Maquetas:** la tarjeta (1, 2 y 10) y la lección (5 a 9). Cada una lleva su sello. Rin es el componente
  real, con la cara y el gesto de B10-2; lo demás es un dibujo con textos de ejemplo y **no es el diseño
  final**. Los bloques grises son partes de la pantalla que no se muestran.

**Las capturas reales reemplazarán las maquetas cuando las pantallas estén programadas** (B10-4c y B11-8a).
**Ninguna maqueta se puede usar en la ficha de Play ni en la de App Store.**

#### La tarjeta del Inicio

| 1. Empático, sin gesto | 2. Curioso, asiente | 10. Con letra 1,3 |
|---|---|---|
| **Maqueta: pantalla aún no construida (B10-4c)** | **Maqueta: pantalla aún no construida (B10-4c)** | **Maqueta: pantalla aún no construida (B10-4c)** |
| <img src="rin-inicio-lecciones/maqueta-01-tarjeta-empatico.png" alt="Maqueta de la tarjeta: Rin empático, sin gesto" width="220"> | <img src="rin-inicio-lecciones/maqueta-02-tarjeta-curioso-asentir.png" alt="Maqueta de la tarjeta: Rin curioso, asiente" width="220"> | <img src="rin-inicio-lecciones/maqueta-10-tarjeta-letra-1-3.png" alt="Maqueta de la tarjeta con letra 1,3: los tres botones se leen completos" width="220"> |

#### La cuenta vacía, como está hoy

| 3. Saluda | 4. Quieto | Con letra 1,3 |
|---|---|---|
| Captura de la app | Captura de la app | Captura de la app |
| <img src="rin-inicio-lecciones/cuenta-vacia-saluda-hoy.png" alt="Cuenta vacía: Rin tranquilo saluda" width="220"> | <img src="rin-inicio-lecciones/cuenta-vacia-quieto.png" alt="Cuenta vacía: Rin quieto" width="220"> | <img src="rin-inicio-lecciones/cuenta-vacia-letra-1-3.png" alt="Cuenta vacía con letra 1,3: el botón no se corta" width="220"> |

La 3 muestra el pendiente, no la regla: Rin debe saludar con la cara **C** (feliz), y hoy la app usa la **D**
(tranquilo). La captura se cambia cuando César termine B10-3.

#### La lección

| 5. Asiente | 6. Saluda | 7. Celebra |
|---|---|---|
| **Maqueta: pantalla aún no construida (B11-8a)** | **Maqueta: pantalla aún no construida (B11-8a)** | **Maqueta: pantalla aún no construida (B11-8a)** |
| <img src="rin-inicio-lecciones/maqueta-05-leccion-asentir.png" alt="Maqueta de la lección: Rin pensativo asiente" width="220"> | <img src="rin-inicio-lecciones/maqueta-06-leccion-saludar.png" alt="Maqueta de la lección: Rin pensativo saluda" width="220"> | <img src="rin-inicio-lecciones/maqueta-07-leccion-celebrar.png" alt="Maqueta de la lección: Rin pensativo celebra, con chispas" width="220"> |

| 8. Toque | 9. Sin gesto |
|---|---|
| **Maqueta: pantalla aún no construida (B11-8a)** | **Maqueta: pantalla aún no construida (B11-8a)** |
| <img src="rin-inicio-lecciones/maqueta-08-leccion-toque.png" alt="Maqueta de la lección: Rin pensativo con un toque" width="220"> | <img src="rin-inicio-lecciones/maqueta-09-leccion-sin-gesto.png" alt="Maqueta de la lección: Rin pensativo, sin gesto" width="220"> |

Asentir y toque son gestos cortos: en una imagen quieta se parecen a «sin gesto», y en el celular se notan
por el movimiento. **En las que tienen gesto, después de hacerlo Rin queda quieto.**

#### Cómo se hacen

Las imágenes y sus comprobaciones salen de `test/docs/rin_inicio_lecciones_test.dart`. Las maquetas están
en `test/docs/rin_maquetas.dart`; no hay nada de ellas en `lib/`. Para volver a generarlas:

```
RIN_CAPTURAS=docs/rin-inicio-lecciones flutter test test/docs/rin_inicio_lecciones_test.dart
```

### Qué captura le toca a cada estado

La tabla de B10-2 completa. Gana la primera fila que se cumple. «Calla» quiere decir que la tarjeta **no
sale**.

**La tarjeta del Inicio**

| Id | Situación | Condición en `HomeView` | Estado | Gesto | Texto | Captura |
|---|---|---|---|---|---|---|
| E1 | La persona silenció a Rin | `muted` | `dormido` | sin gesto | Calla | No sale, sin captura |
| E2 | El Inicio está cargando | `hero` es `HeroLoading` | `tranquilo` | sin gesto | Calla | No sale, sin captura |
| E3 | Sin conexión, haya o no lección | `offline` | `tranquilo` | sin gesto | Calla | No sale, sin captura |
| E4 | El Inicio ya muestra un aviso | `notice` no es `null` | `tranquilo` | sin gesto | Calla | No sale, sin captura |
| E5 | Cuenta sin movimientos y pago en riesgo | `empty` y pago en riesgo | `empatico` | sin gesto | Calla | No sale, sin captura. Para la cuenta vacía, ver H1 |
| E6 | Cuenta sin movimientos y datos al día: Rin recibe | `empty`, sin `stale` ni `loadError` | `feliz` | `saludar` | Calla; quedan los textos que ya tiene `HomeEmpty` | No sale, sin captura. Para la cuenta vacía, ver H2 |
| E6b | Cuenta sin movimientos, con datos viejos o error de carga | `empty` con `stale` o `loadError` | `tranquilo` | sin gesto | Calla; quedan los textos que ya tiene `HomeEmpty` | No sale, sin captura. Para la cuenta vacía, ver H3 |
| E7 | Plan en negativo y hay lección | `HeroPlan` con `negative` y `hasOffer` | `empatico` | sin gesto | Vamos con calma. Tengo algo corto que te puede servir. ¿Lo vemos? | 1 (A) |
| E8 | No alcanza para los pagos y hay lección | `HeroPlan` con `short` y `hasOffer` | `empatico` | sin gesto | Vamos con calma. Tengo algo corto que te puede servir. ¿Lo vemos? | 1 (A) |
| E9 | Saldo bajo cero, sin plan, y hay lección | `HeroMoney` con `money` menor que cero y `hasOffer` | `empatico` | sin gesto | Vamos con calma. Tengo algo corto que te puede servir. ¿Lo vemos? | 1 (A) |
| E10 | Pago en riesgo, sin lección que se pueda ofrecer | Pago en riesgo y no `hasOffer` | `empatico` | sin gesto | Calla | No sale, sin captura |
| E11 | No se sabe cuánta plata hay | `hero` es `HeroUnknown` | `tranquilo` | sin gesto | Calla | No sale, sin captura |
| E12 | Le alcanza y hay lección: Rin descubre un dato | `HeroPlan` con `free` y `hasOffer` | `curioso` | `asentir` | Encontré algo que te puede servir. ¿Te cuento en un minuto? | 2 (B) |
| E13 | Hay saldo, sin plan, y hay lección | `HeroMoney` y `hasOffer` | `curioso` | `asentir` | Encontré algo que te puede servir. ¿Te cuento en un minuto? | 2 (B) |
| E14 | Todo va según el plan: Rin reposa | `HeroPlan` con `free` y no `hasOffer` | `tranquilo` | sin gesto | Calla | No sale, sin captura |
| E15 | Hay saldo, sin plan ni lección | `HeroMoney` y no `hasOffer` | `tranquilo` | sin gesto | Calla | No sale, sin captura |

**La cuenta vacía (`HomeEmpty`)**

La columna «Regla vigente» es B10-2. La columna «Hoy en la app» es un pendiente de B10-3, no una regla.

| Id | Situación | Regla vigente (B10-2) | Hoy en la app | Imágenes |
|---|---|---|---|---|
| H1 | Pago en riesgo, gane la fila que gane arriba (por ejemplo, E5) | Quieto y sin saludar, con la cara de la fila que gana: empático en E5 | Saluda con cara tranquila la primera vez en la sesión y después queda quieto | Cara esperada: **A**. En pantalla, la 4 muestra la cara de hoy (**D**) |
| H2 | Gana E6 | Feliz, saluda una vez por sesión y queda quieto | Saluda con cara tranquila | Cara esperada: **C**. En pantalla, la 3 muestra la cara de hoy (**D**) |
| H3 | Cualquier otro caso: E1 a E4 y E6b | Quieto y sin saludar, con la cara de la fila que gana: dormido en E1 y tranquilo en E2, E3, E4 y E6b | Igual que en H1 | Cara esperada: **E** en E1 y **D** en las demás. En pantalla, la 4 |

**Dentro de la lección**

| Id | Situación | Estado | Gesto | Captura |
|---|---|---|---|---|
| X1 | Rin explica con un pago en riesgo, o sin saber si lo hay | `pensativo` | `asentir` si la lección lo pide; si pide otro, sin gesto. Nunca `celebrar` | 5 (G) o 9 (F) |
| X2 | Rin explica y se sabe que no hay un pago en riesgo | `pensativo` | El de la lección: `asentir`, `saludar`, `celebrar`, `toque` o sin gesto | 5 (G), 6 (H), 7 (I), 8 (J) o 9 (F) |

Las filas R1 a R3 y O1 a O5 de B10-2 dicen si hay un pago en riesgo y si se puede ofrecer una lección; no
son estados y no tienen captura. Los cruces C1 a C16 usan la captura de la fila que gana.

---

El resto de este documento es la evaluación que llevó a la decisión de noviembre.

## Qué dice el manual

Sección 12 (Bienvenida): «Rin aparece dos veces y no más: saluda en la pantalla 0 y explica por qué
se pregunta por los ingresos. No da puntos ni premios, no interrumpe y no se repite en cada pantalla.
Se usa el dibujo oficial, sin versiones nuevas.»

La web cumple: Rin sale en el cierre de la landing, en el saludo de la bienvenida y en la nota de
ingresos. Dentro de la app (Inicio y demás) hoy no hay Rin en la versión aprobada.

## Qué hace la app móvil hoy

El 21 de noviembre de 2026 se decidió «Rin en todos los pasos» de la bienvenida. Eso da ocho
apariciones en lugar de dos:

| Dónde | Tamaño | Qué hace | Coincide con la web |
|---|---|---|---|
| Entrada sin sesión | grande | saluda una vez | sí (cierre de la landing) |
| Saludo (paso 0) | grande | saluda una vez | sí |
| País, idioma y moneda | 44 × 50 | asiente al elegir país | no |
| «Cómo funciona» (5 escenas) | 32 de alto | quieto; asiente en la última | no |
| Ingresos | 40 × 44, dentro de una nota | se alegra al marcar una fuente | sí |
| Saldo | 40 × 44, dentro de una nota | pensativo, quieto | no |
| Pagos | 40 × 44, dentro de una nota | curioso; un gesto al agregar | no |
| Final («¡Listo!») | grande | celebra una vez | no (la web no tiene pantalla final) |

En todas se usa el dibujo oficial (`lib/features/rin/`, portado de `Rin.jsx`), sin versiones nuevas.

## Evaluación

**Dónde aporta.** El saludo, la nota de ingresos (explica por qué se pregunta algo personal) y el
final. Son los tres momentos con carga emocional: llegar, confiar un dato y terminar.

**Dónde aporta poco.** País, las cinco escenas y Saldo. Ahí Rin no explica nada que el texto no diga:
acompaña. No estorba, pero tampoco suma.

**¿Compite con los formularios?** No. En los pasos con campos, Rin mide 40 × 44 y va dentro de una
nota arriba del formulario; nunca queda sobre un campo, un botón ni el teclado. En pantallas de 320 de
ancho y con la letra al doble no desplaza controles (probado en la etapa anterior).

**¿Distrae el movimiento?** Poco, con un matiz. Los gestos (saludar, asentir, alegrarse) ocurren una
sola vez y responden a algo que hizo la persona. Pero Rin también «respira» y parpadea todo el tiempo
(ciclos de 3,8 s y 6,4 s), y eso sí es movimiento constante junto a un formulario. Es muy leve (escala
de 0,6 % a 1,6 %), aunque en ocho pantallas seguidas se nota más que en dos.

**Accesibilidad.** Rin es decorativo para el lector de pantalla salvo en el saludo, donde se anuncia
una vez. Con «reducir movimiento» activo en el teléfono queda completamente quieto. No comunica nada
solo con el dibujo: todo lo que «dice» está en texto.

**Minimalismo.** Se conserva en cada pantalla por separado. Lo que se pierde es el efecto de las dos
apariciones: cuando Rin está en todas partes deja de ser un momento especial.

## Excepción propuesta para Mobile

1. **Bienvenida:** Rin puede acompañar todos los pasos, con estas condiciones.
   - Grande solo en el saludo y en el final.
   - En los demás pasos, como máximo 44 × 50, fuera del área de campos y botones.
   - Un gesto como máximo por acción de la persona; nunca gestos automáticos en bucle.
   - En los pasos con teclado (Saldo y Pagos) Rin queda quieto: sin respirar ni parpadear.
     *Esto último todavía no está hecho; se haría si se aprueba la excepción.*
2. **Inicio:** la propuesta de noviembre dejaba a Rin en la cuenta vacía. **La reemplaza
   [Inicio y lecciones (Rinde 1.0)](#inicio-y-lecciones-rinde-10).** Sigue en pie que no aparece sobre
   las tarjetas de plata, no tapa cifras y nunca celebra por un saldo.
3. **Tutorial del Inicio y pantallas «En desarrollo»:** sin Rin.
4. **Siempre:** dibujo oficial, respeto a «reducir movimiento», y nada de puntos, premios ni mensajes
   que interrumpan.

## Decisión que falta

Es una decisión de marca y le corresponde a quien dirige la identidad de Rinde:

- **Opción A: aprobar la excepción.** Se anota en el manual visual que en Mobile Rin acompaña la
  bienvenida completa con las condiciones de arriba. Queda por hacer el punto de «quieto con teclado».
- **Opción B: volver a la regla del manual.** Rin queda en el saludo, en Ingresos y en el final, y
  se quita de País, las escenas, Saldo y Pagos. Es un cambio pequeño en cuatro archivos.

Recomendación: **opción B con el final incluido** (tres apariciones). Mantiene lo que hace especial a
Rin y deja la bienvenida igual de clara.
