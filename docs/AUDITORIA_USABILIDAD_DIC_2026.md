# Punto 5 — Auditoría de usabilidad de Rinde (app móvil)

3-dic-2026. 7 revisores (6 con el código y 1 en el emulador), 122 hallazgos, 29 graves con verificación adversarial; aquí van unidos y sin repetir.

Las rutas `lib/...` son de `C:/Users/57317/Desktop/rinde-wt/frecuencias` (rama `feat/usabilidad`, igual a main). Las rutas `backend/...` son del repo `fintrack`. Las capturas `p5-*.jpg` están en `C:/Users/57317/AppData/Local/Temp/claude/e8e06f2ee54dfd05/0494577e-2e44-459f-9405-0b045bab8b5f/scratchpad/emu/`.

## 1. Resumen

1. **Anotar un gasto de hoy es fácil.** Lo difícil es todo lo que pasa antes y después: registrar un crédito, entender cuánta plata hay y corregir un error.
2. **Lo más grave está en Deudas.** Un crédito que ya va por la mitad no se puede registrar bien. Un error en el campo de cuotas guarda un plazo equivocado sin avisar. En el emulador, la tarea 4 (registrar un crédito de 120 cuotas) no se pudo completar.
3. **Hay errores que mueven la plata en silencio.** Escribir «prima» o «sueldo» en un gasto lo convierte en ingreso. Si se borra el gasto de un abono, la cuota sigue contando como pagada. El 1.º de cada mes los presupuestos «desaparecen».
4. **Mi plata y el Inicio no dicen lo mismo.** Son dos cifras con cuatro nombres distintos. A veces Mi plata dice «Alcanza todo el mes» en verde mientras el Inicio dice «Te faltan» en rojo.
5. **Casi nada se puede corregir desde donde se ve el error.** La confirmación no tiene «Corregir», «Editar» queda al final del detalle y borrar no tiene «Deshacer». Además, quien entró con Google no puede eliminar su cuenta.

## 2. Las 10 tareas

Cuando hubo emulador, se usa ese dato. «Tiempo» es lo que tardaría un principiante, en segundos.

| # | Tarea | Pasos | Toques | Tiempo | Claridad | Descubrimiento | Corrección de errores | Fuente |
|---|---|---|---|---|---|---|---|---|
| 1 | Gasto de ayer | 6 | 7 | 60 | Media | Anotar se ve bien. La fecha está escondida en «Más detalles» | La confirmación no muestra la fecha. Hay que ir a Movimientos y editar | Emulador |
| 2 | Ingreso de hace una semana | 8 | 10 | 90 | Media | Ingreso se ve bien. La fecha está escondida y es del mes anterior | Se puede editar, pero primero hay que encontrarlo en otro mes | Emulador |
| 3 | Cambiar la categoría | 7 | 7 | 75 | Baja | La pastilla de categoría no responde y «Editar» está casi dos pantallas abajo | Buena: Cancelar y atrás funcionan | Emulador |
| 4 | Crédito de 120 cuotas | 12 | 16 | 180 | Muy baja | Abre en «Me deben». «120» queda en «12». Más de 60 cuotas no se acepta | No hay salida para más de 60 cuotas. **No se completó** | Emulador (en código: 13 pasos, 14 toques, 150 s) |
| 5 | ¿Cuánta plata tengo? | 2 | 1 | 30 | Media | La cifra del Inicio se ve bien. Explicarla, no | No hay forma de entender la diferencia con Mi plata | Emulador |
| 6 | Revisar la próxima cuota | 2 | 2 | 25 | Alta para verla en Inicio | Al tocarla abre «Nadie te debe nada» | Basta tocar «Debo», si se entiende que es una pestaña | Emulador |
| 7 | Corregir un movimiento | 6 | 6 | 60 | Media | Depende de deslizar o de bajar hasta el final | Buena para cambios. Un borrado no se recupera | Emulador |
| 8 | Encontrar presupuestos | 2 | 3 | 25 | Alta | Planear › Presupuestos. Un toque se pierde buscando en Movimientos o Yo | Buena. El 1.º de mes parecen borrados | Emulador (en código: 2 toques, 8 a 15 s) |
| 9 | Comprobar que se guardó | 5 | 4 | 75 | Baja si es de otro mes | La búsqueda solo mira el mes en pantalla y no lo dice | Solo cambiando el mes a mano | Emulador (**diferencia grande:** el código estimó 10 s porque solo contó la confirmación) |
| 10 | Anotar varios seguidos | 4 | 8 | 75 | Alta si son de hoy | «Anotar otro» es un enlace debajo del botón grande | Si son de ayer, cada uno vuelve a «Hoy» (unos 2 toques más por gasto) | Emulador (en código: 3 gastos, 11 toques, 90 s) |

En el emulador, el saldo no cambió con un gasto de ayer ni con un ingreso del 26 de noviembre (ver H-M14). Las tareas 4 y 10 se midieron con la barra flotante del teclado del emulador, no con un teclado completo.

## 3. Hallazgos (unidos y ordenados por gravedad)

**Cómo leer esta lista**
- [V] = el hallazgo pasó la verificación adversarial.
- [SV] = media o baja que no se verificó.
- Ninguno quedó en **crítica**: los que llegaron así bajaron a alta porque existe una salida, aunque esté escondida.

### Alta

