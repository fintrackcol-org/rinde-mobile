# Paridad: web en celular frente a la app

Revisión del 29-nov-2026. Seis revisores compararon, pantalla por pantalla, la web en su versión de celular con la app (Flutter). Todo sale de leer el código: nadie lo probó en un teléfono.

## 1. Resumen

**Hechas (29-nov-2026, primer paquete):** 1, 2, 4, 5, 12, 16, 18, 19, 21, 76 y 77.
**Hechas (29-nov-2026, segundo paquete):** 8, 9, 20, 22, 24, 41, 42, 43, 56, 57 y 67; y en parte 27 y 39 (cuadrícula con íconos, sin el lápiz).
**Hechas (29-nov-2026, tercer paquete):** 17, 26, 55 y 79.
**Hechas (30-nov-2026, las de «más adelante»):** 23 (de viaje, si el país elegido tiene otra moneda que la de las cuentas: «Moneda del gasto» con la de allá por defecto, la tasa del día de GET /exchange-rates, «≈ lo que vale» y «Corregir tasa»; sin tasa la pide antes de guardar; se manda `original {currency, amount, rate}`), 45 (pestaña «Calendario» en el detalle de vacas y metas: aportes de cada día, la fecha límite, cuánto le falta a cada uno y los aportes del mes; las metas personales ahora tienen «Aportes» y «Calendario») y 69 (una vista previa por formato: el Excel como tablero con la serie y las hojas del libro, el PDF como su primera página y el CSV como tabla o texto). Diferencias que quedan: la última tasa de cada par solo se recuerda mientras la app está abierta (la web la guarda en el navegador) y el símbolo de la otra moneda va con su código («MXN»).
**Hechas (paquete 11, los últimos pequeños):** 28 («Por confirmar» sin red: el aviso «Necesitas conexión para ver o confirmar tus pagos.» y los botones apagados; la app ya sabe si hay red con `connectivity_plus`) y 6 (pila del aviso de pagos de Mi plata: con 2 o más asoman las tarjetas de atrás; al cerrar, el aviso sale a la derecha, el siguiente sube y, con el último, el espacio se cierra; sin animaciones si el teléfono las quita). Con esto la paridad queda cerrada salvo Google (78, pausado) y lo que David dejó para más adelante (23, 45, 69). Google (78) quedó hecho en Android el 1-dic-2026.
**Hechas (décimo paquete, avisos):** 3 (bloque «Avisarme» en «Nuevo pago» y «Editar pago»: días antes, «A mi hora de avisos» u «Otra hora» con el reloj del teléfono, aviso si WhatsApp no está conectado y el resumen; un pago nuevo nace con «1 día antes» por WhatsApp; uno con aviso hecho en la web conserva su canal; sin días se manda `reminder: null`). El canal no se elige en la app (decisión de David: solo WhatsApp hasta tener notificaciones).
**Hechas (noveno paquete, categorías):** 68 (al crear o editar una categoría propia: vista previa con el nombre, los 20 íconos y los 8 colores de la web, que se mandan en POST y PATCH /categories; «Mis categorías» muestra el ícono de cada una).
**Hechas (octavo paquete, soportes):** 15 (en el detalle y en editar: ver la foto a pantalla completa, abrir los PDF con el visor del teléfono, borrar con confirmación, tomar foto o elegir de la galería; al anotar, en «Más detalles», se eligen hasta 3 fotos que se suben al guardar y el cierre dice cuántas quedaron; paquete `image_picker`). Diferencia que queda: la app no sube PDF (David pidió cámara o galería); los PDF subidos desde la web sí se ven.
**Hechas (séptimo paquete, Consejos):** 65 (tarjeta «Salud financiera» y hoja «Tu mes en números»: anillo del puntaje con el cambio frente al mes pasado, la acción que más lo sube, proyección de fin de mes con gráfica, gastos hormiga y cómo se arma el puntaje con sus fórmulas; GET /analytics) y 66 («tu mes hasta hoy» sin una semana de historial: presupuesto más cerca del límite, mayor gasto y balance, calculados en el teléfono). En la demo la analítica es la de ejemplo de la web simulada y los consejos dicen que falta historial.
**Hechas (sexto paquete, Anotar):** 14 (lo escrito se entiende como al dictar: monto, fecha, ingreso, «¿Cuál es el monto?» y la chispa) y 13 (dictado por voz: micrófono en «¿En qué fue?», hoja que escucha y se detiene sola, resultado con «Completar» y avisos de error; usa el paquete `record`). Diferencia que queda: en la web la hoja de voz también puede guardar directo; en la app «Completar» pasa al formulario y se guarda desde ahí.
**Hechas (quinto paquete, menores decididas):** 7, 40, 44 (solo «En grupo»), 46, 47, 61, 73, 75, 80, 83 y 87.
**Hechas (29-nov-2026, cuarto paquete, las bajas):** 29, 30, 31, 32, 33, 34, 35, 48, 49, 50, 51, 52, 53, 54, 58, 59, 62, 64, 70, 71, 72 (la papelera), 74, 81, 82, 84 y 85.

