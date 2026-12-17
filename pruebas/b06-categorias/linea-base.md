# B06-1 — Línea base de categorías

> **Medición completa** de los 213 casos: palabras clave (Julián) e IA y servidor completo (David, con su clave), todo el 17-dic-2026.

| Dato | Valor |
|---|---|
| Fecha | 17-dic-2026. La corrida de IA empezó a las 13:16 (hora de Colombia) |
| Commit de fintrack medido | `7aff502bd116f3cba17d3668827a1b1dfe718205` (`develop`, copia sin cambios locales) |
| Commit de congelación de `casos.csv` | `6c95e00c91ef16e38203deb04d986349233761a8` |
| SHA-256 de `casos.csv` (calculado con los saltos de línea normalizados a LF: igual en Windows y Linux) | `40daa2586fcd2e78ea9750633d89bd48bfc03963628207d5cb4d8eee5f10ef9a` |
| Node | v20.20.2 (palabras clave) · v22.23.5 (IA) |
| Proveedor y modelo de IA | `gemini` · `gemini-flash-lite-latest`, el modelo de producción (David lo confirmó en Render) |
| Corrida de IA | Un solo tramo, 7 s de pausa, 0 fallos técnicos y ningún reintento |
| Casos | 213: 165 de gasto y 48 de ingreso |

## Cómo leer estas cifras
- Los casos son **inventados** y están **balanceados por categoría dentro de cada tipo de movimiento**: 15 por categoría de gasto y 12 por categoría de ingreso. **No representan la frecuencia real de uso de Rinde**: un estudiante anota mucho más comida que tecnología. Por eso la cifra global no es la precisión que vería un usuario.
- **La referencia principal es la tabla por categoría.**
- Para comparar mejoras (B06-2), se usan los mismos casos y se cuenta caso por caso qué mejora y qué empeora (`--modo comparar`). La referencia que B06-2 debe igualar o superar es el **servidor completo**.

## Las tres cifras
| Cifra | Resultado |
|---|---|
| Palabras clave (`guessByKeyword`) | **46 de 213 (21,6 %)**. Sin respuesta: 166 (77,9 %). Errores: 1. Cuando responde, acierta el 97,9 % |
| IA pura: aciertos sobre los 213 casos, contando los fallos | **201 de 213 (94,4 %)** |
| IA pura: precisión sobre respuestas válidas · cobertura | 95,7 % (201 de 210) · 98,6 % (210 de 213) |
| Servidor completo (`suggestCategory`) | **201 de 213 (94,4 %)**. Es la referencia de B06-2 |
| Sin clasificar (servidor completo) | 2 de 213 (0,9 %) |

Fallos de IA: 0 técnicos, 3 respuestas fuera del catálogo y 0 errores de ejecución. Como no hubo reintento, el primer intento es el resultado final.

Reproducibilidad: la medición de palabras clave dio `resultados-palabras.csv` idéntico en cada corrida con el mismo commit y los mismos casos. La de IA se corrió una sola vez y no se repite. Sus cifras y sus tablas se recalcularon fila por fila desde las respuestas originales, aparte del resumen del script, y coinciden.

## Por categoría (referencia principal)
Aciertos sobre los casos de cada categoría.

| Categoría | Casos | Palabras clave | IA pura | IA: válidas | Servidor completo | Sin clasificar |
|---|---|---|---|---|---|---|
| alimentacion | 15 | 6 (40,0 %) | 15 (100,0 %) | 15 | 15 (100,0 %) | 0 |
| transporte | 15 | 9 (60,0 %) | 15 (100,0 %) | 15 | 15 (100,0 %) | 0 |
| vivienda | 15 | 2 (13,3 %) | 14 (93,3 %) | 15 | 14 (93,3 %) | 0 |
| servicios_publicos | 15 | 5 (33,3 %) | 14 (93,3 %) | 15 | 14 (93,3 %) | 0 |
| salud | 15 | 4 (26,7 %) | 15 (100,0 %) | 15 | 15 (100,0 %) | 0 |
| educacion | 15 | 6 (40,0 %) | 15 (100,0 %) | 15 | 15 (100,0 %) | 0 |
| entretenimiento | 15 | 5 (33,3 %) | 15 (100,0 %) | 15 | 15 (100,0 %) | 0 |
| ropa_accesorios | 15 | 5 (33,3 %) | 14 (93,3 %) | 14 | 14 (93,3 %) | 0 |
| tecnologia | 15 | 0 (0,0 %) | 15 (100,0 %) | 15 | 15 (100,0 %) | 0 |
| ahorro_inversion | 15 | 0 (0,0 %) | 15 (100,0 %) | 15 | 15 (100,0 %) | 0 |
| otros | 15 | 0 (0,0 %) | 10 (66,7 %) | 15 | 10 (66,7 %) | 0 |
| salario | 12 | 3 (25,0 %) | 11 (91,7 %) | 12 | 11 (91,7 %) | 0 |
| freelance | 12 | 1 (8,3 %) | 11 (91,7 %) | 11 | 11 (91,7 %) | 1 |
| inversion_rendimientos | 12 | 0 (0,0 %) | 12 (100,0 %) | 12 | 12 (100,0 %) | 0 |
| otros_ingresos | 12 | 0 (0,0 %) | 10 (83,3 %) | 11 | 10 (83,3 %) | 1 |