**H-A1. Quien entró con Google no puede eliminar su cuenta [V]**
- **Flujo:** Yo › Eliminar cuenta.
- **Qué pasa:** la hoja solo pide una contraseña. Quien se registró con Google nunca creó una. Escriba lo que escriba, sale «La contraseña no es correcta».
- **La única salida:** cerrar sesión, ir a «¿Olvidaste tu contraseña?», crear una clave con el enlace del correo, volver a entrar y entonces borrar. Ni la hoja ni el error lo dicen. Además es un riesgo ante la regla de Google Play que exige poder borrar la cuenta desde la app.
- **Evidencia:**
  - `delete_account_sheet.dart:20-21` tiene un comentario que dice que Google «aún no existe».
  - La hoja solo ofrece el campo de contraseña (`:122-131`) y `auth_repository.dart:56` envía solo `{password}`.
  - Google sí está activo: `google_section.dart:156-170`.
  - El servidor ya acepta `{googleCredential}`: `backend/src/services/account.service.js:51-60`.
  - Las cuentas creadas con Google tienen una contraseña aleatoria que nadie conoce: `auth.service.js:146-153`.
- **Principio:** Nielsen 9 (ayudar a recuperarse de errores).
- **Propuesta:** agregar en la hoja un `RindeButton` outline «Confirmar con Google» que use `googleCredentialProvider`, separado de la contraseña con «o». El perfil no guarda con qué se creó la cuenta, así que se muestran las dos opciones. Corregir también el comentario de la línea 20.
- **Esfuerzo:** mediano.

**H-A2. Palabras comunes convierten un gasto en ingreso sin avisar [V]**
- **Flujo:** Anotar.
- **Qué pasa:** con frases como «Prima del seguro de la moto», «Sueldo de la empleada», «Regalo para mi prima» o «Ingreso al parque», el tipo cambia solo a Ingreso. Al guardar, el saldo sube en vez de bajar, así que queda descuadrado por el doble del monto.
- **Agravante:** al escribir «primaria», el tipo cambia un momento al llegar a «prima» y borra la categoría que la persona ya había elegido.
- **Evidencia:**
  - La lista de palabras está en `spoken_entry.dart:42-44` y el tipo se decide en `:271`.
  - `movement_form.dart:479-487` y `:533-545`: el cambio borra la categoría, el Kakeibo y la tarjeta.
  - El botón Anotar abre sin `?tipo` (`rinde_tab_scaffold.dart:233`, `router.dart:125`), así que el cambio automático queda activo.
- **Principio:** prevención de errores; visibilidad del estado (Nielsen 1 y 5).
- **Propuesta:**
  1. En el formulario escrito, cambiar el tipo solo con verbos de entrada («me pagaron», «recibí», «me consignaron»), no con sustantivos sueltos («prima», «sueldo», «salario», «ingreso»). El dictado y WhatsApp pueden seguir como están.
  2. Cuando cambie solo, mostrar un `RindeBanner` info: «Lo marcamos como ingreso por "me pagaron".» con un `RindeTextLink` «Era un gasto», que llama a `_pickType(expense)`.
- **Esfuerzo:** pequeño.
- **Competencia:** LUKAS-REG-004 (Lukas clasificó mal sin avisar) y la propuesta LUKAS-OP-02 (marcar la duda en vez de adivinar).

**H-A3. «¿Cuántas cuotas?» guarda un plazo equivocado sin avisar (se unen 4 hallazgos) [V]**
- **Flujo:** Deudas › Nueva cuenta › En cuotas.
- **Qué pasa:**
  - El campo viene con un «4» escrito y solo acepta 2 cifras. Lo que sobra se descarta sin ninguna señal.
  - Si el cursor queda después del 4: quien escribe 12 obtiene «41», 24 queda «42» y 36 queda «43». Todos son válidos, así que se guardan sin error.
  - Quien borra y escribe 120 obtiene «12», con una cuota diez veces más alta.
  - El tope es 60 cuotas y solo se dice después de fallar.
  - Una deuda de 120 cuotas creada por la API no se puede editar en la app de main (captura `p5-t4-editar120-error.jpg`).
- **Qué ya arregla #33 (sin fusionar, espera a fintrack#251):** el campo pasa a 3 cifras y el tope a 360, así que «120» ya se puede escribir y editar. **Lo que sigue pendiente:** el «4» precargado, que con 3 cifras convierte 12 en «412» (ahora con error en vez de guardarse mal), y el recorte en silencio.
- **Evidencia:**
  - `debt_sheet.dart:85` pone la precarga del «4» y `:371` el `maxLength: 2`.
  - `rinde_text_field.dart:95` y `:100` recortan en silencio y ocultan el contador.
  - `debt_rules.dart:156` fija el tope (2 a 60).
  - Capturas `p5-t4-120b.jpg` y `p5-t4-error99.jpg`.
  - La rama `feat/cuotas-360` sube el campo a 3 cifras pero deja el «4».
  - El servidor de la rama #251 ya acepta 360. Producción y la app de main siguen en 60.
- **El mismo recorte silencioso** está en Anotar con tarjeta: `movement_form.dart:636-646` tiene `maxLength: 2` con un tope de 48 [SV].
- **Principio:** prevención de errores; retroalimentación inmediata.
- **Propuesta:**
  - Al crear, el campo empieza vacío, con hint «Ej.: 12» y helper con el rango («De 2 a 360 cuotas», o 60 según lo que decidas). Al editar se sigue precargando el valor real.
  - El tamaño del campo debe coincidir con el tope (3 cifras si es 360).
  - En la tarjeta: `maxLength` 3 y el error «Las tarjetas van de 1 a 48 cuotas. Si es un crédito, anótalo en Deudas».
- **Esfuerzo:** pequeño.
- **Competencia:** KUMA-DEB-003 (plazo como campo libre con ejemplo).