- **88 diferencias** en total, después de unir las repetidas.
- **10 son de importancia alta** (números 1, 12, 13, 14, 15, 16, 65, 76, 77 y 78).
- Varias diferencias tienen la misma causa: **la app no dibuja los íconos de categoría** (20, 27, 39, 68). Si se arregla una vez, se arreglan todas.
- **Quedaron iguales**: el encabezado del Inicio, «Lo próximo», «Por confirmar», los 9 accesos de «Más de tu plata», Pagos del mes; Planear (6 accesos), lista y detalle de Presupuestos, Calendario completo, Invitar y Unirse con código; la lista de Tarjetas y las pestañas de Cuentas; Renta y DIAN, Invitar amigos, Planes, Notificaciones, el chat «Pregúntale a Rinde», la reflexión de la semana y las hojas de Idioma y WhatsApp; Iniciar sesión, Crear cuenta, ¿Olvidaste tu contraseña?, el saludo de la bienvenida y los 8 pasos del tutorial.

Columnas: **Importancia** (alta, media, baja). **Tamaño** (pequeño, mediano, grande). **Recomendación**: *Igualar* (hacer como la web), *Decide David*, o *Dejar* (dejar la app como está).

## Decisiones de David (29-nov-2026)

- **Hacer:** 13 voz (después de la 14), 14 lectura del texto en Anotar, 15 soportes (ver, borrar y subir con cámara o galería), 65 Salud financiera completa, 66 «tu mes hasta hoy», 68 ícono y color de las categorías propias, 78 Google (David crea los clientes de Android e iOS en Google Cloud), 3 «Avisarme» en los pagos fijos (solo WhatsApp; nacen con «1 día antes»), y las menores 7, 40, 46 (al volver a la app), 47, 61, 73, 75 (una línea), 80, 83 y 87.
- **Más adelante (hechas el 30-nov):** 23 moneda de viaje, 45 pestaña Calendario de la vaca, 69 vistas previas de Exportar.
- **No por ahora:** 44 Negocios (solo se arregla que «En grupo» no quede con medio espacio vacío).
- **Hecho el 1-dic-2026:** 25 editar o eliminar sin conexión (cola del teléfono + `POST /sync/batch`, como la web).
- **Se dejan como están:** 60 título «Tarjetas», 63 pantalla de error del detalle de tarjeta.
- **Orden:** primero las rápidas; después Anotar (14 y 13), Consejos (65 y 66), soportes (15), categorías y avisos (68 y 3) y Google (78).

## 2. Diferencias por grupo

### Inicio y Mi plata