## Por tipo de movimiento
| Tipo | Casos | Palabras clave | IA pura | IA: válidas | Servidor completo | Sin clasificar |
|---|---|---|---|---|---|---|
| gasto | 165 | 42 (25,5 %) | 157 (95,2 %) | 164 | 157 (95,2 %) | 0 |
| ingreso | 48 | 4 (8,3 %) | 44 (91,7 %) | 46 | 44 (91,7 %) | 2 |

## Por estilo de escritura
`directa` («almuerzo»), `jerga` («corrientazo»), `marca` («Juan Valdez»), `error` («almzo 12k»), `contexto` (una palabra ambigua que el resto de la frase aclara).

| Estilo | Casos | Palabras clave | IA pura | IA: válidas | Servidor completo | Sin clasificar |
|---|---|---|---|---|---|---|
| directa | 56 | 29 (51,8 %) | 55 (98,2 %) | 56 | 55 (98,2 %) | 0 |
| jerga | 60 | 3 (5,0 %) | 53 (88,3 %) | 57 | 53 (88,3 %) | 2 |
| marca | 36 | 4 (11,1 %) | 35 (97,2 %) | 36 | 35 (97,2 %) | 0 |
| error | 30 | 5 (16,7 %) | 27 (90,0 %) | 30 | 27 (90,0 %) | 0 |
| contexto | 31 | 5 (16,1 %) | 31 (100,0 %) | 31 | 31 (100,0 %) | 0 |

## Lo que muestran las palabras clave
- Casi nunca se equivocan, pero casi nunca responden: aciertan el 97,9 % de las veces que responden y no responden en 166 de 213 casos.
- Funcionan con la palabra común (`directa`) y casi nada con jerga, marcas, errores de escritura o contexto.
- Cinco categorías no aciertan ningún caso: `tecnologia`, `ahorro_inversion` y `otros` (gasto), e `inversion_rendimientos` y `otros_ingresos` (ingreso).
- 51 casos tienen al menos una palabra que el diccionario reconoce (de cualquier tipo).
- Único error: G-ROP-07 «un buso» → `transporte`. Al quitar la última letra para los plurales, «buso» queda «bus».
- Al quitar las tildes, «papá» queda «papa», que el diccionario reconoce como comida. En este conjunto no causó errores porque aparece en un ingreso (I-OIN-04). Pero un gasto como «le mandé plata a mi papá», que no está en el conjunto, sale `alimentacion` (comprobado con `guessByKeyword`).

## Lo que muestran la IA y el servidor completo
- La IA sostiene el resultado: acierta 201 casos y las palabras clave solas, 46. Si la IA no responde, el servidor queda con las palabras clave.
- En esta corrida el respaldo actuó en los 3 casos en que la IA respondió fuera del catálogo y no sumó ningún acierto: en 2 no encontró nada y en 1 se equivocó («un buso»). Por eso la IA pura y el servidor completo dan la misma cifra.
- La categoría más débil es `otros`: 10 de 15. Son 5 de los 12 fallos.
- Ningún caso que aciertan las palabras clave lo falla el servidor completo.

Los 12 fallos del servidor completo:

