# B06-1 — Línea base de categorías

Mide cuántas descripciones clasifica bien **hoy** el servidor de fintrack, sin cambiarlo. El informe es [linea-base.md](linea-base.md).

| Archivo | Qué es |
|---|---|
| `casos.csv` | 213 casos inventados: 165 de gasto (15 por categoría) y 48 de ingreso (12 por categoría). Columnas `id,descripcion,tipo,categoria_esperada,estilo` |
| `medir.mjs` | El script. Usa el código real de una copia de fintrack |
| `medir.test.mjs` | Pruebas del script con una IA simulada |
| `resultados/` | Salidas de cada corrida |

**Estilo** de cada descripción: `directa` («almuerzo»), `jerga` («corrientazo»), `marca` («Juan Valdez»), `error` («almzo 12k») o `contexto` (una palabra ambigua que el resto de la frase aclara).

## Medición de B06-1 (17-dic-2026)
| Dato | Valor |
|---|---|
| fintrack medido | `develop` en `7aff502bd116f3cba17d3668827a1b1dfe718205`, sin cambios locales |
| `casos.csv` congelado en | `6c95e00c91ef16e38203deb04d986349233761a8` |
| SHA-256 de `casos.csv` (LF) | `40daa2586fcd2e78ea9750633d89bd48bfc03963628207d5cb4d8eee5f10ef9a` |

La capa de IA se corrió con **ese mismo commit de fintrack**, para que las tres cifras midan el mismo servidor. La corrió David el 17-dic con `gemini-flash-lite-latest`, el modelo de producción: 213 de 213 casos, sin fallos técnicos ni reintento. **No se repite:** es la línea base contra la que se compara B06-2.

## Antes de medir
1. Copia de fintrack en el commit que se va a medir, con `npm ci` en `backend/`.
2. `casos.csv` **con commit y sin cambios**. El script se niega a medir si no está congelado, y guarda ese commit en el resultado. El hash se calcula con saltos de línea LF, así que da lo mismo en Windows que en Linux.
3. Comprobar el formato:
   ```
   node medir.mjs --modo validar --fintrack <ruta a fintrack>
   ```

## Palabras clave (sin clave ni red)
```
node medir.mjs --modo palabras --fintrack <ruta a fintrack>
```
Escribe `resultados/resultados-palabras.csv` y `resultados/resumen-palabras.json`. Dos corridas dan lo mismo.

## IA (la corre David con su clave)
La clave se queda en `backend/.env` de su copia de fintrack. El script no la lee, no la imprime y no la guarda: la usa el servidor.

1. **Primera pasada**, con una pausa de 7 s entre llamadas (213 casos ≈ 25 a 30 min):
   ```
   node --env-file=<ruta a fintrack>/backend/.env medir.mjs --modo ia --fintrack <ruta a fintrack>
   ```
   Si hay que partirla por el límite diario, se hace por tramos sin repetir casos, por ejemplo `--desde 1 --hasta 107` y otro día `--desde 108 --hasta 213`, con la misma copia de fintrack y el mismo modelo. El script se niega a mezclar tramos de otra medición.
2. **Un solo reintento**, solo si hubo fallos técnicos (`AI_UNAVAILABLE`: red, tiempo agotado o cuota). Repite **todos** esos casos y ninguno más; no repite respuestas fuera del catálogo ni respuestas equivocadas:
   ```
   node --env-file=<ruta a fintrack>/backend/.env medir.mjs --modo ia --fintrack <ruta a fintrack> --reintento
   ```
3. **Unir**:
   ```
   node medir.mjs --modo unir --fintrack <ruta a fintrack>
   ```
   Escribe `resultados/resultados-ia.csv` y `resultados/resumen-ia.json`. Si falta algún caso, los archivos se llaman `*-PARCIAL.*` y no son la medición completa. El resumen guarda el commit de fintrack **medido**, el modelo, las fechas, el hash y el commit de `casos.csv`, y por separado el primer intento y el resultado con el reintento.
4. David pasa la carpeta `resultados/` (sin `.env`).

## Qué mide
| Cifra | Cómo |
|---|---|
| Palabras clave | `guessByKeyword` |
| IA pura | `completeText` real, envuelto para guardar la respuesta completa. **Cifra principal: aciertos sobre los 213 casos, contando los fallos.** Junto a ella, la precisión sobre las respuestas válidas y la cobertura |
| Servidor completo | `suggestCategory`, lo que hoy guarda el servidor. **Es la referencia que B06-2 debe igualar o superar** |

Fallos de IA, cada uno aparte: técnicos (`tecnica`), respuestas fuera del catálogo (`fuera_catalogo`) y errores inesperados de ejecución (`error_ejecucion`), que no son respuestas y se revisan.

Para saber si la respuesta de la IA era válida, el script le vuelve a pasar la respuesta guardada al mismo categorizador, con la descripción vacía. Así decide la normalización del propio servidor, sin copiarla y sin otra llamada a la IA.

## Comparar con B06-2
Con los **mismos casos**, caso por caso:
```
node medir.mjs --modo comparar --antes <resultados-ia.csv de B06-1> --despues <resultados-ia.csv de B06-2>
```
Por defecto compara la columna `resultado` (servidor completo). Dice qué casos mejoran, empeoran o quedan igual.

## Pruebas del script
```
FINTRACK=<ruta a fintrack> node --test medir.test.mjs
```
No llaman a ninguna IA ni usan claves.