| N.º | Pantalla | Qué falta o cambia | Importancia | Tamaño | Recomendación |
|---|---|---|---|---|---|
| 1 | Mi plata › «Cómo te entra la plata» › Colchón | En la app el colchón es solo texto: le faltan la barra de avance y los botones «Aportar al colchón» y «Crear mi colchón». | Alta | Mediano | Igualar. Se dejó fuera porque Metas no existía; ya existe. |
| 2 | Mi plata › Presupuestos | Al tocar un presupuesto, la web abre su detalle; la app abre la lista de todos. | Media | Pequeño | Igualar. El detalle ya existe en la app. |
| 3 | Hoja «Nuevo pago» / «Editar pago» | Falta el bloque «Avisarme» (días antes, hora, canal). Un pago creado en la app queda sin aviso; en la web nace con «1 día antes». | Media | Mediano | Decide David. El aviso por WhatsApp no necesita push: se podría dejar solo WhatsApp. |
| 4 | Mi plata › aviso de pago pendiente | El botón «Ya lo pagué» es violeta claro sobre violeta claro (casi no se ve) y va debajo del texto. En la web es blanco y va al lado. | Media | Pequeño | Igualar. |
| 5 | Inicio vacío › «O conecta WhatsApp…» | La web abre Cuenta con la hoja de WhatsApp ya abierta; la app abre Yo arriba del todo y hay que buscarla. | Media | Pequeño | Igualar. |
| 6 | Mi plata › aviso de pago pendiente | Con 2 o más pagos, la web los muestra como una pila con animación; la app solo dice «1 de N». | Baja | Pequeño | Igualar si se quiere el mismo aspecto. |
| 7 | Mi plata › «Lo que te queda» | El aviso «Tus gastos superan lo que tienes…» va dentro de la tarjeta en la web; en la app va fuera, en rojo claro. | Baja | Pequeño | Decide David. |
| 8 | Mi plata › «Lo que te queda» sin saldo | La app no muestra «Ingresos X · Gastos Y.» y dice «Anota tu primer ingreso…» cuando lo que falta es el saldo. | Baja | Pequeño | Igualar y usar el texto del Inicio: «Todavía no sabemos cuánta plata tienes.» |
| 9 | Mi plata › «Cómo te entra la plata» | El enlace «Ver más» / «Configurar» es gris en la web y violeta en la app. | Baja | Pequeño | Igualar el color. Dejar los estados de carga y error de la app. |
| 10 | Inicio › sin conexión y error | Los textos cambian («Sin conexión» con «Reintentar» frente a «se actualiza al volver internet»). | Baja | Pequeño | Dejar: la app no se actualiza sola, no puede prometerlo. |
| 11 | Inicio › nota de saldo negativo | En la app el texto va en negro con ícono rojo y se toca la nota entera. | Baja | Pequeño | Dejar: se lee mejor y es más fácil de tocar. |

### Movimientos