**H-A4. Un crédito que ya va por la mitad queda con todas las cuotas pasadas vencidas [V]**
- **Flujo:** Deudas, crédito en curso.
- **Qué pasa:** ejemplo: un crédito a 48 cuotas con 18 ya pagadas. La persona pone el monto original y la primera cuota en el pasado.
  - La tarjeta dice en rojo «Cuota 1 · venció hace N días».
  - Mi plata aparta todas las cuotas vencidas de golpe, así que el disponible sale con millones de menos.
  - Si intenta arreglarlo con un abono por lo ya pagado, la casilla «Anotar el gasto en Movimientos» viene marcada y crea un gasto gigante.
- **Evidencia:**
  - El formulario no pregunta cuánto se ha pagado: `debt_sheet.dart:310-337` y `:367-414`.
  - «¿Cuándo te prestaron?» empuja a escribir el monto original.
  - Los abonos cubren primero la cuota 1: `debt_schedule.dart:50-116`.
  - El servidor aparta cuotas «incluidas las atrasadas»: `origin/develop: money-plan.service.js:207-212`.
  - La tarjeta en rojo sale de `debt_card.dart:136-156` y la casilla marcada de `debt_payment_sheet.dart:52`.
- **Principio:** reconocimiento antes que memoria; prevención de errores.
- **Propuesta:**
  - Mínimo: cuando la primera cuota es anterior a hoy, mostrar la ayuda «¿Ya vas pagando? Escribe lo que te falta y la fecha de tu próxima cuota».
  - Completo: preguntar «¿Cuántas cuotas ya pagaste?» y guardarlo como abono inicial con `createTransaction: false`, usando el `writer.pay` que ya existe. La vista previa dice «Te quedan 30 cuotas».
- **Esfuerzo:** pequeño (ayuda) o mediano (pregunta).
- **Competencia:** KUMA-DEB-004 y KUMA-ONB-014 (Kuma pide lo que se debe hoy).

**H-A5. La fecha del préstamo se pone en «hoy» sola y bloquea una primera cuota pasada [V]**
- **Flujo:** Deudas, crédito en curso.
- **Qué pasa:** sale «No puede ser antes del préstamo» en el paso 2. La causa es una fecha del paso 1 que la persona nunca tocó.
- **El riesgo:** la salida más obvia es correr la primera cuota hacia el futuro, y eso deja un calendario de pagos y unos recordatorios falsos.
- **Evidencia:**
  - `debt_sheet.dart:80-82` pone la fecha en hoy, aunque el campo es opcional (`:325-337`).
  - La regla está en `debt_rules.dart:159-161`.
  - El error se muestra en el paso 2 (`debt_rules.dart:121-124`, `debt_sheet.dart:139-152`).
- **Principio:** Nielsen 9; no obligar a recordar.
- **Propuesta:** al crear, la fecha del préstamo empieza vacía (el servidor ya acepta null). Si el error sigue, que diga: «Es antes de la fecha del préstamo ({fecha}). Cámbiala en el paso 1 con Atrás.»
- **Esfuerzo:** pequeño.

**H-A6. Borrar en Movimientos el gasto de un abono deja la cuota como pagada [V]**
- **Flujo:** corregir un abono.
- **Qué pasa:** la persona borra «Abono a Bancolombia» en Movimientos. El saldo se corrige, pero la cuota sigue pagada y Mi plata no la aparta, así que el disponible queda inflado sin ningún aviso.
- **Caso peor:** si ese abono fue el que saldó la deuda, ya no se puede borrar desde Deudas.
- **Evidencia:**
  - El borrado en Movimientos es suave: `transactions.repository.js:189-196`.
  - Lo pagado suma todos los abonos sin mirar si su gasto está borrado: `debts.repository.js:33-34` y `:183`, `liquidity.service.js:147`.
  - El detalle del movimiento no menciona deudas.
  - El enlace solo funciona al revés: `debt_sheet.dart:600-605`.
  - Una deuda saldada bloquea el borrado del abono: `debts.repository.js:257-261`.
- **Principio:** consistencia; retroalimentación.
- **Propuesta:** en el detalle de un movimiento que viene de un abono, mostrar «Es un abono a {persona} · Se corrige en Deudas» con un enlace. Al borrarlo ahí, preguntar «¿Borrar también el abono?». El movimiento tiene que traer su abono. Ojo: la referencia `DEBT_PAYMENT_IDS` no se encontró, hay que buscar otra forma.
- **Esfuerzo:** mediano (toca el servidor).

**H-A7. Los presupuestos son de un solo mes: el 1.º «desaparecen» [V]**
- **Flujo:** Presupuestos y Mi plata.
- **Qué pasa:** el 1.º de enero aparece «No tienes presupuestos». La persona cree que se borraron y tiene que crearlos otra vez uno por uno.
- **Agravante:** las alertas del 80 % y del 100 % también dejan de llegar sin aviso.
- **Evidencia:**
  - La pantalla abre en el mes actual: `budgets_screen.dart:39`, con el vacío en `:140-148`.
  - El servidor filtra por mes: `budgets.repository.js:49-55`. No hay copia ni trabajo programado.
  - Mi plata dice «Aún no tienes presupuestos» sin nombrar el mes: `top_budgets.dart:76`.
  - Las alertas también buscan por mes: `findBudgetForCategory`.
- **Principio:** reconocimiento antes que memoria.
- **Propuesta:** en el vacío, si el mes anterior tenía presupuestos: «En diciembre tenías 3 presupuestos» y un `RindeButton` «Usar los mismos de diciembre», que llama a `writer.create` por cada uno (el error 409 evita duplicados). Mostrar lo mismo en Mi plata.
- **Esfuerzo:** mediano.
- **Competencia:** Lukas y MonAi tienen presupuestos recurrentes (`03_lukas/investigacion_publica.md:28`, `04_monai/investigacion_publica.md:20`). Están documentados, pero sin ID de captura.