| Caso | Descripción | Esperada | Respuesta original de la IA | Resultado del servidor |
|---|---|---|---|---|
| G-VIV-02 | administración del conjunto | `vivienda` | `otros` | `otros` |
| G-SER-07 | recarga de datos del cel | `servicios_publicos` | `tecnologia` | `tecnologia` |
| G-ROP-07 | un buso | `ropa_accesorios` | `ropa_` | `transporte` (respaldo) |
| G-OTR-05 | vaca para el regalo de la profe | `otros` | `educacion` | `educacion` |
| G-OTR-07 | concentrado para la perra | `otros` | `alimentacion` | `alimentacion` |
| G-OTR-11 | envío por Servientrega | `otros` | `transporte` | `transporte` |
| G-OTR-12 | regalo cumple 40k | `otros` | `entretenimiento` | `entretenimiento` |
| G-OTR-13 | veterinria del gato 80mil | `otros` | `salud` | `salud` |
| I-SAL-05 | lo de los turnos en el restaurante | `salario` | `freelance` | `freelance` |
| I-FRE-05 | lo del trabajito de la página web | `freelance` | `freel` | sin clasificar |
| I-OIN-04 | lo que me giró mi papá | `otros_ingresos` | `otros_ingressos` | sin clasificar |
| I-OIN-09 | mesad dic 300k | `otros_ingresos` | `salario` | `salario` |

## El origen «ia» cuando decide el respaldo
Cuando la IA no está disponible o responde algo fuera del catálogo, `suggestCategory` usa las palabras clave y **devuelve `source: 'ia'` igual** (`backend/src/services/categorization.service.js`, función `fallback`). Por eso el origen guardado no dice si clasificó la IA o el respaldo. Esta medición no cambia el servidor: mide la IA aparte y cuenta cuántos casos el servidor marcó como «ia» aunque decidieron las palabras clave. En esta corrida pasó en **1 caso**: G-ROP-07 «un buso». La IA respondió `ropa_`, que no está en el catálogo; las palabras clave dijeron `transporte` y el servidor lo devolvió con origen `ia`.

## Hallazgos para B06-2a
| Hallazgo | Evidencia | Qué deja ver |
|---|---|---|
| «buso» se lee como «bus» | G-ROP-07: `transporte` en vez de `ropa_accesorios` | Quitar la última letra para los plurales confunde palabras distintas |
| «papá» se lee como «papa» | Con `guessByKeyword`, «le mandé plata a mi papá» sale `alimentacion` (frase fuera del conjunto) | Quitar las tildes junta palabras distintas |
| Respuestas incompletas de la IA | `ropa_` (G-ROP-07) y `freel` (I-FRE-05) | Son el comienzo de una clave válida. El servidor las descarta, como está escrito hoy. La causa no se midió |
| Respuesta mal escrita de la IA | `otros_ingressos` (I-OIN-04) | Parecida a la clave válida, pero fuera del catálogo |
| `otros` es la categoría más débil | 5 fallos de 15: regalo para la profe → `educacion`; concentrado para la perra → `alimentacion`; envío → `transporte`; regalo de cumpleaños → `entretenimiento`; veterinaria → `salud` | La IA prefiere una categoría cercana antes que `otros`. La regla de que regalos, mascotas y envíos van en `otros` no está en lo que recibe |

Son hallazgos, no cambios: esta medición no modifica el categorizador ni el servidor.

## Fallos de las palabras clave, para B06-2a
167 casos: 166 sin respuesta y 1 error. Agrupados por categoría esperada; «→» marca la categoría equivocada. Los 12 fallos del servidor completo están arriba, en «Lo que muestran la IA y el servidor completo».