| N.º | Pantalla | Qué falta o cambia | Importancia | Tamaño | Recomendación |
|---|---|---|---|---|---|
| 12 | Detalle de un movimiento | Faltan «¿Cómo te sentiste?» y «¿Podías evitarlo?» (Kakeibo). En la app el Kakeibo no se puede ver ni cambiar después de anotar, y la tarjeta de Gastos le pide a la persona hacerlo. | Alta | Mediano | Igualar. |
| 13 | Anotar | Falta el dictado por voz (micrófono y panel). El recorrido de bienvenida de la app lo promete. | Alta | Grande | Decide David (permiso de micrófono y envío del audio a Groq). Si no se hace, quitar la promesa del recorrido. |
| 14 | Anotar | La app no entiende lo escrito: «almuerzo 15 mil» no llena el monto, «ayer taxi» no cambia la fecha, «me pagaron» no pasa a ingreso. Falta la chispa de la IA. | Alta | Mediano | Igualar (pasar voiceEntry.js a Dart con sus pruebas). |
| 15 | Anotar / Editar / Detalle | Faltan los soportes (recibos): no se adjuntan y el detalle no muestra ni los subidos desde la web. | Alta | Grande | Igualar empezando por ver y borrar en el detalle. Subir (cámara o archivos) lo decide David. |
| 16 | Anotar (al guardar) | La web abre una pantalla de cierre (saldo, cuánto queda en el presupuesto, alerta, «Anotar otro»); la app solo muestra un aviso corto. | Alta | Mediano | Igualar. Presupuestos ya está en la app. |
| 17 | Movimientos (filas) | Falta deslizar la fila a la izquierda para «Editar» y «Eliminar». | Media | Mediano | Igualar. |
| 18 | Movimientos (resumen) | La app muestra solo «7 movimientos», sin los totales de gastos e ingresos. | Media | Pequeño | Igualar con los totales del servidor. |
| 19 | Movimientos (encabezado) | Falta el botón «Exportar»; la pantalla ya existe en la app. | Media | Pequeño | Igualar. |
| 20 | Movimientos, Ingresos/Gastos, hoja Categoría | Faltan los íconos de color de cada categoría. | Media | Mediano | Igualar. Es lo más visible de la lista. |
| 21 | Detalle de un movimiento | Falta la fila «Cuenta en el presupuesto: <categoría> · 62 %». | Media | Pequeño | Igualar. |
| 22 | Anotar y Editar (categoría) | Falta «+ Nueva» para crear una categoría sin salir, y el lápiz para editar las propias. | Media | Pequeño | Igualar. La app ya sabe crear categorías. |
| 23 | Anotar (de viaje) | Falta elegir otra moneda con la tasa del día. La app solo anota en la moneda principal. | Media | Mediano | Decide David. Solo afecta a quien viaja. |
| 24 | Editar (al guardar) | Falta la alerta de presupuesto al guardar cambios. | Media | Pequeño | Igualar la alerta; el aviso corto puede quedarse. |
| 25 | Editar / Eliminar sin conexión | En la web queda guardado y se envía al volver la señal; la app muestra error. | Media | Grande | Hecho (1-dic-2026): cola + `POST /sync/batch`, conflictos como la web. |
| 26 | Movimientos e Ingresos/Gastos (periodo) | Falta tocar el nombre del periodo para saltar a otro mes o año; hay que ir de a uno. | Media | Mediano | Igualar. |
| 27 | Por confirmar › «Confirmar pago» | La categoría usa las píldoras de Anotar en vez de la grilla con íconos; la app agrega «Cancelar». | Baja | Pequeño | Igualar con los íconos (ver 20). «Cancelar» puede quedarse. |
| 28 | Por confirmar sin internet | La app no avisa «Necesitas conexión…» ni apaga los botones; deja tocar y luego falla. | Baja | Pequeño | Igualar. |
| 29 | Anotar y Editar (Fecha y «Pagado con») | En la app se ven como los botones de categoría y no como píldoras blancas con borde. | Baja | Pequeño | Igualar. |
| 30 | Anotar (Kakeibo y categoría) | Kakeibo no va en 4 botones iguales, la categoría no va en caja gris y «Que la elija la IA» no lleva chispa. | Baja | Pequeño | Igualar. |
| 31 | Anotar / Editar (monto alto) | El aviso «¿Seguro que son…?» va en gris, sin el amarillo ni el triángulo de alerta. | Baja | Pequeño | Igualar. |
| 32 | Detalle (botones) | «Editar» y «Eliminar» no llevan lápiz ni papelera. | Baja | Pequeño | Igualar. |
| 33 | Ingresos/Gastos (lista) | Cada movimiento es una tarjeta aparte, en vez de una sola tarjeta con separadores; cambian carga y sin señal. | Baja | Pequeño | Igualar. |
| 34 | Editar (orden) | El aviso «Lo pagaste en USD…» queda abajo en vez de arriba. | Baja | Pequeño | Subirlo. Los botones apilados pueden quedarse. |
| 35 | Movimientos (pendientes sin conexión) | Un solo «Descartar» borra todos los rechazados; falta el aviso «Se sincronizó…». | Baja | Pequeño | Igualar esas dos cosas; «Reintentar» puede quedarse. |
| 36 | Anotar (X de cerrar) | La X vuelve a la pantalla anterior; en la web va siempre al Inicio. | Baja | Pequeño | Dejar: es lo normal en una app. |
| 37 | Movimientos («Ver más») | La app además carga sola al llegar al final. | Baja | Pequeño | Dejar. |
| 38 | Gastos del periodo (Kakeibo) | La app muestra la tarjeta Kakeibo; la web nunca, por un error suyo (pide 200, el servidor da 100). | Baja | Pequeño | Dejar en la app; corregir la web. |