### Media

**H-M1. Corregir un movimiento está lejos de donde se ve el error (se unen 5 hallazgos) [V + SV]**
- **Qué pasa:**
  - En el detalle, la pastilla morada de categoría parece un botón pero no hace nada (`movement_detail_screen.dart:326-356`, captura `p5-t3-tap-chip.jpg`).
  - «Editar gasto» queda unos 1.000 dp abajo, después de la reflexión y los soportes (`:400-406`, captura `p5-t3-detalle-abajo.jpg`).
  - La categoría sale dos veces (`:313`) [SV].
  - La confirmación «Gasto guardado» no tiene «Cambiar» (`saved_view.dart:107-111`, `:225-239`). El aviso de soportes manda «al detalle» sin enlace (`attachments_panel.dart:414`).
  - La pista de deslizar está al final de la lista (`movements_screen.dart:341-349`) [SV].
- **Principio:** affordance; visibilidad; Nielsen 3.
- **Propuesta:**
  - Subir «Editar» y «Eliminar» justo después de la tarjeta de datos (antes de `:393`).
  - Volver tocable la pastilla: `InkWell` + `Semantics(button)` + lápiz, con `onTap: onEdit` y altura de 48 dp.
  - En `SavedView`, un `RindeTextLink` «Cambiar», solo si `!saved.pending`, que reemplace la pantalla por la de edición.
  - Mover la pista de deslizar arriba de la lista.
- **Esfuerzo:** pequeño.
- **Competencia:** PARKER-CAT-005 y PARKER-CAT-006 (recategorizar con un toque y Deshacer).

**H-M2. Borrar un movimiento no confirma qué se borró ni se puede deshacer [V + SV]**
- **Qué pasa:**
  - Con conexión, la fila simplemente desaparece (`movements_screen.dart:452-462`). Desde el detalle no hay ningún aviso (`movement_detail_screen.dart:55-62`).
  - La hoja de confirmar dice «Se quita de tus totales» y no dice que es definitivo ni que borra los soportes (`:591-594`) [SV].
- **Principio:** Nielsen 1, 3 y 5.
- **Propuesta:**
  - Un `RindeBanner` success «Eliminado: {descripción} · {monto}», con el mismo patrón de `category_grid.dart:118-123`. El detalle hace `pop(true)` para que la lista lo muestre.
  - En la hoja: «… · {día}. Se borra para siempre, con sus N soportes.»
  - Un «Deshacer» real queda para después (ver la sección 5).
- **Esfuerzo:** pequeño.

**H-M3. Deudas abre en el lado equivocado y «¿Quién debe?» confunde (se unen 5 hallazgos) [V + SV]**
- **Qué pasa:**
  - Todas las entradas abren en «Me deben»: Inicio «Cuota a X» (`next_payments.dart:59`), el aviso, Pagos fijos (`payments_screen.dart:302`), el Calendario (`calendar_screen.dart:544`) y Planear. Con ese lado vacío sale «Nadie te debe nada» (captura `p5-t6-tap-cuota.jpg`).
  - La hoja nueva hereda ese lado (`debts_screen.dart:46`, `:80`).
  - Al editar no se puede cambiar el lado: hay que borrar y crear otra vez.
  - Mitigan: el selector muestra «Debo · 1» en rojo y la etiqueta del nombre cambia según el lado.
- **Propuesta:**
  - Pasar el lado por la ruta (`?lado=debo`) desde los enlaces de cuotas.
  - Sin parámetro, abrir en el lado que tiene pendientes.
  - Texto: «¿Tú debes o te deben?» con «Yo debo» / «Me deben».
  - Amplía lo ya anotado de «Ir a Deudas»: se arregla con el mismo cambio.
- **Esfuerzo:** pequeño.

**H-M4. «¿Cuánto?» no dice si es lo prestado o el total con intereses [V + SV]**
- **Qué pasa:** ejemplo: le prestaron $15.000.000 y paga 48 cuotas de $450.000 ($21.600.000 en total). Si escribe 15.000.000, Rinde calcula cuotas de $312.500. Mi plata aparta de menos y la deuda aparece saldada antes de tiempo.
- **Evidencia:** `debt_sheet.dart:310-323`; la cuota se calcula en `debt_schedule.dart:37` (total ÷ cuotas).
- **Propuesta:**
  - Con «Debo», helper «Lo que vas a pagar en total. Si es un crédito, con intereses».
  - En el paso 2, la opción «Sé cuánto pago por cuota», que llena el total con cuota × número de cuotas.
- **Esfuerzo:** pequeño o mediano.
- **Competencia:** KUMA-DEB-003 («Calcular la cuota por mí»). Según el mapa del estudio, ese texto sale de la lectura de pantalla y no se alcanza a ver en la captura.

**H-M5. «Ya pagué todo» salda la deuda entera y no se puede deshacer [V]**
- **Qué pasa:** se puede leer como «ya pagué la cuota de este mes». Una deuda saldada no se puede reabrir, y la casilla marcada crea un gasto por todo lo que faltaba.
- **Evidencia:** `debt_card.dart:168-178`, `settle_sheet.dart:40` y `:76-124`, `debts.repository.js:259`. Atenúa: la hoja muestra el monto completo.
- **Propuesta:**
  - Con cuotas, el texto «Ya pagué toda la deuda».
  - En la hoja: «Te quedan {n} cuotas por {monto}. Esto cierra la deuda y no se puede deshacer.»
  - Un «Cancelar» con `RindeButtonRow`.
- **Esfuerzo:** pequeño.