- **alimentacion** (9): G-ALI-05 «corrientazo donde doña Gloria»; G-ALI-06 «tinto con pandebono»; G-ALI-07 «mecato para la clase»; G-ALI-08 «fritanga del viernes»; G-ALI-09 «Frisby»; G-ALI-10 «mercadito en el D1»; G-ALI-11 «Juan Valdez»; G-ALI-12 «almzo 12k»; G-ALI-15 «pedí algo de comer por la app».
- **transporte** (6): G-TRA-05 «transmi ida y vuelta»; G-TRA-08 «le pagué la carrera al de la moto»; G-TRA-10 «recarga tarjeta TuLlave»; G-TRA-11 «Picap»; G-TRA-13 «gsolina 20mil»; G-TRA-14 «tanqueada para el paseo».
- **vivienda** (13): G-VIV-02 «administración del conjunto»; G-VIV-03 «pago a la inmobiliaria del apartamento»; G-VIV-04 «reparación de la ducha del apartamento»; G-VIV-05 «lo de la pieza este mes»; G-VIV-06 «le pagué a la casera»; G-VIV-07 «residencia universitaria del mes»; G-VIV-08 «mi parte del apto»; G-VIV-09 «la mensualidad del cuarto»; G-VIV-10 «el canon de diciembre»; G-VIV-11 «arriend0 dic 650k»; G-VIV-12 «admon dic 90mil»; G-VIV-13 «cuota que le pago a mi tía por vivir con ella»; G-VIV-15 «cerrajero para la puerta del apto».
- **servicios_publicos** (10): G-SER-05 «los servicios del apto»; G-SER-06 «mi parte de los recibos»; G-SER-07 «recarga de datos del cel»; G-SER-08 «el plan del celular»; G-SER-09 «factura Codensa»; G-SER-10 «Vanti»; G-SER-11 «plan Claro»; G-SER-13 «intrnet dic»; G-SER-14 «lo del wifi que compartimos con el roomie»; G-SER-15 «pago a la empresa de aseo».
- **salud** (11): G-SLD-02 «cita médica»; G-SLD-05 «pastillas para la gripa»; G-SLD-06 «cuota moderadora»; G-SLD-07 «gotas para los ojos»; G-SLD-08 «el gym del mes»; G-SLD-09 «fórmula reclamada en Cruz Verde»; G-SLD-10 «mensualidad de Bodytech»; G-SLD-12 «ibuprofeno x10 6k»; G-SLD-13 «consulta psico 60mil»; G-SLD-14 «examen de sangre en el laboratorio»; G-SLD-15 «lentes formulados por el optómetra».
- **educacion** (9): G-EDU-05 «copias para el parcial»; G-EDU-06 «impresión del trabajo final»; G-EDU-07 «materiales de la maqueta»; G-EDU-08 «derechos de grado»; G-EDU-09 «Platzi»; G-EDU-10 «Coursera»; G-EDU-11 «cuadernos en Panamericana»; G-EDU-12 «fotocop 3k»; G-EDU-14 «clase particular de cálculo».
- **entretenimiento** (10): G-ENT-03 «boleta del concierto»; G-ENT-04 «un videojuego»; G-ENT-05 «polas con los parceros»; G-ENT-06 «rumba del viernes»; G-ENT-07 «aguardiente para la farra»; G-ENT-08 «cover de la disco»; G-ENT-11 «juego en Steam»; G-ENT-13 «conciert0 entrada»; G-ENT-14 «boleta para el partido de Millos»; G-ENT-15 «plan de bolos con los del salón».
- **ropa_accesorios** (10): G-ROP-04 «chaqueta para el frío»; G-ROP-06 «la pinta para el grado»; G-ROP-07 «un buso» → transporte; G-ROP-08 «unas chanclas»; G-ROP-09 «Koaj»; G-ROP-10 «Arturo Calle»; G-ROP-11 «Adidas»; G-ROP-12 «jean 80mil»; G-ROP-13 «tnis nuevos»; G-ROP-15 «gorra que compré en el centro».
- **tecnologia** (15): G-TEC-01 «audífonos»; G-TEC-02 «cargador del celular»; G-TEC-03 «mouse para el portátil»; G-TEC-04 «memoria USB»; G-TEC-05 «pantalla del cel que se me rompió»; G-TEC-06 «forro pal cel»; G-TEC-07 «formatear el pc»; G-TEC-08 «una memoria de 64 gigas»; G-TEC-09 «teclado en Ktronix»; G-TEC-10 «iCloud 50 GB»; G-TEC-11 «licencia de Office»; G-TEC-12 «audifonos bt 45k»; G-TEC-13 «cargadr laptop»; G-TEC-14 «batería nueva para el portátil»; G-TEC-15 «soporte para el portátil».
- **ahorro_inversion** (15): G-AHO-01 «ahorro del mes»; G-AHO-02 «abrir un CDT»; G-AHO-03 «aporte a mi meta de ahorro»; G-AHO-04 «inversión en acciones»; G-AHO-05 «plata para la alcancía»; G-AHO-06 «aporte a la natillera»; G-AHO-07 «cadena de ahorro del salón»; G-AHO-08 «lo que guardé para el viaje de fin de año»; G-AHO-09 «cajita Nu»; G-AHO-10 «compra de acciones en Trii»; G-AHO-11 «bolsillo Nequi»; G-AHO-12 «ahorro 50k dic»; G-AHO-13 «cdt 3 meses»; G-AHO-14 «pasé plata a la cuenta de ahorros»; G-AHO-15 «aporte a la meta del portátil».
- **otros** (15): G-OTR-01 «regalo de cumpleaños para mi mamá»; G-OTR-02 «corte en la peluquería»; G-OTR-03 «donación a la fundación»; G-OTR-04 «comisión del banco»; G-OTR-05 «vaca para el regalo de la profe»; G-OTR-06 «motilada donde el barbero»; G-OTR-07 «concentrado para la perra»; G-OTR-08 «limosna en la misa»; G-OTR-09 «la vuelta de la notaría»; G-OTR-10 «lo del trámite del pasaporte»; G-OTR-11 «envío por Servientrega»; G-OTR-12 «regalo cumple 40k»; G-OTR-13 «veterinria del gato 80mil»; G-OTR-14 «multa de la biblioteca por entregar tarde»; G-OTR-15 «flores para el día de la madre».
- **salario** (9): I-SAL-04 «me pagaron en el trabajo»; I-SAL-05 «lo de los turnos en el restaurante»; I-SAL-06 «pago del medio tiempo»; I-SAL-07 «pago de mi trabajo de mesera en Crepes & Waffles»; I-SAL-08 «Teleperformance pago mensual»; I-SAL-09 «salrio dic 1.4M»; I-SAL-10 «qncena 650k»; I-SAL-11 «prima de diciembre»; I-SAL-12 «pago de las horas extra».
- **freelance** (11): I-FRE-02 «diseño de un logo para un cliente»; I-FRE-03 «clases particulares que di»; I-FRE-04 «me pagaron el camello del video»; I-FRE-05 «lo del trabajito de la página web»; I-FRE-06 «la vuelta de las fotos del matrimonio»; I-FRE-07 «pago de Fiverr»; I-FRE-08 «proyecto en Workana»; I-FRE-09 «logo cliente 150k»; I-FRE-10 «frelance web 300mil»; I-FRE-11 «me pagaron por arreglar el computador de la vecina»; I-FRE-12 «le di formato al trabajo de grado de una compañera».
- **inversion_rendimientos** (12): I-INV-01 «intereses de la cuenta de ahorros»; I-INV-02 «rendimientos del CDT»; I-INV-03 «dividendos»; I-INV-04 «lo que me dio la cajita»; I-INV-05 «ganancia de las acciones»; I-INV-06 «lo que rentó la plata guardada»; I-INV-07 «intereses Nu»; I-INV-08 «ganancia en Trii»; I-INV-09 «rend cdt 12k»; I-INV-10 «interes ahorros dic»; I-INV-11 «me llegó la rentabilidad del fondo»; I-INV-12 «la plata que generó el fondo de inversión».
- **otros_ingresos** (12): I-OIN-01 «mesada»; I-OIN-02 «regalo de cumpleaños en plata»; I-OIN-03 «regalo de navidad en plata»; I-OIN-04 «lo que me giró mi papá»; I-OIN-05 «la platica que me dio la abuela»; I-OIN-06 «lo que me pagaron por la ropa que vendí»; I-OIN-07 «Nequi que me mandó mi mamá para la semana»; I-OIN-08 «Daviplata que me regaló mi tío»; I-OIN-09 «mesad dic 300k»; I-OIN-10 «vendi mis libro viejos 40k»; I-OIN-11 «vendí el celular viejo»; I-OIN-12 «premio de la rifa del salón».