### Planear

| N.º | Pantalla | Qué falta o cambia | Importancia | Tamaño | Recomendación |
|---|---|---|---|---|---|
| 39 | Hoja crear/modificar presupuesto | Las categorías son pastillas de texto: sin íconos, sin «Nueva» y sin lápiz. | Media | Mediano | Igualar (ver 20). |
| 40 | Próximos días (gráfica) | La gráfica no tiene fechas ni cifras y no hace nada al tocar un día. | Media | Mediano | Decide David. Sin fechas no se sabe qué día cae el hueco. |
| 41 | Metas, Vacas y detalle (cifra) | Lo ahorrado no resalta: va del mismo tamaño y color que «de $meta». | Media | Pequeño | Igualar. |
| 42 | Vacas y detalle (barras) | Las barras son siempre violetas; en la web cambian de color según el estado (vencida, atrasado, cumplida). | Media | Pequeño | Igualar. |
| 43 | Vacas (tarjeta) | Faltan los íconos de personas y calendario; el «3» suelto no dice que son miembros. | Media | Pequeño | Igualar. Los íconos ya existen. |
| 44 | Vacas y Metas › Negocios | No existe Negocios: falta el selector «Vacas | Negocios» y «En grupo» queda con medio espacio vacío. | Media | Grande | Decide David. |
| 45 | Detalle de vaca o meta | Falta la pestaña «Calendario». | Media | Mediano | Decide David. |
| 46 | Detalle de vaca (actualizar) | No se vuelve a pedir la vaca sola (la web lo hace cada 15 s). | Media | Pequeño | Decide David. Mínimo: pedirla al volver a la app. |
| 47 | Detalle de presupuesto | Cada movimiento es una tarjeta suelta; en la web van en una sola. | Baja | Pequeño | Decide David. |
| 48 | Metas › crear meta | El título dice «Nueva meta» en vez de «¿Para qué quieres ahorrar?». | Baja | Pequeño | Igualar. |
| 49 | Metas (tarjeta) | Dice «· Faltan 3 días» con mayúscula en medio de la frase. | Baja | Pequeño | Igualar (minúscula). |
| 50 | Vacas, Metas, Unirse | El ícono es un grupo de personas en vez de una alcancía. | Baja | Pequeño | Igualar (agregar el ícono de alcancía). |
| 51 | Detalle de vaca (Aportar e Invitar) | Van uno debajo del otro, e «Invitar» no usa el ícono de persona con «+». | Baja | Pequeño | Igualar. |
| 52 | Detalle de vaca (miembros y aportes) | Faltan la inicial en círculo y la corona de «Admin»; borrar un aporte es un texto largo en vez de un ícono. | Baja | Pequeño | Igualar. |
| 53 | Detalle de vaca (opciones) | «Editar nombre, meta y reparto» tiene borde; los otros dos no. | Baja | Pequeño | Igualar. |
| 54 | Formularios de vaca y meta | Botones apilados y «Nueva meta» sin forma de píldora. | Baja | Pequeño | Igualar. |

### Tarjetas y Cuentas