**H-M6. Dos cifras con cuatro nombres para «cuánta plata tengo» [V + SV]**
- **Qué pasa:**
  - El Inicio dice «Libre para gastar» (lo libre, `hero_card.dart:94-98`).
  - Mi plata dice «Lo que te queda» en verde (el saldo completo, `money_left_card.dart:41`, `:68-75`).
  - Próximos días dice «Tienes hoy» (`liquidity_screen.dart:215`).
  - El paso 1 del tutorial dice «Esto es lo que te queda» (`tour_steps.dart:24`).
  - La píldora «¿De dónde sale?» no hace nada propio (`hero_card.dart:135-148`).
  - En el emulador: Inicio $500.000, Mi plata $1.500.000 (capturas `p5-t0-inicio.jpg` y `p5-t5-dedondesale.jpg`).
  - El documento del equipo ya pide «un solo cálculo» (`propuesta_trabajo_v1.md`, fila B03).
- **Propuesta:**
  1. Rótulo de Mi plata: «Tienes hoy · {mes}». Es un texto.
  2. Debajo, tres filas `MoneyText`: Tienes / Apartado para pagos / Libre para gastar.
  3. Paso 1 del tutorial: «Esto es lo que puedes gastar».
- **Esfuerzo:** mediano.
- **Competencia:** LUKAS-HOME-002 y LUKAS-IA-002 (desglose tienes / cuesta / te queda).

**H-M7. Mi plata dice «Alcanza todo el mes» en verde mientras el Inicio dice «Te faltan» [V]**
- **Qué pasa:** el ritmo de Mi plata se calcula sobre el saldo completo, sin restar los pagos (`money_view.dart:77-94`, `runway.dart:37-52`). Atenúa: el aviso de pago pendiente está debajo.
- **Propuesta:** si el tono del plan es «short» o «negative», Mi plata usa `HeroSkin.negative` y el mismo texto del Inicio, y oculta la línea «Alcanza…». Cuidado con contar dos veces en `firstUncovered`. El verde lo pidió David el 28-nov; solo cambia en este caso.
- **Esfuerzo:** pequeño.

**H-M8. Registrarse por correo obliga a salir a la web y escribir otra vez la contraseña [V]**
- **Evidencia:** `register_screen.dart:35-36` y `:149-156`; la web abre sesión sola (`VerifyEmail.jsx:41-42`).
- **Propuesta:** guardar la contraseña solo en el State de la pantalla. «Ya lo confirmé, entrar» llama directo a `signIn`. Si responde `emailNotVerified`: «Todavía no vemos la confirmación».
- **Esfuerzo:** mediano.

**H-M9. «Tu saldo ahora» no cambia con un movimiento anterior al día del saldo [V]**
- **Qué pasa:** en el emulador, un gasto de ayer y un ingreso del 26-nov dejaron el saldo en $1.500.000 (capturas `p5-t1-guardado2.jpg` y `p5-t2-guardado.jpg`). El servidor lo hace a propósito (`money-profile.repository.js:69-91`), pero `saved_view.dart:107` no lo explica. Riesgo: que la persona lo anote dos veces.
- **Propuesta:** si la fecha es anterior al día del saldo (`balanceAt`, en la zona horaria del usuario), mostrar «Tu saldo no cambia: este movimiento es de antes del {día}, cuando nos dijiste cuánto tenías». Cubrir también el gasto con tarjeta.
- **Esfuerzo:** pequeño.

**H-M10. La búsqueda solo mira el mes en pantalla y no lo dice [V]**
- **Evidencia:** `movements_screen.dart:88-97` y `:302-307`; capturas `p5-t9-buscar.jpg` y `p5-t9-noviembre.jpg`.
- **Propuesta:** «Ningún movimiento coincide en {mes}» y un `RindeButton` soft «Buscar en todo el año». Ojo: «año» es el año calendario.
- **Esfuerzo:** pequeño.

**H-M11. Atrás y cerrar borran lo escrito sin preguntar (se unen 5 hallazgos) [V + SV]**
- **Qué pasa:**
  - Deudas: el atrás del sistema y la X cierran la hoja en el paso 2, mientras el botón «Atrás» de la hoja vuelve al paso 1 (`debt_sheet.dart:465-466`).
  - Todas las hojas se cierran al tocar el fondo (`rinde_sheet.dart:18-28`).
  - Anotar y Editar salen sin preguntar (`pushed_frame.dart:56-75`; `movement_form.dart:868-875`).
  - Hoy no existe un diálogo de «¿Salir sin guardar?».
- **Propuesta:**
  - Ya: en Deudas, `canPop: !_saving && _step == 0`; en el paso 2, el atrás vuelve al paso 1.
  - Transversal (paquete 3): un parámetro `dirty` en `RindeSheetFrame` y `PushedFrame` que pregunte «¿Salir sin guardar?» con «Seguir editando» / «Salir». En la edición se puede usar `editedInput(...) != null`.
- **Esfuerzo:** pequeño (Deudas) o mediano (transversal).

**H-M12. Pagos fijos: «Ya lo pagué» crea un gasto sin decirlo [V]**
- **Evidencia:** `paid_button.dart:78-92`, `money_writer.dart:290-306`, `payments_screen.dart:513-530`. La fecha de hoy es una decisión tomada, no un error.
- **Propuesta:** «Anotamos el gasto Arriendo, $900.000, hoy» con «Ver» y «Deshacer», usando la confirmación del Punto 9.
- **Esfuerzo:** mediano.