## Límites
- Casos sintéticos y balanceados (ver arriba).
- La IA puede variar algo entre corridas aunque se llame con temperatura 0. Se midió una sola corrida.
- **La versión exacta del modelo no quedó registrada.** `gemini-flash-lite-latest` es un alias que el proveedor puede mover a otra versión. La respuesta de Gemini trae `modelVersion`, pero el cliente del servidor no lo entrega y el script no lo guarda.
- **`fecha_ultima_llamada` del resumen no es la hora de la última llamada:** es la hora en que empezó el último tramo. Como hubo un solo tramo, es igual a `fecha_primera_llamada` (18:16:49 UTC). La hora en que terminó la corrida no quedó guardada; la unión se hizo a las 18:53:58 UTC.
- Correcciones de etiquetas después de medir: ninguna. Si las hay, se anotan aquí y se vuelve a medir todo.

## Cómo se midió
Ver [README.md](README.md). Todo con fintrack en `7aff502`:
```
node medir.mjs --modo palabras --fintrack <copia de fintrack>
node --env-file=<copia de fintrack>/backend/.env medir.mjs --modo ia --fintrack <copia de fintrack>
node medir.mjs --modo unir --fintrack <copia de fintrack>
```
Las respuestas originales de la IA, una por caso, están en `resultados/ia/`.