| N.º | Pantalla | Qué falta o cambia | Importancia | Tamaño | Recomendación |
|---|---|---|---|---|---|
| 55 | Todas las hojas (pasa en toda la app) | Ninguna hoja tiene la X de «Cerrar» ni la rayita para arrastrar; el fondo es blanco y no el de la página. | Media | Mediano | Igualar una sola vez en una pieza común. Apagar el arrastre solo mientras guarda. |
| 56 | Hoja Nueva/Editar cuenta | «Atrás» y «Siguiente/Guardar» van apilados. Se hizo por la letra grande, que ya tiene tope. | Media | Pequeño | Igualar. |
| 57 | Hoja Agregar/Editar tarjeta | Botones apilados y «Cancelar» sin borde. | Media | Pequeño | Igualar. |
| 58 | Hoja Nueva/Editar cuenta | «¿Quién debe?» y «¿Cada cuánto?» son barra segmentada (queda apretada) en vez de pastillas. | Baja | Pequeño | Igualar con las pastillas que ya existen. |
| 59 | Detalle de tarjeta › Compras y pagos | «Eliminar pago» queda abajo a la izquierda, no debajo del monto. | Baja | Pequeño | Igualar. |
| 60 | Lista de Tarjetas | La app muestra el título «Tarjetas»; la web en celular lo esconde. | Baja | Pequeño | Decide David. Si se deja, anotarlo como decisión. |
| 61 | Hojas con fecha | La fecha es un enlace violeta, no una caja de campo como las demás. | Baja | Pequeño | Decide David. |
| 62 | Registrar abono / Ya me pagó todo | El monto de la frase de arriba no va en negrita (y en un caso va en gris claro). | Baja | Pequeño | Igualar. |
| 63 | Detalle de tarjeta (error) | La app muestra una pantalla de error con «Reintentar» y «Volver»; la web, una línea roja. | Baja | Pequeño | Decide David. Si se deja, anotarlo en el informe del 5A. |
| 64 | Tarjeta dibujada | Sin sombra, sin letra de máquina en los números y sin animación. | Baja | Pequeño | Igualar al menos sombra y letra. |

### Yo y extras

| N.º | Pantalla | Qué falta o cambia | Importancia | Tamaño | Recomendación |
|---|---|---|---|---|---|
| 65 | Consejos | Falta la tarjeta «Salud financiera» y su hoja «Tu mes en números». Planes promete «Consejos y salud financiera». | Alta | Grande | Decide David. Se recomienda portarla; si no, quitar «salud financiera» de Planes. |
| 66 | Consejos (primera semana) | Sin consejos de la IA, la app solo dice «Todavía no hay suficiente historial», aunque haya movimientos. La web muestra «tu mes hasta hoy». | Media | Mediano | Decide David. Es lo que ve todo usuario nuevo. |
| 67 | Yo › País | Error: dice la moneda del país nuevo y no la de las cuentas («siguen en dólar estadounidense (COP)»). | Media | Pequeño | Igualar: buscar el nombre por la moneda. |
| 68 | Yo › Mis categorías | Sin íconos en la lista y sin poder elegir ícono y color al crear. | Media | Grande | Decide David (ver 20: afecta a toda la app). |
| 69 | Exportar (vista previa) | Una sola vista previa para Excel, PDF y CSV; la web muestra una distinta para cada uno. | Media | Mediano | Decide David. Mínimo: la tabla del CSV. |
| 70 | Yo › Mis categorías (fila) | «Eliminar {nombre}» en rojo debajo de cada fila, en vez de una papelera junto al lápiz. | Baja | Pequeño | Igualar. |
| 71 | Yo › ¿Cerrar sesión? | El botón es violeta; en la web es negro. | Baja | Pequeño | Igualar. |
| 72 | Yo › Eliminar cuenta | Falta la papelera del botón y el aviso «Necesitas conexión…». La app salta el primer paso. | Baja | Pequeño | Dejar el paso único; agregar papelera y aviso. |
| 73 | Yo › Tu perfil | Otro color del círculo, botón ancho sin lápiz, no se apaga sin conexión. | Baja | Pequeño | Decide David. Lo más visible es el color del círculo. |
| 74 | Exportar (periodo) | Barra de 4 partes apretada en vez de chips; «Descargar» no se apaga sin conexión. | Baja | Pequeño | Igualar con chips. |
| 75 | Yo › Avisos y recordatorios | La fila dice «Avisos y recordatorios», pero solo queda «Pago de tarjetas». | Baja | Pequeño | Elegir el texto: dejarlo o explicar que los diarios llegan solo en la web. |

