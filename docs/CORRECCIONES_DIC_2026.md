# Correcciones funcionales y UI/UX (diciembre 2026)

Plan de 9 puntos que pasó David el 3-dic-2026. Se trabaja un punto a la vez y cada uno espera su aprobación.

| # | Punto | Estado | Nota |
|---|-------|--------|------|
| 1 | Frecuencias de pago (semanal, quincenal, mensual, única) | Completado | fintrack#250 en develop (QA, parche 041) y rinde-mobile#32 en main; prueba en el celular al final |
| 2 | Cuotas con más de dos cifras | Completado | Va junto con el 3: fintrack#251 en develop (QA, parche 042) y rinde-mobile#33 en main; prueba en el celular al final |
| 3 | Máximo de 60 cuotas | Completado | Tope 2–360 y cuotas sin centavos en COP; mismo PR que el 2 |
| 4 | Herramientas centralizadas en Planear | Completado | rinde-mobile#34 en main; prueba en el celular al final |
| 5 | Auditoría de usabilidad | Completado | Paquetes 1 y 2 en main (rinde-mobile#35); el paquete 3 queda para después |
| 6 | Términos y privacidad | Pendiente de aprobación | Propuesta (tabla y borradores) en fintrack `docs/legal-propuesta-dic-2026/`; no se modificó ningún documento. Los arreglos de la app que sugiere quedaron fuera por decisión de David |
| 7 | Formulario: fecha visible y sin Kakeibo | Completado | rinde-mobile#36 en main; prueba en el celular al final |
| 8 | Kakeibo y reflexión después de guardar | Completado | rinde-mobile#37 en main; prueba en el celular al final |
| 9 | Sistema de confirmaciones | Hecho | F1 a F5 en main (rinde-mobile#38, #39, #40, #41, #42) |

Estados posibles: Pendiente · En análisis · En implementación · En validación · Pendiente de aprobación · Completado · Bloqueado.

## Punto 1: diagnóstico (3-dic)

**Cómo funciona hoy**
- Un pago fijo es «día del mes (1-31)», con frecuencia mensual o anual.
  - Tabla `compromisos`: `frecuencia VARCHAR(8)`, con un CHECK que solo permite mensual o anual.
- Bienvenida: el servidor guarda solo el nombre, el monto y el día (`saveWelcome`), así que todo queda mensual.
- Se da por pagado con cualquier gasto del mes que lleve el nombre del pago (`isPaymentOf`). No sirve con varios pagos en el mismo mes.
- Las deudas ya manejan cuotas semanales, quincenales (cada 15 días corridos) y mensuales, y también pago único («De una vez»). Lo hacen en `debt-schedule.js` y en `debt_schedule.dart`.
- Ningún dato une un pago fijo «Cuota» con una deuda:
  - el calendario y la liquidez restan las dos cosas;
  - «Mi plata» (disponible, días de cobertura y presupuesto diario) no resta las deudas.

**Decisiones (David, 3-dic):** las dos quincenas con nombre claro; preguntar por la «Cuota» al crear la deuda; Mi plata resta las cuotas de deudas; migración aprobada, primero en QA.

**Implementado (3-dic, ramas `feat/pagos-frecuencias` en fintrack y rinde, sin commit):**
- Pagos fijos: Cada mes, Dos veces al mes (15 y 30), Cada 15 días, Cada semana, Una vez al año, Una sola vez.
- Parche `041_compromisos_frecuencias`, no destructivo: columnas `fecha_inicio` y `dia_mes_2`, y `frecuencia VARCHAR(12)`.
- Pagado por cobro, no por mes. Calendario, liquidez, avisos y Mi plata usan una sola función de cobros.
- Mi plata resta las cuotas de deudas (`pendingDebts`); el abono no cuenta como gasto del día.
- Al crear una deuda en cuotas, la casilla quita la «Cuota» de Pagos fijos (`replacesCommitmentId`).
- En deudas, «Cada quincena» pasa a llamarse «Cada 15 días».
- «Pagos del mes» nombra las cuotas de Cuentas bajo los totales, para que cuadre con lo apartado en el Inicio.

**Pruebas:** servidor 766/766 y app 1957/1957, en una base local desechable; recorrido completo en el emulador contra el servidor local.

**Riesgo operativo:** después de desplegar el 041 no se puede volver a una versión anterior con «Rollback» de Render: la 030 vieja vuelve a poner el CHECK de solo mensual/anual. Si algo falla, se revierte con un commit nuevo.

## Puntos 2 y 3: diagnóstico (3-dic)

- El campo «¿Cuántas cuotas?» tenía `maxLength: 2` (`debt_sheet.dart`), así que no cabía un crédito a 120 cuotas.
- El tope de 2 a 60 estaba en 4 sitios:
  - la app (`debt_rules.dart`: error y vista previa);
  - la demo (`demo_debts_repository.dart`);
  - el validador del servidor (`debts.validator.js`);
  - el CHECK `cuentas_personales_cuotas_check`, que el 034 volvía a poner en cada arranque.
- Van juntos: abrir el campo a 3 cifras sin subir el tope solo cambia el mensaje de error.
- Al repartir una deuda, las cuotas se truncaban a centavos también en pesos («$ 6.666.666,66»).

**Decisiones (David, 3-dic):**
- Tope de 360 cuotas: un crédito de vivienda a 30 años, mensual.
- Cuotas en pesos enteros solo en monedas sin centavos (COP y las de 0 decimales en ISO: CLP, PYG, JPY, KRW, VND, XAF). USD, EUR y las demás siguen con centavos.

**Implementado (fintrack#251 en develop y rinde-mobile#33 en main, fusionadas el 3-dic):**
- Campo de 3 cifras; error «De 2 a 360 cuotas» en la app, la demo y el servidor.
- Parche `042_cuotas_hasta_360` (no destructivo): rehace el CHECK con 2–360. El 034 ya no repone el CHECK viejo.
- El servidor manda `currency` con cada deuda (la moneda del usuario).
- `schedule()` reparte en unidades enteras en esas monedas, y la última cuota absorbe la diferencia. Es la misma regla en `debt-schedule.js` y en `debt_schedule.dart`, que es la vista previa.
- La PWA no se toca: sigue con su propio tope de 60 al crear o editar desde la web.
- Revisión independiente (3 lentes, cada hallazgo verificado): se arreglaron tres cosas.
  - Si el monto no alcanza para un peso por cuota (300 pesos en 360), se reparte con centavos, para que ninguna cuota quede en 0.
  - La demo guarda la moneda.
  - Un comentario viejo («De 2 a 60») quedó corregido.

**Pruebas:** servidor 769/769, con una base nueva desde db/init: 46 tablas, 15 categorías y CHECK de 2 a 360. App 1958/1958, y `flutter analyze` sin problemas.

**Validación:** emulador contra el servidor local.
- En la base que ya existía se aplicó el 042 y la deuda anterior (BancoMoto) siguió intacta.
- El campo acepta «120» y corta la cuarta cifra.
- La vista previa dice «120 cuotas de $ 166.666 · la última el 20 nov 2036».
- Al guardar sale «0 de 120 cuotas · Cuota 1: $ 166.666».

**Riesgos:**
- Las deudas en COP que ya existen recalculan sus cuotas sin centavos: 6.666.666 en vez de 6.666.666,66. No se pierde nada: el monto y los abonos no cambian, solo el reparto.
- Igual que con el 041, después del 042 no se puede usar el «Rollback» de Render: el 034 viejo volvería a poner el tope de 60. Se revierte con un commit nuevo.
## Punto 4: herramientas centralizadas en Planear (3-dic)

**Diagnóstico**
- «Más de tu plata» vivía en Mi plata (se abre desde la tarjeta del Inicio): 9 accesos, 5 repetidos con Planear.
- Consejos solo se podía abrir desde ahí (y desde Renta). Próximos días, desde ahí y desde el Calendario.
- «Cuentas» y «Deudas» son el mismo módulo: la misma ruta `/app/cuentas` y la misma pantalla.
- El fondo de emergencia se crea dentro de Metas; no es un módulo aparte.
- Competencia: agrupar por intención como Parker y Lukas (PARKER-SET-002, LUKAS-SET-002); evitar el menú «Más» con demasiadas puertas de Kuma (KUMA-NAV-001).

**Decisiones (David, 3-dic):** 3 grupos con lo último en lista; el módulo se llama «Deudas»; Renta y DIAN en «Más herramientas».

**Implementado (rinde-mobile#34, fusionada en main el 3-dic):**
- Planear: «Lo que pagas» (Pagos fijos, Deudas, Tarjetas, Calendario) y «Lo que quieres lograr» (Presupuestos, Metas, Próximos días) en tarjetas; «Más herramientas» (Por confirmar, Consejos, Exportar, Renta y DIAN) en lista.
- Mi plata sin la cuadrícula: queda el estado de la plata, los presupuestos, los pagos del mes y los ingresos.
- «Cuentas» pasa a «Deudas» en el título, el selector y los avisos («Ir a Deudas»). Los textos de cada registro («Nueva cuenta», «Guardar cuenta») se revisan en el Punto 5.
- Las filas de lista se sacaron de Cuenta a un componente compartido (`RindeRowGroup`, `RindeLinkRow`); no hay dos versiones.
- Renta y DIAN cuenta como pestaña Planear. Consejos y Próximos días, abiertos por enlace directo, vuelven a Planear con atrás.
- No se borró ninguna ruta ni pantalla.

**Revisión independiente (3 revisores y verificación de cada hallazgo):** 2 defectos reales, corregidos:
- el tutorial seguía diciendo que Por confirmar, Consejos, Renta y Próximos días estaban en Mi plata; ahora los nombra en Planear;
- las filas de «Más herramientas» no se anunciaban como botón al lector de pantalla; ahora son un solo nodo «botón» con su detalle (también mejora las filas de Yo).

**Pruebas:** análisis limpio; prueba nueva de letra grande en Planear (Galaxy A36 al 170 %, 320 de ancho al doble) y de que cada fila es un botón. Capturas en el emulador: Planear, Mi plata, Deudas y Yo.

**Queda para el Punto 5:** «Ir a Deudas» abre en «Me deben» aunque el aviso sea de algo que debes; los textos «Nueva cuenta» y «Guardar cuenta» dentro de Deudas; la pestaña marcada en Por confirmar (Movimientos). Todo eso ya pasaba antes de este cambio.

## Punto 5: auditoría de usabilidad (3-dic)

**Auditoría:** `docs/AUDITORIA_USABILIDAD_DIC_2026.md`.
- Es una simulación de IA: un recorrido del código pensando como principiante y las 10 tareas hechas en el emulador contra un servidor local. No es una prueba con personas.
- Salieron 122 hallazgos. Los 29 graves pasaron una verificación adversarial y quedaron 7 altos.

**Decisión de David (3-dic):** implementar los paquetes 1 y 2.

**Implementado (rinde-mobile#35, rama `feat/usabilidad`):**
- **Deudas:**
  - Cuotas: el campo empieza vacío, con «Ej.: 12» y «De 2 a 360 cuotas», y no se recorta nada en silencio.
  - La fecha del préstamo empieza vacía, y el error dice la fecha y dónde corregirla.
  - Ayuda «¿Ya vas pagando?» si la primera cuota ya pasó, y ayuda «¿Cuánto?» con intereses.
  - Deudas abre en el lado correcto (`?lado=debo` desde cuotas, avisos, Pagos fijos y Calendario; sin parámetro, el lado con pendientes).
  - «¿Tú debes o te deben?», «Nueva deuda», «Guardar deuda» y «Borrar deuda».
  - «Ya pagué toda la deuda», con aviso de que no se puede deshacer y botón Cancelar.
  - El atrás del sistema vuelve del paso 2 al paso 1.
- **Anotar y Movimientos:**
  - «prima», «sueldo» o «ingreso» ya no convierten un gasto en ingreso en el formulario escrito. Cuando el tipo cambia solo, aparece «Lo marcamos como ingreso por …» con «Era un gasto».
  - Cuotas de tarjeta sin recorte, con un mensaje que manda los créditos a Deudas.
  - En el detalle, «Editar» y «Eliminar» quedan arriba, y la categoría es un botón.
  - «Cambiar» en la confirmación.
  - Aviso «Eliminado: …», y la hoja de borrar dice que es definitivo y cuántos soportes se borran.
  - La búsqueda dice en qué mes busca y ofrece «Buscar en todo el año».
  - «Tu saldo no cambia» cuando el movimiento es de antes del saldo inicial.
- **Cuenta, Mi plata y Por confirmar:**
  - Eliminar la cuenta con «Confirmar con Google».
  - Mi plata dice «Tienes hoy», y usa el mismo tono rojo y el mismo texto que el Inicio cuando faltan para los pagos.
  - En Por confirmar, «Ver movimientos» lleva a Movimientos y «Descartar» pide confirmación.

**Revisión independiente (3 revisores, cada hallazgo verificado):** 5 defectos reales, corregidos:
- la X, el fondo y arrastrar ya cierran la hoja de Deudas en el paso 2 (solo el atrás del sistema vuelve al paso 1);
- «¿Ya vas pagando?» pide también las cuotas que quedan;
- la nota del saldo ya no afirma algo que la app no puede saber: muestra el saldo y dice por qué puede no haber cambiado;
- en Por confirmar, la pregunta de «Descartar» ya no salta a otro pago (claves estables).

**Pruebas:** análisis limpio y 1982/1982. Emulador: Deudas abre en «Debo» desde la cuota del Inicio; «Nueva deuda» con «Yo debo» y la ayuda del monto; cuotas vacías con «Ej.: 12» y «De 2 a 360»; «Prima del seguro» sigue como gasto y «me pagaron» muestra «Era un gasto»; Mi plata «Tienes hoy»; Editar y Eliminar arriba en el detalle; búsqueda «en diciembre» con «Buscar en todo el año».

**Sin probar en el emulador:** «Confirmar con Google» al eliminar la cuenta (necesita el cliente de Google; probar en el celular contra QA con una cuenta creada con Google), el tono rojo de Mi plata cuando faltan, y el aviso «Eliminado».

**Para después (paquete 3 y Puntos 7 a 9):** según la auditoría.

## Punto 7: fecha a la vista y Kakeibo fuera del formulario (3-dic)

**Antes:** la fecha y «¿Podías evitarlo?» (Kakeibo) estaban dentro de «Más detalles», cerrado por defecto («Más detalles · Hoy · Efectivo o débito»).

**Implementado (rama `feat/formulario-fecha`):**
- Orden del formulario: tipo, monto, descripción, categoría, **fecha**, «Más detalles», Guardar.
- La fecha queda a la vista con «Hoy» (fecha local del teléfono), «Ayer» y «Otra fecha» con el selector. Al editar se conserva la fecha guardada. El chip sigue a la fecha aunque cambie al escribir o dictar («ayer taxi»).
- Si el único problema es la fecha (futura, o el error 422 del servidor), la pantalla la lleva a la vista con el teclado cerrado.
- «Más detalles» lleva solo «Pagado con» (con las cuotas de la tarjeta) y los soportes. Cerrado resume «Efectivo o débito» o «Tarjeta» y los soportes; en ingresos dice «Soportes».
- «Recibido en»: la app no tiene un campo de cuenta para los ingresos (las tarjetas solo aplican a gastos), así que no hay texto que cambiar.
- El Kakeibo salió del formulario y se pregunta en «Gasto guardado», debajo de «¿Cómo te sentiste?», como opcional y con su pista. Se guarda sobre el mismo gasto por su id (no crea otro). Si falla, vuelve a como estaba. «Ahora no» lo quita.
- No se borró lógica, datos ni campos: al editar se conserva el Kakeibo guardado, el detalle lo sigue mostrando y el servidor no cambió.

**Revisión independiente (3 revisores, cada hallazgo verificado):** 7 hallazgos confirmados y arreglados: el error de fecha fuera de la vista, el chip «Otra fecha» pegado, el error del servidor que no se borraba, la pista del Kakeibo que se había perdido, «(opcional)» con poco contraste y las pruebas que faltaban.

**Pruebas:** análisis limpio y suite completa en verde. Emulador contra el servidor local: fecha a la vista con «Hoy»; «Ayer» guarda el 2-dic; «Más detalles» sin fecha ni Kakeibo; «Deseo» elegido en «Gasto guardado» quedó en el mismo gasto en la base (una sola fila, `kakeibo = deseo`).

**Límites conocidos:**
- Un gasto guardado sin conexión no muestra «¿Podías evitarlo?» (aún no tiene id en el servidor). El Kakeibo se puede poner después en el detalle. Lo retoma el Punto 8.
- En la tarjeta morada, los textos pequeños de las opciones (también los de «¿Cómo te sentiste?», que ya estaban así) tienen un contraste de ≈ 3,3:1. Lo retoma el Punto 9.
- La pantalla «Gasto guardado» queda más larga: «Volver al inicio» se ve al desplazar. Lo retoman los Puntos 8 y 9.

## Punto 8: la reflexión después de guardar (6-dic)

**Investigación (app, servidor y estudio de la competencia, verificada contra el código):**
- Cada gasto guarda dos datos opcionales: la emoción (`valio_la_pena`, `normal`, `no_lo_necesitaba`, `me_arrepiento`) y el Kakeibo (`necesidad`, `deseo`, `cultura`, `imprevisto`). La base solo acepta esos valores y solo en gastos (parche 031).
- Los usan «Tu semana» de Consejos, la barra Kakeibo de Periodos, las preguntas de la semana del servidor y, en el plan de la v1, la lección «Necesidad o gusto» (necesita 30 % de gastos con Kakeibo). Rin no usa ninguno. Quitar cualquiera rompe esas pantallas: no se elimina ninguno.
- Se repetían: «No lo necesitaba» y «¿Podías evitarlo?» preguntaban casi lo mismo, y ese título no encaja con Cultura ni con Imprevisto.
- Saltar la pregunta no rompe nada: el gasto ya está guardado y las pantallas tratan el vacío como «sin emoción» o «Sin grupo».

**Implementado (rama `feat/reflexion`):**
- «Gasto guardado» pregunta primero «¿Cómo te sentiste?» (un toque). El tipo de gasto (Kakeibo) es el segundo paso: aparece cuando la cara ya se guardó, con el título «¿Qué tipo de gasto fue? (opcional)». Si se quita la cara, el segundo paso se queda (la pantalla no salta).
- Textos sin culpa, con las mismas claves en la base: «No lo necesitaba» → «Pudo esperar», «Me arrepiento» → «No me convenció», la pista de Deseo → «Gustos y antojos: domicilios, ropa, salidas.», «¿Podías evitarlo?» → «¿Qué tipo de gasto fue?» (también en el detalle) y «¿Podías evitarlo? · Kakeibo» → «Tipo de gasto · Kakeibo» (Periodos). Traducidos al inglés y al portugués.
- «Ahora no» deja de preguntar en los gastos de ese día. Vive en memoria: cerrar la app o cambiar de cuenta lo reinicia, y al otro día vuelve a preguntar.
- Si se cae la red al tocar una cara, la respuesta queda en la cola y la pantalla dice «Guardado sin conexión. Se sincronizará cuando vuelva internet.» (antes decía «Anotado como…»).
- Sin cambios: el detalle del gasto (sigue mostrando las dos preguntas para completar después), los ingresos (sin pregunta), los gastos guardados sin conexión (se completan en el detalle) y el servidor.

**Revisión independiente (3 revisores, cada hallazgo verificado):** 1 problema confirmado y arreglado: «Ahora no» con la cara ya elegida también silenciaba el día. Ahora, si ya respondió, solo cierra ese gasto. Se agregó la prueba de que cambiar de cuenta reinicia «Ahora no» (y se comprobó que falla si se quita ese reinicio).

**Pruebas:** formato y análisis limpios; suite completa 1990/1990. Emulador contra el servidor local: una sola pregunta al guardar, con «Pudo esperar» y «No me convenció»; al tocar la cara aparece «¿Qué tipo de gasto fue? (opcional)»; «Deseo» muestra «Gustos y antojos…»; en la base quedó una sola fila con `no_lo_necesitaba` y `deseo`. «Ahora no» con cara elegida: el siguiente gasto vuelve a preguntar; «Ahora no» sin cara: el siguiente gasto del día ya no pregunta. «Volver al inicio» se ve sin desplazar mientras no se responde.

**Fuera de este punto (decidido):** el repaso semanal en lote de los gastos sin reflexión queda para después de la v1. La regla del servidor «Gastaste más en deseos que en necesidades» no cuenta los gastos sin grupo; se propondrá aparte.

**Riesgos:** menos gastos con Kakeibo (solo lo ve quien responde la cara; si no llega al 30 %, se invierte el orden); la web sigue con los textos viejos; las respuestas viejas se leen con el texto nuevo.


## Punto 9: sistema de confirmaciones (6-dic)

**Recomendación aprobada por David el 6-dic:** no se muestra la pantalla completa en todo. Hay tres niveles, según si la acción mueve plata o abre o cierra una deuda, si el servidor devuelve un dato nuevo y si es una acción suelta.

| Nivel | Acciones | Cómo se ve |
|---|---|---|
| 1. Pantalla violeta | Gasto, ingreso, crear deuda o crédito, pagar cuota, saldar deuda, pagar tarjeta, crear meta | Resumen de lo que el servidor confirmó: sin confeti, sin temporizador, sin Rin ni sonido; entra en 240 ms y vibra una vez |
| 2. Compacto | Presupuesto, fecha de pago, editar deuda o meta, crear tarjeta, «Ya lo pagué» y Apple Pay | Aviso violeta dentro de la pantalla (tono nuevo; el verde de éxito no cambia) |
| 3. Sutil | Categoría, descripción, emoji, preferencias, apariencia | Aviso abajo que se va solo |

**Decisiones:** crear meta en nivel 1; «Ya lo pagué» y Apple Pay en nivel 2; el verde de éxito se queda; Rin fuera de las confirmaciones en esta versión; vibración del sistema, sin interruptor propio; deshacer fuera de esta versión (necesita el servidor); «Anotar otro» también después de un ingreso.

**Fases (una PR cada una):** F1 pantalla común; F2 avisos del nivel 3; F3 tono violeta del nivel 2; F4 deudas en nivel 1; F5 pago de tarjeta en nivel 1.

**F1 (rama `feat/confirmaciones`):**
- `RindeDoneView` (`lib/design/widgets/rinde_done_view.dart`) sale de «Gasto guardado»: título, resumen, cifras en la caja, avisos debajo y dos botones. Los módulos le pasan sus filas; no se hace otra pantalla violeta.
- Sin conexión: reloj en vez del chulo, «Gasto guardado en tu celular» / «Ingreso guardado en tu celular», sin cifras y sin vibrar.
- Las cifras nuevas llegan después: mientras tanto se ve el bloque de carga («Cargando…» para el lector de pantalla). Si no llegan, la fila no se muestra. Arreglado: «Te quedan en…» y la alerta podían mostrar el presupuesto de antes de guardar mientras se volvía a pedir.
- Vibra una vez cuando el servidor confirma, pero no si el gasto prendió una alerta del presupuesto.
- Contraste: la caja pasa a `#553AE0` (blanco encima 6,8:1) y «Ahora no» y el texto de la respuesta pasan a `onVioletMuted`.
**Revisión independiente de F1 (2 revisores, cada hallazgo verificado):** 3 problemas confirmados.
- Al tocar una cara, las cifras ya confirmadas volvían a cargar, saltaban o se perdían (guardar la cara vuelve a pedir el saldo y los presupuestos). Arreglado: solo la primera respuesta después de guardar espera; las recargas siguientes dejan a la vista lo ya confirmado.
- Si los presupuestos venían de un error, podía vibrar aunque el gasto prendiera la alerta. Arreglado: primero se mira si está cargando.
- «Te quedan en…» no tiene bloque de carga: mientras llega se ve «Categoría», que es un dato cierto. Se deja así a propósito: la mayoría de los gastos no tienen presupuesto, y anunciar «Te quedan en…» para luego cambiarlo sería peor.
Cada arreglo tiene su prueba, y se comprobó que falla si se quita el arreglo.

**F2 (rama `feat/confirmaciones-f2`): avisos breves del nivel 3.**
- `showRindeNotice` (`lib/design/widgets/rinde_feedback.dart`): aviso abajo con los colores del tema, 4 s, vibración mínima; uno nuevo reemplaza al anterior. Reemplaza el SnackBar suelto de `movement_form.dart`.
- Regla: si la pantalla sigue a la vista, el propio cambio es la respuesta; si se cierra sin dejar nada a la vista, va el aviso.
- Lugares que antes se cerraban en silencio: eliminar tarjeta («Tarjeta eliminada.»), borrar deuda («Deuda de {persona} borrada.»), borrar pago fijo («Pago fijo borrado.»), eliminar presupuesto («Presupuesto de {categoría} eliminado.»), salir de una vaca, eliminar vaca o meta, y guardar el país («País guardado.»). Traducidos al inglés y al portugués.
- Sin cambios: categorías, nombre, recordatorios e idioma ya avisan dentro de su hoja; apariencia y ocultar montos cambian a la vista.
- El aviso queda a 96 px del borde de abajo: encima de la barra de pestañas y de los botones fijos.
**Revisión independiente de F2 (lentes de calidad, cada hallazgo verificado):** 3 confirmados, todos arreglados.
- El aviso tapaba la barra de pestañas (se vio en el emulador al eliminar una meta). Arreglado con el margen de abajo; hay una prueba que mide que la tarjeta queda encima de la barra.
- 4 textos nuevos no se iban a traducir: el exportador de traducciones no ve `ref.read(trProvider)('…')`. Arreglado con `t` local.
- Faltaban pruebas: sin ScaffoldMessenger no vibra, el color del texto y el tema oscuro, y guardar el país. Agregadas.
Descartados al verificar: una carrera al salir de la vaca y pruebas de pantalla para vaca y presupuesto (el aviso ya tiene su prueba y esas pantallas no cambian de comportamiento).
**F3 (en main, rinde-mobile#40): confirmaciones del nivel 2 en violeta.**
- Tono nuevo `RindeBannerTone.confirm` en `RindeBanner`: fondo violeta suave, chulo violeta y texto en tinta (se lee en claro, oscuro y el tema público; hay prueba de contraste). Se distingue de `info`, que es violeta sin ícono (invitaciones y pistas). El verde de éxito se queda donde estaba (por ejemplo «Pago registrado.» al pagar la tarjeta).
- Dónde sale (dentro de la pantalla que queda a la vista; se borra con la siguiente acción):

| Acción | Antes | Ahora |
|---|---|---|
| Crear presupuesto | Texto verde suelto | «Presupuesto de {categoría} creado.» |
| Cambiar el límite | Nada | «Presupuesto de {categoría} actualizado.» (sobrevive a la recarga del detalle) |
| Crear pago fijo o suscripción (Pagos y Calendario) | Nada | «Pago fijo creado.» / «Suscripción creada.» |
| Editar pago fijo | Nada | «Cambios guardados.» |
| «Ya lo pagué» (Pagos y Mi plata) | Nada | «Pago de {nombre} registrado.», solo si el servidor ya lo tiene |
| «Tu sueldo» | Nada | «Cambios guardados.» |
| Editar deuda | Nada | «Cambios guardados.» |
| Editar vaca o meta, editar tarjeta, actualizar con el banco | Verde | Violeta, mismos textos |
| Crear tarjeta | Nada | «Tarjeta agregada.» |
| Editar movimiento | Caja hecha a mano | Violeta; sin conexión en tono neutro (no se celebra lo que solo quedó en el celular) |
| Confirmar Apple Pay | Violeta de pista | Violeta con chulo; descartar va en neutro |

- `markPaid` devuelve si el servidor ya tiene el pago: sin conexión no sale el violeta (la fila ya dice «Pendiente de sincronizar»).
- En Pagos del mes el aviso pasó de debajo de las listas a encima de los totales, para que se vea desde donde se tocó.
- Fuera de F3 (no estaban en la lista aprobada): fuentes de ingreso, corregir saldo, «Recordármelo cada mes» de la PILA y «Crear mi colchón». Crear, abonar y saldar deudas y pagar la tarjeta son las fases 4 y 5.

**Revisión independiente de F3 (3 lentes, cada hallazgo verificado):** 4 confirmados, ninguno refutado; todos arreglados con su prueba.
- «Ya lo pagué» podía decir «registrado» en un toque que solo recargaba sin anotar nada (pago ya anotado cuyo gasto se borró después). Arreglado: solo confirma lo que se acaba de enviar. La prueba falla si se quita el arreglo.
- «Cambios guardados.» de «Tu sueldo» se quedaba pegado junto a la siguiente confirmación. Ahora es el aviso de la pantalla y se reemplaza.
- En Pagos del mes la confirmación salía debajo de todas las listas, fuera de la vista. Ahora va encima de los totales.
- Crear una suscripción decía «Pago fijo creado.». Ahora dice «Suscripción creada.».

**F4 (en main, rinde-mobile#41): crear, abonar y saldar deudas en el nivel 1.**
- Las tres acciones terminan en la pantalla violeta común (`RindeDoneView`, a través de `DebtDoneView`), con lo que confirmó el servidor. Antes la hoja se cerraba sin decir nada y la lista se recargaba.

| Acción | Título | Lo que muestra |
|---|---|---|
| Crear deuda o crédito | «Deuda guardada» | «{persona} te debe» / «Le debes a {persona}»; total; cuotas y frecuencia; próxima cuota con su fecha («Venció hace N días» si un crédito en curso ya la pasó) o la fecha límite; el pago fijo quitado, solo si el servidor dice que quitó ese; la nota de Mi plata de la hoja |
| Registrar abono o pagar cuota | «Abono registrado» («Deuda saldada» si la cierra) | «Abono a/de {persona} · monto»; «Tu saldo ahora» (si se anotó el movimiento); lo que falta; cuotas pagadas «x de n»; próxima cuota o fecha límite |
| Saldar | «Deuda saldada» | «{persona} te pagó todo» / «Le pagaste todo a {persona}»; «Tu saldo ahora»; «Te pagó» / «Pagaste» = lo que faltaba |

- «Volver a Deudas» (desde el Calendario, «Volver al calendario») y «Ver el movimiento» cuando hay uno; atrás desde el movimiento llega a Deudas. Sin movimiento dice «No se anotó en Movimientos: tu saldo no cambió.». Vibra una vez; nunca lleva el reloj (Deudas no tiene cola sin conexión).
- Datos: el repositorio, la demo y `DebtsWriter` devuelven la cuenta de la respuesta, o la que se leyó al confirmar una duda (con el movimiento del abono que se emparejó). Una respuesta 2xx que no se puede leer cuenta como hecha y sale sin cifras: crear no tiene llave de reintento y un error invitaría a duplicarla. Sin conexión o en duda sin confirmar, todo sigue como antes (la hoja abierta o el aviso para revisar).
- «Tu saldo ahora» salió de «Gasto guardado» a `BalanceNow` (`saved_view.dart`) y lo usan las dos pantallas: no se duplica.
- Las cifras de la caja ya no desbordan con letra al doble en 320 de ancho: una muy larga se parte en dos líneas.
- Arreglado de paso: crear una deuda desde el Calendario perdía el aviso «No pudimos confirmar si se guardó».
- Traducciones: 19 textos nuevos en inglés y portugués.

**Revisión independiente de F4 (3 lentes, cada hallazgo verificado):** 2 confirmados y arreglados con su prueba (las dos fallan si se quita el arreglo); 1 descartado.
- Con una respuesta ilegible, un crédito en cuotas decía «Esto no cambia lo que tienes en Mi plata», que es falso para cuotas. Ahora la nota sale de lo que se envió.
- Faltaba probar que «Quitamos «…» de tus pagos fijos» no sale si el servidor no confirma que quitó ese pago fijo.
- Descartado: que «Tu saldo ahora» pudiera mostrar el saldo de antes (el escritor invalida el plan antes de abrir la pantalla y ya tiene su prueba).

**F5 (rinde-mobile#42, en main): pagar la tarjeta en el nivel 1.**
- «Ya pagué» termina en la pantalla violeta común (`CardPaidView` sobre `RindeDoneView`). Antes la hoja se cerraba y el detalle mostraba el aviso verde «Pago registrado.».
- Muestra «Pago registrado»; «Pago a {tarjeta} · monto»; «Tu saldo ahora» (el pago resta de Mi plata); «Lo que debes» y «Disponible» de la tarjeta que devolvió el servidor; la nota «No aparece en Movimientos: lo ves en el historial de la tarjeta.» y el botón «Volver a la tarjeta». Vibra una vez; nunca lleva el reloj (Tarjetas no tiene cola sin conexión).
- Datos: el repositorio, la demo y `CardsWriter.pay` devuelven la tarjeta de la respuesta (`{payment, card}`; en una repetición con la misma llave también llega la tarjeta). Una respuesta 2xx que no se puede leer, o una duda que se confirma leyendo el historial, cuenta como hecha y sale sin las cifras de la tarjeta, nunca como error para reintentar. En duda sin confirmar sigue como antes: la hoja se cierra y el detalle avisa «No pudimos confirmar si se guardó».
- La función que cambia la hoja por la pantalla violeta pasó de Deudas a la pieza común (`showRindeDone` en `rinde_done_view.dart`): Deudas y Tarjetas usan la misma.
- Traducciones: 6 textos nuevos en inglés y portugués.

**Revisión independiente de F5 (3 lentes, cada hallazgo verificado):** 1 confirmado y arreglado con su prueba (falla si se quita el arreglo); 4 descartados.
- Un pago con fecha anterior al día del saldo decía «este movimiento es de antes del…» justo encima de «No aparece en Movimientos». Ahora dice «este pago» (`BalanceNow.rows(..., payment: true)`; un texto nuevo más en inglés y portugués).
- Descartados: que en la demo el saldo no baje tras pagar (ya pasaba, la demo no llega a la tienda); que falte probar la repetición con la misma llave (se lee igual que un 201 y un error nunca reintenta); y dos repeticiones del hallazgo confirmado.

## Optimización UI/UX (dic-2026)

Plan en 5 fases, cada una con su aprobación: 1 Metas, 2 Deudas, 3 Anotar, 4 transversal, 5 pulido.

**Fase 1 — Metas (rama `feat/metas-grupales`):**
- Selector Personales | Grupales arriba (también con deslizar); `/app/vacas` abre en Grupales.
- «Nueva meta» / «Nueva vaca» arriba; lo cumplido va al final, aparte.
- «Te faltan …» en cada meta; un solo aporte semanal redondeado hacia arriba (tarjeta, detalle y hoja de aporte).
- Nota: Rinde no guarda la plata de la vaca, solo lleva la cuenta.
- «Nueva vaca» ya no pregunta «¿Solo para ti?»: una vaca es en grupo; lo propio se crea con «Nueva meta».
- Exportar sale de Planear: ya está en Movimientos y en Yo.

**Pendiente del servidor (fuera de esta fase):** el reparto en partes iguales redondea y una vaca puede no llegar a «completada»; el consejo de la IA usa la cifra semanal sin redondear.

**Fase 2 — Deudas (rama `feat/deudas-uiux`):**
- Arriba de la lista, un «Resumen»: deudas atrasadas (abre la más atrasada), «Próxima cuota» (abre esa deuda) e «Historial de abonos».
- Tarjeta compacta: nombre, próxima cuota (sin cuotas, solo la fecha), lo que falta, la línea de avance y un solo botón «Registrar abono». Tocarla abre el detalle.
- Detalle nuevo (`/app/cuentas/:id`): lo que falta, «% pagado», la próxima cuota, «Abonar», «Editar» y saldar; sus datos; sus abonos con «Borrar abono»; «Borrar deuda». Una saldada se ve en solo lectura.
- Historial de abonos (`/app/cuentas/abonos`): todos los abonos, también de las saldadas, con «Todos | Recibidos | Pagados» y lo que suman.
- Si el abono salda la deuda, la hoja lo avisa y el botón dice «Registrar y saldar».
- Las saldadas se pueden tocar; el Calendario, «Lo próximo» del Inicio y el aviso de pago abren la deuda exacta.

**Pendiente (fuera de esta fase):** método y nota en cada abono, editar un abono, aviso de abono repetido y enlace del movimiento a su abono (necesitan el servidor); filtros por persona y fechas en el historial.

**Fase 3 — Anotar (rama `feat/anotar-uiux`):**
- La fecha va segunda: debajo de Gasto/Ingreso y antes del monto (decisión 1 del 8-dic; cambia el orden del Punto 7).
- El monto se ve en grande, con el símbolo de la moneda (un paso menos con letra grande).
- Las categorías usadas hace poco salen primero (las últimas 5 por tipo, en el teléfono de cada cuenta). «Ver todas» abre una hoja con íconos.
- El cierre dice el día si no es hoy («Taxi · $ 12.000 · ayer») y «Sin clasificar» si la IA no pudo clasificarlo.
- «Deshacer» en el cierre (decisión 3): borra lo guardado y vuelve al formulario como estaba, de un toque. No se ofrece sin conexión ni con soportes; si ya respondió «¿Cómo te sentiste?», avisa que también se borra. Mientras se deshace no se puede salir del cierre.
- «Anotar otro» sigue en ayer si lo anterior fue de ayer.
- Salir con algo escrito pregunta «¿Salir sin guardar?» (la X y el atrás del teléfono).
- Voz: entiende «la semana pasada», «hace N semanas», «el lunes de la semana pasada» y «el lunes pasado» dicho un lunes; la hoja muestra siempre el día con que se guardará. «Habla ahora…» con más contraste y la ayuda de ingresos dice «me pagaron 300 mil».

**Pendiente (fuera de esta fase):** sugerir la categoría en el teléfono mientras se escribe (puede no coincidir con la del servidor); sacar «Pagado con» de «Más detalles» (choca con el Punto 7); campo de notas (necesita el servidor); las semanas en el lector de WhatsApp (servidor).

**Fase 4 — Planear y transversal (rama `feat/planear-uiux`):**
- Planear en 4 grupos por lo que la persona quiere hacer, deudas primero (decisión 2 del 8-dic; cambia el Punto 4): «Organizar mis deudas» (Deudas, Tarjetas), «Mis pagos del mes» (Pagos fijos, Calendario), «Ahorrar» (Metas, Vacas) y «Cuidar mis gastos» (Presupuestos, Próximos días). Vacas queda a 2 toques.
- «Por confirmar» solo aparece en Planear en el iPhone (atajo de Apple Pay). En Android se abre desde el Inicio cuando hay pendientes, y allí vuelve.
- El colchón de Metas es compacto (decisión 4): cifra de 20 y una línea («Hoy aguantas N días · meta: 3 meses de fijos»). Sin pagos fijos es solo una fila que lleva a Pagos fijos; mientras Mi plata carga no se muestra.
- La barra de abajo se esconde con el teclado abierto (ya no tapa los resultados al buscar). Pagos fijos, Próximos días, Consejos y Exportar llevan la barra.
- Próximos días y Calendario llevan a Pagos fijos cuando faltan pagos; si falta configurar Mi plata, Próximos días lleva a Mi plata.
- Un solo camino a Exportar: queda en Movimientos y sale de Yo.
- Yo por grupos: «Cómo anotas y te avisamos», «Preferencias» y «Ayuda». «Ocultar montos» sigue solo en el ojo del Inicio (decisión de David: repetirlo en Yo sobraba). La versión ya no dice el «v2.0» inventado.
- En los selectores (Gasto/Ingreso, periodo, Personales/Grupales…) la opción elegida lleva borde violeta y letra gruesa; antes casi no se distinguía.
- Filas, chips y opciones muestran un tono leve al tocarlas (antes no reaccionaban).

**Pendiente (fuera de esta fase):** cambiar la contraseña con la sesión abierta (YO-2), avisar antes de cerrar una hoja con algo escrito (DS-08), las barras de avance y los botones unificados (DS-05, DS-06), la carga con esqueletos (DS-07) y los estados vacíos (DS-09).

**Fase 5 — Pulido (rama `feat/pulido-uiux`):**
- **Cambiar la contraseña con la sesión abierta (YO-2):** en Yo, grupo «Seguridad» › «Cambiar contraseña». Envía el enlace de recuperar al correo de la sesión; sirve también a quien entró con Google.
- **Preguntar antes de perder lo escrito (DS-08):** en las hojas de deudas, pagos fijos y presupuestos, y en «Editar movimiento», tocar el fondo, la X, la rayita o atrás con algo escrito pregunta «¿Salir sin guardar?». Mientras guarda no se cierra. «Cancelar» sigue cerrando sin preguntar.
- **Carga con bloques (DS-07):** Movimientos, Presupuestos, Por confirmar, Notificaciones, Periodo y otras pantallas muestran bloques con la forma del contenido en vez del texto «Cargando…» (el lector de pantalla lo sigue diciendo).
- **Estados vacíos (DS-09):** una tarjeta común con ícono, texto y acción. Movimientos sin datos ofrece «Anotar un movimiento»; también Notificaciones, Presupuestos, Calendario y el historial de la tarjeta.
- **Botones de borrar y enlaces (DS-06):** variantes de peligro en el botón común para borrar cuenta, pago fijo y movimiento. Los enlaces sueltos usan el enlace común; el lector dice «botón» y «desactivado» cuando corresponde.
- **Barras de avance (DS-05):** las 5 barras propias pasan a la barra común (animan y respetan «reducir movimiento»). Un presupuesto sano se ve verde también en Mi plata, como en Planear y la web.
- **Contraste (DS-04):** textos secundarios que no llegaban a 4,5:1 pasan al gris de texto (`inkMuted`); nuevo token `inkSoft`.
- **Movimiento (DS-10):** las entradas duran 320 ms (antes 420 y 600); nuevo `state` de 200 ms; el giro de «Tu mes en números» y la onda de la voz se quedan quietos con «reducir movimiento».
- **Documento de Rin (RIN-1):** `RIN_EN_MOBILE.md` ya no contradice la decisión vigente y nombra la entrada sin sesión.

**Revisión independiente de la fase 5 (4 lentes, cada hallazgo verificado):** 3 problemas confirmados y arreglados con su prueba (cada una falla sin el arreglo): el lector no decía «desactivado» en los enlaces que reemplazaron botones; el tono al tocar no se veía en esos enlaces sobre hojas y cajas de color; y en «Editar movimiento», salir mientras guardaba decía que no se guardaría (ahora no deja salir hasta terminar). 2 descartados.

**Pendiente (fuera de esta fase):** el borde de los campos a 3:1 (DS-03, decisión de identidad visual), mover chips y superficies a `lib/design` (DS-11, PR aparte mecánica) y los espaciados fuera de la escala de 4 (DS-12, al tocar cada pantalla).