**H-M13. Tarjetas: «Actualizar saldo» parece una conexión automática con el banco [V]**
- **Qué pasa:** tiene tres nombres distintos, el campo empieza vacío y puede crear un gasto «Cargos del banco» grande. Ese gasto no baja Mi plata, pero sube la deuda de la tarjeta.
- **Evidencia:** `card_detail_screen.dart:264-268`, `bank_sync_sheet.dart:56`, `:174-262`, `card_rules.dart:122-126`.
- **Propuesta:**
  - Un solo nombre: «Corregir con mi banco».
  - Primera línea: «Abre la app de tu banco y copia aquí el cupo disponible».
  - Debajo: «Hoy Rinde cree que tienes X».
  - La vista previa como `RindeBanner` de aviso, y `RindeButtonRow` con Cancelar.
- **Esfuerzo:** pequeño.

**H-M14. Por confirmar: «Descartar» borra al instante, pegado a «Confirmar» [V]**
- **Evidencia:** `to_confirm_screen.dart:72-88`, `:254-275`, `:326`. No hay ruta para restaurar.
- **Propuesta:** `ConfirmInline` en «Descartar» (ya se usa para borrar tarjetas) y dejar «Descartar» como botón ghost.
- **Esfuerzo:** pequeño.
- **Competencia:** PARKER-CAT-005 y PARKER-CAT-006.

**H-M15. Otras medias sin verificar [SV], agrupadas por zona**

*Anotar*
- El ✓ del teclado en la descripción guarda de una vez (`movement_form.dart:787-788`). Propuesta: que solo cierre el teclado.
- «Hace una semana» y «la semana pasada» no se entienden (`spoken_entry.dart:124-172`). Propuesta: agregar esos patrones.
- Los soportes se pierden si la subida falla (`record_screen.dart:101-106`). Propuesta: «Reintentar subir».
- «Pagado con» también está escondido (`movement_form.dart:826-828`). Se arregla con el Punto 7. Competencia: FINAI-REG-003 y PARKER-REG-002.
- En la edición, los soportes se borran al instante (`movement_form.dart:848-849`). Propuesta: una nota.

*Categorías*
- Cada categoría nueva arranca con el ícono de huella y color naranja (`account_repository.dart:66-67`). Propuesta: usar `sparkles` por defecto. Competencia: FINAI-CAT-002, PARKER-CAT-001 y PARKER-CAT-004.
- El teclado tapa «Crear» (`categories_sheet.dart:369-391`). Propuesta: subir el botón debajo del nombre.

*Bienvenida y tutorial*
- «Continuar con Google» queda al final del registro (`register_screen.dart:319-320`). Propuesta: subirlo. Competencia: KUMA-ONB-015 y PARKER-ONB-011.
- «Correo o contraseña incorrectos.» no dice qué hacer (`login_screen.dart:85-91`). Propuesta: acción «Recuperar contraseña» y mención de Google.
- La bienvenida encadena 9 pantallas y luego un tutorial de 8 pasos (`tour_steps.dart:20-81`). Propuesta: dejar 3 pasos. Competencia: LUKAS-ONB-004 a LUKAS-ONB-009 y LUKAS-ONB-011.
- Tocar cualquier parte cierra el tutorial para siempre (`coach_tour.dart:376-381`).
- El paso 1 describe una cifra, una línea y una moneda que no existen sin saldo o con plan (`tour_steps.dart:21-28`).
- «Omitir» borra lo que ya se escribió en el paso (`onboarding_controller.dart:332-347`).

*Navegación y avisos*
- «Pagos fijos» y «Deudas» se pisan. Un crédito puede quedar en los dos y contarse doble, porque el detector solo busca la palabra «cuota» (`plan_screen.dart:46-57`, `debt_rules.dart:236-245`). Propuesta: subtítulos «Créditos, cuotas y préstamos» / «Arriendo, servicios y suscripciones».
- El aviso de sincronización usa jerga («sincronizar», «conflicto… a tu favor») (`sync_banner.dart:82-137`).

*Deudas*
- Corregir un abono está escondido en el lápiz y el abono no se edita (`debt_card.dart:159-166`).

*Por confirmar*
- «Ver movimientos» lleva a Mi plata (`to_confirm_screen.dart:146`). Es un cambio de una línea.
- La pantalla es solo para Apple Pay, pero se ve en Android (`plan_screen.dart:73`).

*Tarjetas*
- 13 dibujos de tarjeta antes del primer campo (`card_sheet.dart:206-233`). Competencia: PARKER-REG-001.
- «Cupo disponible hoy» es obligatorio (`card_rules.dart:200-214`). Competencia: FINAI-REG-003.
- Pagar la tarjeta tiene tres nombres y no dice que baja Mi plata (`pay_card_sheet.dart:147`, `:186`).
- Las compras del historial no se pueden tocar (`card_history.dart:116-172`).
- «Próximo pago en 5 días» no dice cuánto pagar (`card_rules.dart:59-84`).

*Pagos fijos*
- Seis frecuencias ambiguas y el bloque de avisos abierto de entrada (`commitment_rules.dart:124-125`, `commitment_sheet.dart:411-415`). Competencia: KUMA-NOT-003 y KUMA-NOT-004.
- Las filas no se tocan y el lápiz mide 44 dp (`payments_screen.dart:463-470`).

*Calendario*
- La leyenda explica 3 colores y se usan 5 (`calendar_screen.dart:339-345`, `:461-465`).
- Las cifras del día van en 10 px y encogen con la letra grande (`:431-441`).
- Tocar un pago abre la lista general (`:538-547`).

*Inicio, Mi plata, Presupuestos y Metas*
- Mi plata no se nombra en el Inicio (`hero_card.dart:111-114`).
- Ocultar montos queda guardado y en Mi plata no hay cómo volver a mostrarlos (`home_money.dart:23-28`).
- «Pagos fijos del mes» no incluye las cuotas de deudas (`month_commitments.dart:64`).
- El error «Elige una categoría» queda fuera de la vista (`budget_sheet.dart:89-95`).
- Editar una meta solo se puede desde «…» (`vaca_detail_screen.dart:369-374`).