### Entrada

| N.º | Pantalla | Qué falta o cambia | Importancia | Tamaño | Recomendación |
|---|---|---|---|---|---|
| 76 | Barra de pestañas en subpantallas (Mi plata, Metas, Presupuestos, Tarjetas, Cuentas, etc.) | En la web la barra de abajo sigue visible; en la app esas pantallas se abren encima, sin barra, y hay que volver para anotar. | Alta | Mediano | Igualar. La razón era que Planear no existía; ya existe. Si David prefiere dejarlo, anotarlo. |
| 77 | Tutorial de la primera vez | En la app solo se abre solo en la demo; una persona real no lo ve. | Alta | Pequeño | Decide David. Se recomienda encenderlo: es una línea. |
| 78 | Iniciar sesión / Crear cuenta › Google | El botón está apagado con «Próximamente». | Alta | Grande | **Hecho en Android (1-dic-2026):** cliente «Rinde Android» en Google Cloud y `GOOGLE_SERVER_CLIENT_ID` al compilar (ver README). Probado en un teléfono real contra producción: entra a la cuenta existente. Falta iOS y la SHA-1 de Google Play. |
| 79 | Aviso de conexión en todas las pantallas | Falta la franja «Sin conexión / sincronizando / no se pudieron enviar». | Media | Mediano | Igualar, al menos en las 4 pestañas. |
| 80 | Enlaces del correo (confirmar, contraseña nueva) | El enlace abre la web y nadie le dice a la persona que vuelva a la app. | Media | Pequeño | Decide David: sumar «Después vuelve a Rinde e inicia sesión» (texto nuevo). |
| 81 | Final de la bienvenida («¡Listo!») | La celebración sale también al tocar «Ahora no» u Omitir. | Baja | Pequeño | Dejar la celebración al terminar; con «Ahora no» y Omitir, ir directo al Inicio. |
| 82 | Bienvenida › Saldo y Pagos | La frase de debajo del título va en caja violeta, no como texto gris normal. | Baja | Pequeño | Igualar. |
| 83 | Bienvenida › escena 5 (WhatsApp) | Sobra «Se activa por cuenta: pídelo en Cuenta.», y la pestaña se llama «Yo». | Baja | Pequeño | Decide David. Si se deja, que diga «en Yo». |
| 84 | Aceptar términos | Ícono de escudo de alerta en vez de documento; pantalla completa en vez de hoja. | Baja | Pequeño | Cambiar el ícono; la pantalla completa puede quedarse. |
| 85 | Error general y página no encontrada | No existen: sale la caja gris de Flutter o un error en inglés. | Baja | Pequeño | Igualar con «Algo salió mal» + «Ir al inicio». |
| 86 | Iniciar sesión › «Reenviar enlace» | Botón con espera de 60 s en vez de enlace inmediato. | Baja | Pequeño | Dejar: cuida el límite de reenvíos. |
| 87 | «Confirma tu correo» / «Revisa tu correo» | El aviso del reenvío sale arriba del botón y en recuadro de color. | Baja | Pequeño | Decide David (detalle menor). |
| 88 | Primera pantalla sin sesión | La app abre su pantalla violeta propia y no la landing. | Baja | Pequeño | Dejar: una landing no sirve en una app de tienda. |

## 3. Lo que se dejó distinto a propósito

- La app no se instala como PWA, así que no hay botón «Instalar». Desde el 30-nov tiene avisos push (Firebase) y sus propios «Recordatorios diarios» en Yo › Avisos y recordatorios (con la zona horaria del país; la web usa la del teléfono). El permiso lo pide el sistema al entrar al Inicio, así que no hay «Notificaciones en este dispositivo».
- No hay atajo de Apple Pay ni «Conectar mi iPhone».
- La letra tiene tope en 1,0 y los accesos van de a dos por fila.
- Los gastos van en rojo con «−» y Mi plata conserva sus colores propios, como se decidió.