### Baja (todas [SV] salvo la primera)

| Título | Evidencia | Propuesta |
|---|---|---|
| Deuda de más de 60 cuotas no se puede editar en la app de main [V] | `debt_rules.dart:156`; `p5-t4-editar120-error.jpg` | Lo arregla #33 al fusionarse |
| Yo: «Guardar país» cierra sin decir nada | `region_sheets.dart:44` | «Listo: ahora usas {moneda}» (Punto 9) |
| Pagos fijos y Próximos días abren sin la barra de pestañas | `rinde_tab_scaffold.dart:27-39` | Agregarlos a `_subScreenTabs` |
| La bienvenida manda a «Cuenta», pero la pestaña se llama «Yo» | `country_step.dart:90` | «Yo › País e Idioma» |
| El nombre es obligatorio al registrarse | `register_screen.dart:233-246` | Opcional. Competencia: KUMA-ONB-015 |
| El error de registro queda fuera de la vista | `register_screen.dart:100` | Llevar el foco al primer campo con error |
| «Movimientos» se ve más pequeño en la barra con letra al 130 % | `rinde_tab_scaffold.dart:262-274`; emulador | Ancho fijo para la celda de Anotar |
| La bienvenida no dice «Paso n de m» | `onboarding_shell.dart:289-297` | Mostrar `labels.stepOf`. Competencia: KUMA-ONB-004 |
| Exportar aparece con dos nombres | `account_screen.dart:156-160`, `plan_screen.dart:74` | Un solo nombre |
| La pantalla de error habla de «página» | `error_screens.dart:35` | «Esta pantalla ya no existe» |
| El dictado tiene contraste de unos 2,2:1 | `voice_sheet.dart:293-296` | `p.inkMuted` |
| La IA aparece con 5 textos distintos | `movement_form.dart:1082` y otros | Uno solo |
| Las categorías de Anotar van sin ícono | `movement_form.dart:1087-1088` | `CategoryIcon` como leading |
| Borrar se confirma de 3 formas | Varias | Unificar las palabras |
| Errores al crear categoría desde Anotar | `categories.service.js:17-20` | «Usar {nombre}». Competencia: FINAI-CAT-016 y FINAI-OP-03 |
| Renombrar una categoría solo se puede desde Yo | `account_screen.dart:152-155` | Enlace desde el filtro |
| Se ve la clave interna «c_…» de una categoría borrada | `movement_form.dart:1086` | «Categoría eliminada» |
| La próxima cuota se ve pequeña junto al total | `debt_card.dart:116-157` | «Pagar cuota {n}» |
| El teclado tapa «Siguiente» en Deudas | `debt_sheet.dart:298-348` | `textInputAction` |
| Aviso de duplicado sin enlace | `to_confirm_screen.dart:300-318` | «Ver el parecido» |
| «Pagos fijos» se titula «Pagos del mes» | `payments_screen.dart:115` | Un solo título |
| Calendario: «Míos», «Sin registro» y flechas de 44 dp | `calendar_screen.dart:104-209`, `:563` | 48 dp y textos claros |
| Hojas que cierran con botones distintos | `pay_card_sheet.dart:185`, `bank_sync_sheet.dart:257` | `RindeButtonRow` |
| Textos que todavía mandan a «Mi plata» para los pagos fijos | `vacas_screens.dart:304`, `liquidity_screen.dart:78`, `:323` | «Ir a Pagos fijos» |
| El tutorial dice «al 90 % se pone rojo» | `tour_steps.dart:48-52` | «Al 80 % amarillo, si te pasas rojo» |
| Presupuesto violeta en Mi plata y verde en la lista | `top_budgets.dart:386-390` | `budgetColor` |
| Flechas de mes de Presupuestos de 44 dp | `budgets_screen.dart:80-85` | `RindeSize.tapTarget` |
| El aviso de tope abre la lista, no ese presupuesto | `home_notice_card.dart:69` | `Routes.budget(...)` |
| La meta sin nombre dice «vaca» | `vaca_sheet.dart:110` | Texto propio para metas |
| «Nueva meta» queda al final de la lista | `vacas_screens.dart:249-255` | Subirla |
| La ayuda de voz de un ingreso pone de ejemplo un gasto | `movement_form.dart:778` | «me pagaron 300 mil» |
| «¿Quién debe?» no cuadra con las respuestas; el título dice «Nueva cuenta» | `p5-t4-agregar.jpg` | «Nueva deuda» |
| Movimientos se titula «¿En qué se te fue?» | `movements_screen.dart:548` | «Movimientos» |
| Anotar y Editar usan etiquetas distintas | `movement_form.dart:697`, `:781` | Las mismas en los dos modos |

## 4. Se identifica aquí, pero se resuelve en los Puntos 7, 8 y 9

- **Punto 7 (fecha):**
  - La fecha está escondida en «Más detalles» [V].
  - «Anotar otro» vuelve a «Hoy» cada vez.
  - La fecha leída del texto se queda aunque se borre la palabra.
  - El Calendario no deja anotar en un día.
  - «Pagado con» conviene reacomodarlo junto con la fecha.
  - Sugerencia: anunciar «ayer» en la ayuda del campo.
- **Punto 8 (Kakeibo y reflexión):**
  - Kakeibo dentro del formulario.
  - «¿Cómo te sentiste?» después de cada gasto.
  - Emoción y Kakeibo solo se corrigen en el detalle.
  - La tarjeta del saldo llega tarde y empuja las caras; «Ahora no» mide 44 dp.
  - Dato para decidir: preguntar una vez por sesión.
- **Punto 9 (confirmaciones, con «Gasto guardado» como referencia):**
  - La confirmación no dice la fecha ni avisa «Sin clasificar» [V].
  - «Cambios guardados.» es distinto y no dice qué cambió.
  - Deudas, pagos fijos, tarjetas, presupuestos y metas no confirman.
  - Yo › país no confirma.
  - Usar `relativeDay` (`movement_dates.dart:54`) para la fecha.

## 5. Propuesta para el Punto 5

**Paquete 1. Que la plata no quede mal en silencio (pequeño, el mayor impacto)**
1. Cuotas (H-A3): campo vacío con helper, tamaño según el tope y el mismo arreglo en tarjeta.
2. Fecha del préstamo vacía al crear y mensaje que diga dónde corregirla (H-A5).
3. Ayuda para créditos en curso (H-A4, versión mínima) y helper de «¿Cuánto?» (H-M4).
4. Deudas abre en el lado correcto con `?lado=debo` (H-M3).
5. Palabras ambiguas no cambian el tipo, más el banner «Era un gasto» (H-A2).
6. «Ya pagué toda la deuda» con aviso y Cancelar (H-M5).
7. Mi plata: rótulo «Tienes hoy» y tono rojo cuando faltan (H-M6 punto 1 y H-M7).

**Paquete 2. Encontrar y corregir (pequeño a mediano)**
1. «Editar» arriba en el detalle y pastilla de categoría tocable (H-M1).
2. «Cambiar» en la confirmación (H-M1).
3. Aviso «Eliminado: …» y hoja de borrar más clara (H-M2).
4. La búsqueda dice el mes y ofrece buscar en el año (H-M10).
5. «Tu saldo no cambia…» (H-M9).
6. Atrás en la hoja de Deudas vuelve al paso 1 (H-M11).
7. Eliminar la cuenta con Google (H-A1).
8. «Ver movimientos» al destino correcto y `ConfirmInline` en «Descartar» (H-M14).

**Paquete 3. Mediano, con algo de servidor o de decisión**
1. «Usar los presupuestos de {mes}» (H-A7).
2. Enlace entre abono y movimiento (H-A6).
3. «¿Cuántas cuotas ya pagaste?» como abono inicial (H-A4 completo).
4. Desglose Tienes / Apartado / Libre en Mi plata (H-M6).
5. «¿Salir sin guardar?» transversal en `RindeSheetFrame` y `PushedFrame` (H-M11).
6. Recortar el tutorial a 3 pasos.

**Lo que NO haría ahora**
- **«Deshacer» real con borrado retrasado o con ruta de restaurar, y «Reabrir» deudas saldadas.** Tocan el servidor. Con el aviso y la confirmación previa se cubre lo urgente.
- **Buscar en todos los meses.** Hay que cambiar la consulta y el servidor; el botón «Buscar en el año» basta por ahora.
- **Rediseñar la hoja de tarjeta (13 dibujos) y poner íconos a las categorías de Anotar.** Son cambios más grandes de pantalla; mejor con calma.
- **Lo que es de los Puntos 7, 8 y 9.** Hacerlo aquí duplicaría trabajo.
- **Todo lo [SV] de prioridad baja.** Pulido; primero hay que verificarlo.

## 6. Decisiones para David

1. **Tope de cuotas:** ya decidiste 360 (fintrack#251 y rinde-mobile#33, pendientes de fusionar). Aquí solo falta **quitar el «4» precargado**: lo recomiendo en el paquete 1.
2. **Cifra principal de Mi plata: ¿saldo o libre para gastar?** **Recomiendo** dejar el saldo, renombrarlo «Tienes hoy» y mostrar debajo cuánto está apartado y cuánto queda libre. El verde se mantiene salvo cuando faltan.
3. **Créditos en curso: ¿solo un texto de ayuda o preguntar «¿Cuántas cuotas ya pagaste?»?** **Recomiendo** el texto ya (paquete 1) y la pregunta en el paquete 3. Es el caso principal del público de la v1.
4. **Presupuestos de un mes a otro: ¿botón «Usar los mismos» o copia automática?** **Recomiendo el botón.** No toca el servidor y la persona decide.
5. **Tutorial: ¿recortarlo a 3 pasos?** **Recomiendo que sí** (saldo, Anotar, Planear). El resto se explica la primera vez que se abre cada pantalla.

## 7. Límites

- **Es una simulación hecha por IA, no una prueba con personas.** Se recorrió el código paso a paso pensando como un principiante y se usó un emulador de Android (con la app de main) contra un servidor local con una cuenta de prueba. No se tocaron QA ni producción. Los tiempos son estimaciones.
- **Lo que no se cubrió:** iOS, el teclado completo (el emulador mostraba solo una barra flotante), un lector de pantalla real, el Galaxy A21s físico ni la versión web.
- **Las medidas en dp** (por ejemplo, dónde queda «Editar» o el ancho de las celdas) son cálculos hechos leyendo el código.
- **Los hallazgos [SV]** (medias y bajas) no pasaron la verificación adversarial: hay que confirmarlos antes de cambiarlos.
- **La tarea 4 se midió con la app de main, que todavía no tiene #33.** Por eso «120» quedaba en «12» y el tope era 60; con #33 esa parte cambia.
- **Algunos ejemplos se corrigieron en la verificación.** «120 cuotas» no se puede escribir en main, así que en H-A4 se usó el ejemplo de 48 cuotas. Algunas rutas también se corrigieron (`top_budgets.dart:76`, `lib/features/home/presentation/tour/tour_steps.dart`).
- **Sobre la competencia:** todos los IDs citados existen en `rinde-competitive-intelligence` (comprobado con grep), pero no se abrieron las capturas para confirmar las citas textuales.
