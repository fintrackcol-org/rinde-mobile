// B06-1 — Línea base de categorías: cuántas descripciones clasifica bien hoy el servidor.
//
// Mide con el código real de fintrack, sin cambiarlo. Como este archivo vive en rinde-mobile,
// recibe la ruta a una copia de fintrack (igual que tool/export_l10n.mjs), con `npm ci` hecho
// en backend/. Instrucciones paso a paso en README.md.
//
//   node medir.mjs --modo validar   --fintrack <ruta>
//   node medir.mjs --modo palabras  --fintrack <ruta>
//   node --env-file=<ruta>/backend/.env medir.mjs --modo ia --fintrack <ruta> [--desde 1 --hasta 100] [--pausa-ms 7000]
//   node --env-file=<ruta>/backend/.env medir.mjs --modo ia --fintrack <ruta> --reintento
//   node medir.mjs --modo unir      --fintrack <ruta>
//   node medir.mjs --modo comparar  --antes <resultados.csv> --despues <resultados.csv> [--campo resultado]
//
// Tres cifras (David, 16 y 17-dic-2026):
//   1. Palabras clave: guessByKeyword. Sin red ni clave; dos corridas dan lo mismo.
//   2. IA pura: el completeText real, envuelto para guardar la respuesta completa del modelo.
//   3. Servidor completo: suggestCategory, lo que hoy guardaría el servidor. Es la referencia que
//      B06-2 debe igualar o superar.
// Y los fallos de IA, separados: técnicos (AI_UNAVAILABLE), respuestas fuera del catálogo y
// errores inesperados de ejecución (un fallo del script o del servidor, no una respuesta).
//
// Por qué la IA se mide aparte: si la IA falla o responde fuera del catálogo, suggestCategory usa
// las palabras clave y devuelve source 'ia' igual. Con su resultado no se sabe quién clasificó.
//
// La clave de IA nunca se lee, se imprime ni se guarda aquí: la usa el servidor desde su .env.

import { readFile, writeFile, mkdir, readdir, rm } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { join, resolve, dirname, basename } from 'node:path';
import { pathToFileURL, fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const HERE = dirname(fileURLToPath(import.meta.url));
const TYPES = ['gasto', 'ingreso'];
const STYLES = ['directa', 'jerga', 'marca', 'error', 'contexto'];
const CASE_COLUMNS = ['id', 'descripcion', 'tipo', 'categoria_esperada', 'estilo'];
/** Pausa acordada con David entre llamadas a la IA (límite del plan gratuito). */
export const DEFAULT_PAUSE_MS = 7000;
/** Si los fallos técnicos pasan de esto, el resumen avisa. */
const MAX_TECHNICAL_RATE = 0.1;

// ---------------------------------------------------------------------------------------------
// CSV

/**
 * Lee un CSV con comillas dobles (RFC 4180).
 * @param {string} text
 * @returns {{ header: string[], rows: Record<string, string>[] }}
 */
export function parseCsv(text) {
  const records = [];
  let record = [];
  let field = '';
  let quoted = false;
  const src = text.replace(/^﻿/, '');
  for (let i = 0; i < src.length; i++) {
    const c = src[i];
    if (quoted) {
      if (c === '"' && src[i + 1] === '"') {
        field += '"';
        i++;
      } else if (c === '"') {
        quoted = false;
      } else {
        field += c;
      }
    } else if (c === '"') {
      quoted = true;
    } else if (c === ',') {
      record.push(field);
      field = '';
    } else if (c === '\n') {
      record.push(field);
      records.push(record);
      record = [];
      field = '';
    } else if (c !== '\r') {
      field += c;
    }
  }
  if (field !== '' || record.length > 0) {
    record.push(field);
    records.push(record);
  }
  const nonEmpty = records.filter((r) => !(r.length === 1 && r[0].trim() === ''));
  if (nonEmpty.length === 0) return { header: [], rows: [] };
  const header = nonEmpty[0].map((h) => h.trim());
  const rows = nonEmpty.slice(1).map((r, n) => {
    if (r.length !== header.length) {
      throw new Error(`Fila ${n + 2}: tiene ${r.length} columnas y se esperaban ${header.length}`);
    }
    return Object.fromEntries(header.map((h, k) => [h, r[k]]));
  });
  return { header, rows };
}

/**
 * @param {Record<string, unknown>[]} rows
 * @param {string[]} columns
 * @returns {string}
 */
export function toCsv(rows, columns) {
  const cell = (v) => {
    const s = v === null || v === undefined ? '' : String(v);
    return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return [columns.join(','), ...rows.map((r) => columns.map((c) => cell(r[c])).join(','))].join('\n') + '\n';
}

/**
 * SHA-256 del contenido con saltos de línea LF. Así da lo mismo en Windows (git con autocrlf
 * deja CRLF) que en Linux o macOS, y las corridas de Julián y de David citan el mismo hash.
 * @param {string|Buffer} data
 */
export function sha256(data) {
  return createHash('sha256').update(Buffer.from(String(data).replace(/\r\n/g, '\n'), 'utf8')).digest('hex');
}

// ---------------------------------------------------------------------------------------------
// Catálogo y casos

/**
 * Lee las categorías del seed de fintrack (db/init/02_seed_categorias.sql), en vez de copiarlas:
 * si el seed cambia, la medición lo sigue.
 * @param {string} sql
 * @returns {{ key: string, name: string, type: 'gasto'|'ingreso' }[]}
 */
export function readCatalog(sql) {
  const re = /\(\s*\d+\s*,\s*'([a-z_]+)'\s*,\s*'([^']*)'\s*,\s*'(gasto|ingreso)'\s*\)/g;
  const catalog = [...sql.matchAll(re)].map((m) => ({ key: m[1], name: m[2], type: m[3] }));
  const keys = new Set(catalog.map((c) => c.key));
  if (keys.size !== catalog.length) throw new Error('El seed tiene claves repetidas');
  return catalog;
}

/**
 * @param {{ type: string, key: string }[]} catalog
 * @param {string} type
 */
export function keysOf(catalog, type) {
  return new Set(catalog.filter((c) => c.type === type).map((c) => c.key));
}

/**
 * Comprueba los casos antes de medir. Devuelve la lista de errores (vacía si todo está bien).
 * @param {{ header: string[], rows: Record<string, string>[] }} parsed
 * @param {{ key: string, type: string }[]} catalog
 * @returns {string[]}
 */
export function validateCases({ header, rows }, catalog) {
  const errors = [];
  const missing = CASE_COLUMNS.filter((c) => !header.includes(c));
  if (missing.length) return [`Faltan columnas: ${missing.join(', ')}`];
  const ids = new Set();
  const texts = new Map();
  for (const r of rows) {
    const where = `caso ${r.id || '(sin id)'}`;
    if (!r.id) errors.push(`${where}: sin id`);
    else if (ids.has(r.id)) errors.push(`${where}: id repetido`);
    ids.add(r.id);
    const text = (r.descripcion ?? '').trim();
    if (!text) errors.push(`${where}: descripción vacía`);
    const norm = text.toLowerCase();
    if (texts.has(norm)) errors.push(`${where}: misma descripción que ${texts.get(norm)}`);
    texts.set(norm, r.id);
    if (!TYPES.includes(r.tipo)) {
      errors.push(`${where}: tipo «${r.tipo}» no es gasto ni ingreso`);
    } else if (!keysOf(catalog, r.tipo).has(r.categoria_esperada)) {
      errors.push(`${where}: «${r.categoria_esperada}» no es una categoría de ${r.tipo} del seed`);
    }
    if (!STYLES.includes(r.estilo)) errors.push(`${where}: estilo «${r.estilo}» no es válido`);
  }
  return errors;
}

/**
 * Commit en el que quedó congelado casos.csv. Está congelado si git lo sigue y no tiene cambios
 * sin commit: así el informe puede citar el commit exacto de los casos medidos.
 * @param {string} path
 * @returns {{ casos_commit: string|null, casos_congelado: boolean }}
 */
export function casesFreezeInfo(path) {
  try {
    const git = (...a) =>
      execFileSync('git', ['-C', dirname(path), ...a], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
    const file = basename(path);
    const tracked = git('ls-files', '--', file) !== '';
    const dirty = git('status', '--porcelain', '--', file) !== '';
    const commit = tracked ? git('log', '-1', '--format=%H', '--', file) : '';
    return { casos_commit: commit || null, casos_congelado: tracked && !dirty && commit !== '' };
  } catch {
    return { casos_commit: null, casos_congelado: false };
  }
}

// ---------------------------------------------------------------------------------------------
// Servidor

/**
 * Importa el categorizador real desde la copia de fintrack. Importarlo no conecta a la base:
 * el pool de pg solo se crea.
 * @param {string} fintrack
 * @param {{ ai?: boolean }} [opts]
 */
export async function loadServer(fintrack, { ai = false } = {}) {
  const src = join(fintrack, 'backend', 'src');
  const url = (...p) => pathToFileURL(join(src, ...p)).href;
  const categorization = await import(url('services', 'categorization.service.js'));
  const server = {
    createCategorizer: categorization.createCategorizer,
    guessByKeyword: categorization.guessByKeyword,
  };
  if (ai) {
    const client = await import(url('services', 'ai-client.service.js'));
    const { env } = await import(url('config', 'env.js'));
    server.completeText = client.completeText;
    // Solo se guarda si hay clave, nunca su valor.
    server.aiInfo = { proveedor: env.aiProvider, modelo: env.aiModel, clave_presente: Boolean(env.aiApiKey) };
  }
  return server;
}

/** Commit de fintrack medido y si tiene cambios locales en el código o el seed. */
export function fintrackInfo(fintrack) {
  try {
    const git = (...a) =>
      execFileSync('git', ['-C', fintrack, ...a], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
    return {
      fintrack_commit: git('rev-parse', 'HEAD'),
      fintrack_cambios_locales: git('status', '--porcelain', '--', 'backend/src', 'db/init') !== '',
    };
  } catch {
    return { fintrack_commit: null, fintrack_cambios_locales: null };
  }
}

/** Ejecuta fn sin los console.warn del servidor (el script lleva su propio conteo). */
async function quietly(fn) {
  const warn = console.warn;
  console.warn = () => {};
  try {
    return await fn();
  } finally {
    console.warn = warn;
  }
}

// ---------------------------------------------------------------------------------------------
// Cifra 1: palabras clave

/**
 * @param {Record<string, string>[]} cases
 * @param {{ key: string, type: string }[]} catalog
 * @param {(description: string, keys: Set<string>) => string|null} guessByKeyword
 */
export function measureKeywords(cases, catalog, guessByKeyword) {
  const allKeys = new Set(catalog.map((c) => c.key));
  return cases.map((c) => {
    const guess = guessByKeyword(c.descripcion, keysOf(catalog, c.tipo));
    // Palabras de la descripción que el diccionario reconoce (de cualquier tipo), preguntándole a
    // la propia función del servidor palabra por palabra: no se copia el diccionario.
    const recognized = c.descripcion
      .split(/\s+/)
      .map((w) => w.replace(/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/gu, ''))
      .filter((w) => w && guessByKeyword(w, allKeys) !== null);
    return {
      ...pick(c),
      palabras_clave: guess ?? '',
      acierto_palabras: guess === c.categoria_esperada ? 'si' : 'no',
      palabras_reconocidas: [...new Set(recognized)].join(' '),
    };
  });
}

export const KEYWORD_COLUMNS = [...CASE_COLUMNS, 'palabras_clave', 'acierto_palabras', 'palabras_reconocidas'];

/** @param {Record<string, string>[]} rows Salida de measureKeywords. */
export function summarizeKeywords(rows) {
  const stats = (list) => {
    const n = list.length;
    const hits = list.filter((r) => r.palabras_clave === r.categoria_esperada).length;
    const none = list.filter((r) => r.palabras_clave === '').length;
    const answered = n - none;
    return {
      casos: n,
      aciertos: hits,
      sin_respuesta: none,
      errores: answered - hits,
      pct_aciertos: pct(hits, n),
      pct_sin_respuesta: pct(none, n),
      pct_precision_cuando_responde: pct(hits, answered),
    };
  };
  return {
    total: stats(rows),
    por_categoria: groupStats(rows, 'categoria_esperada', stats),
    por_tipo: groupStats(rows, 'tipo', stats),
    por_estilo: groupStats(rows, 'estilo', stats),
    con_palabra_del_diccionario: rows.filter((r) => r.palabras_reconocidas !== '').length,
    fallos: failuresBy(rows, (r) => r.palabras_clave || 'sin_respuesta', 'palabras_clave'),
  };
}

// ---------------------------------------------------------------------------------------------
// Cifras 2 y 3: IA pura y servidor completo

/**
 * Clasifica un caso con la IA real (o una simulada en las pruebas) y separa lo que hizo la IA de
 * lo que hizo el respaldo.
 *
 * Validez de la respuesta: se le vuelve a pasar la respuesta guardada al mismo categorizador del
 * servidor, con la descripción vacía (así las palabras clave no encuentran nada) y sin llamar a la
 * IA. Si sale una categoría, la respuesta era válida y esa es la de la IA. Se usa la normalización
 * real del servidor (normalizeKey) sin copiarla.
 *
 * falla_ia:
 *   ''                la IA respondió con una categoría válida.
 *   'tecnica'         AI_UNAVAILABLE: sin red, tiempo agotado, cuota, error del proveedor.
 *   'fuera_catalogo'  la IA respondió, pero no con una categoría de ese tipo. Es una respuesta real.
 *   'error_ejecucion' error inesperado del script o del servidor. No es una respuesta; se revisa.
 *
 * @param {Record<string, string>} c Caso.
 * @param {{ createCategorizer: Function, completeText: Function, listCategories: Function }} deps
 */
export async function classifyWithAi(c, { createCategorizer, completeText, listCategories }) {
  const call = { raw: null, error: null, calls: 0 };
  const wrapped = async (request) => {
    call.calls++;
    try {
      const text = await completeText(request);
      call.raw = typeof text === 'string' ? text : String(text);
      return text;
    } catch (err) {
      call.error = err?.code ?? err?.name ?? 'ERROR';
      throw err;
    }
  };

  let result = { category: null, source: null };
  let thrown = null;
  try {
    result = await quietly(() =>
      createCategorizer({ listCategories, completeText: wrapped }).suggestCategory({
        description: c.descripcion,
        type: c.tipo,
      }),
    );
  } catch (err) {
    // suggestCategory solo relanza lo que no es AI_UNAVAILABLE.
    thrown = err?.code ?? err?.name ?? 'ERROR';
  }

  let aiCategory = null;
  if (call.error === null && call.raw !== null && thrown === null) {
    const replay = await quietly(() =>
      createCategorizer({ listCategories, completeText: async () => call.raw }).suggestCategory({
        description: '',
        type: c.tipo,
      }),
    );
    aiCategory = replay.category;
  }

  let failure = '';
  if (thrown !== null || (call.error !== null && call.error !== 'AI_UNAVAILABLE')) failure = 'error_ejecucion';
  else if (call.error === 'AI_UNAVAILABLE') failure = 'tecnica';
  else if (call.raw !== null && aiCategory === null) failure = 'fuera_catalogo';

  const category = failure === 'error_ejecucion' ? '' : (result.category ?? '');
  let origin = 'sin_clasificar';
  if (failure === 'error_ejecucion') origin = 'error_ejecucion';
  else if (aiCategory) origin = 'ia';
  else if (category) origin = 'respaldo';

  // Si la IA respondió bien, el servidor tiene que haber guardado esa misma categoría.
  const consistent = !aiCategory || aiCategory === category;

  return {
    ...pick(c),
    ia_respuesta: call.raw ?? '',
    ia_error: call.error ?? thrown ?? '',
    ia_categoria: aiCategory ?? '',
    falla_ia: failure,
    resultado: category,
    resultado_origen_servidor: result.source ?? '',
    origen_real: origin,
    acierto_ia: aiCategory === c.categoria_esperada ? 'si' : 'no',
    acierto_resultado: category === c.categoria_esperada ? 'si' : 'no',
    coherente: consistent ? 'si' : 'no',
    llamadas: call.calls,
  };
}

/** La IA contestó algo (válido o fuera del catálogo): no hubo fallo técnico ni de ejecución. */
export function answered(row) {
  return row.falla_ia === '' || row.falla_ia === 'fuera_catalogo';
}

export const AI_COLUMNS = [
  ...CASE_COLUMNS,
  'ia_respuesta',
  'ia_error',
  'ia_categoria',
  'falla_ia',
  'resultado',
  'resultado_origen_servidor',
  'origen_real',
  'acierto_ia',
  'acierto_resultado',
  'coherente',
  'llamadas',
  'intento',
];

/**
 * @param {{ cases: Record<string, string>[], catalog: object[], createCategorizer: Function, completeText: Function, pauseMs?: number, onProgress?: (i: number, n: number) => void }} opts
 */
export async function runAi({ cases, catalog, createCategorizer, completeText, pauseMs = 0, onProgress }) {
  const listCategories = async () => catalog.map((c) => ({ ...c }));
  const rows = [];
  for (const [i, c] of cases.entries()) {
    rows.push(await classifyWithAi(c, { createCategorizer, completeText, listCategories }));
    onProgress?.(i + 1, cases.length);
    if (pauseMs > 0 && i < cases.length - 1) await new Promise((r) => setTimeout(r, pauseMs));
  }
  return rows;
}

/** @param {Record<string, unknown>[]} rows Salida de classifyWithAi. */
export function summarizeAi(rows) {
  const n = rows.length;
  const count = (f) => rows.filter((r) => r.falla_ia === f).length;
  const technical = count('tecnica');
  const execution = rows.filter((r) => r.falla_ia === 'error_ejecucion');
  const outside = rows.filter((r) => r.falla_ia === 'fuera_catalogo');
  const neverAnswered = n > 0 && !rows.some(answered);

  const notices = [];
  if (execution.length) {
    notices.push(
      `Hubo ${execution.length} errores de ejecución (${execution.map((r) => r.id).join(', ')}): no son respuestas de la IA. Revisarlos antes de usar las cifras.`,
    );
  }
  if (neverAnswered) {
    notices.push('La IA no respondió en ningún caso (¿sin clave o sin red?): no hay cifras de IA.');
  } else if (technical / n > MAX_TECHNICAL_RATE) {
    notices.push(`Hubo ${technical} fallos técnicos de ${n} (más del ${MAX_TECHNICAL_RATE * 100} %).`);
  }
  const incoherent = rows.filter((r) => r.coherente === 'no').map((r) => r.id);
  if (incoherent.length) {
    notices.push(`El servidor guardó otra categoría que la de la IA válida en: ${incoherent.join(', ')}.`);
  }

  // Cifra principal de IA (David, 17-dic): aciertos sobre todos los casos, contando los fallos.
  const aiStats = (list) => {
    const m = list.length;
    const v = list.filter((r) => r.ia_categoria !== '').length;
    const h = list.filter((r) => r.acierto_ia === 'si').length;
    return {
      casos: m,
      validas: v,
      aciertos: h,
      pct_aciertos_sobre_total: neverAnswered ? null : pct(h, m),
      pct_precision_sobre_validas: neverAnswered ? null : pct(h, v),
      pct_cobertura: neverAnswered ? null : pct(v, m),
    };
  };
  const fullStats = (list) => {
    const m = list.length;
    const h = list.filter((r) => r.acierto_resultado === 'si').length;
    const none = list.filter((r) => r.origen_real === 'sin_clasificar').length;
    return { casos: m, aciertos: h, sin_clasificar: none, pct_aciertos: pct(h, m), pct_sin_clasificar: pct(none, m) };
  };

  return {
    avisos: notices,
    ia_pura: {
      total: aiStats(rows),
      por_categoria: groupStats(rows, 'categoria_esperada', aiStats),
      por_tipo: groupStats(rows, 'tipo', aiStats),
      por_estilo: groupStats(rows, 'estilo', aiStats),
    },
    servidor_completo: {
      total: fullStats(rows),
      por_categoria: groupStats(rows, 'categoria_esperada', fullStats),
      por_tipo: groupStats(rows, 'tipo', fullStats),
      por_estilo: groupStats(rows, 'estilo', fullStats),
      origen_real: {
        ia: rows.filter((r) => r.origen_real === 'ia').length,
        respaldo: rows.filter((r) => r.origen_real === 'respaldo').length,
        sin_clasificar: rows.filter((r) => r.origen_real === 'sin_clasificar').length,
        error_ejecucion: execution.length,
      },
      // El problema que documenta linea-base.md: el servidor dice 'ia' aunque decidió el respaldo.
      respaldo_marcado_como_ia: rows.filter(
        (r) => r.origen_real === 'respaldo' && r.resultado_origen_servidor === 'ia',
      ).length,
    },
    fallos_ia: {
      tecnicos: technical,
      fuera_catalogo: outside.length,
      errores_ejecucion: execution.length,
      respuestas_fuera_catalogo: outside.map((r) => ({ id: r.id, respuesta: r.ia_respuesta })),
    },
    fallos_ia_por_categoria: failuresBy(
      rows.filter((r) => r.ia_categoria !== ''),
      (r) => r.ia_categoria,
      'ia_categoria',
    ),
  };
}

// ---------------------------------------------------------------------------------------------
// Tramos y reintento
//
// La corrida de IA puede hacerse por tramos (--desde/--hasta). Después se permite **un solo**
// reintento, que repite **todos** los casos con fallo técnico del primer intento y ningún otro:
// ni respuestas fuera del catálogo ni respuestas válidas equivocadas. Así no se puede elegir qué
// repetir ni repetir hasta que salga mejor. El primer intento se conserva aparte.

const SAME_RUN = ['casos_sha256', 'casos_commit', 'fintrack_commit', 'fintrack_cambios_locales', 'proveedor', 'modelo'];

/** Casos que el reintento debe repetir: todos los de fallo técnico en los tramos originales. */
export function technicalFailures(tramos) {
  return tramos
    .filter((t) => t.meta.intento === 'original')
    .flatMap((t) => t.filas.filter((f) => f.falla_ia === 'tecnica').map((f) => f.id));
}

/**
 * Junta los tramos de una corrida de IA y comprueba que son de la misma medición.
 * @param {{ meta: Record<string, unknown>, filas: Record<string, unknown>[] }[]} tramos
 * @param {{ ids: string[], casos_sha256: string }} expected
 */
export function mergeTramos(tramos, expected) {
  const errors = [];
  if (tramos.length === 0) errors.push('No hay tramos.');
  for (const t of tramos) {
    for (const k of SAME_RUN) {
      const want = k === 'casos_sha256' ? expected.casos_sha256 : tramos[0].meta[k];
      if (t.meta[k] !== want) errors.push(`Tramo ${t.meta.archivo ?? '?'}: ${k} distinto (${t.meta[k]} ≠ ${want}).`);
    }
  }
  const known = new Set(expected.ids);
  const first = new Map();
  for (const t of tramos.filter((x) => x.meta.intento === 'original')) {
    for (const f of t.filas) {
      if (!known.has(f.id)) errors.push(`Caso ${f.id} no está en casos.csv.`);
      else if (first.has(f.id)) errors.push(`Caso ${f.id} medido dos veces como original.`);
      else first.set(f.id, { ...f, intento: 'original' });
    }
  }
  const missing = expected.ids.filter((id) => !first.has(id));

  const retries = tramos.filter((x) => x.meta.intento === 'reintento');
  const final = new Map(first);
  let retried = 0;
  let recovered = 0;
  if (retries.length > 1) errors.push(`Hay ${retries.length} reintentos: solo se permite uno.`);
  if (retries.length === 1) {
    const want = new Set(technicalFailures(tramos));
    const got = new Set(retries[0].filas.map((f) => f.id));
    for (const id of want) if (!got.has(id)) errors.push(`El reintento no repitió ${id}, que tuvo fallo técnico.`);
    for (const f of retries[0].filas) {
      if (!want.has(f.id)) {
        errors.push(`El reintento repitió ${f.id}, que no tuvo fallo técnico.`);
        continue;
      }
      retried++;
      if (answered(f)) recovered++;
      final.set(f.id, { ...f, intento: 'reintento' });
    }
  }

  const order = (m) => expected.ids.filter((id) => m.has(id)).map((id) => m.get(id));
  const finalRows = order(final);
  return {
    errores: errors,
    faltantes: missing,
    completa: errors.length === 0 && missing.length === 0,
    con_errores_ejecucion: finalRows.some((r) => r.falla_ia === 'error_ejecucion'),
    primer_intento: order(first),
    final: finalRows,
    reintento: { hecho: retries.length === 1, casos: retried, recuperados: recovered },
  };
}

// ---------------------------------------------------------------------------------------------
// Comparar dos corridas sobre los mismos casos (para B06-2)

/**
 * @param {Record<string, string>[]} before
 * @param {Record<string, string>[]} after
 * @param {string} field Columna con la categoría obtenida. Para B06-2 la referencia es
 *   `resultado` (servidor completo); también sirve `palabras_clave` o `ia_categoria`.
 */
export function compareRuns(before, after, field) {
  const a = new Map(before.map((r) => [r.id, r]));
  const b = new Map(after.map((r) => [r.id, r]));
  const errors = [];
  for (const id of a.keys()) if (!b.has(id)) errors.push(`${id} falta en la segunda corrida`);
  for (const id of b.keys()) if (!a.has(id)) errors.push(`${id} falta en la primera corrida`);
  for (const [id, r] of a) {
    const s = b.get(id);
    if (s && (s.descripcion !== r.descripcion || s.categoria_esperada !== r.categoria_esperada)) {
      errors.push(`${id} cambió de descripción o de categoría esperada: no son los mismos casos`);
    }
  }
  if (before.length && !(field in before[0])) errors.push(`La primera corrida no tiene la columna ${field}`);
  if (after.length && !(field in after[0])) errors.push(`La segunda corrida no tiene la columna ${field}`);
  if (errors.length) return { errores: errors };
  const rows = [...a.values()].map((r) => {
    const s = b.get(r.id);
    const ok1 = r[field] === r.categoria_esperada;
    const ok2 = s[field] === s.categoria_esperada;
    const estado = ok1 === ok2 ? (ok1 ? 'igual_bien' : 'igual_mal') : ok2 ? 'mejora' : 'empeora';
    return { id: r.id, descripcion: r.descripcion, categoria_esperada: r.categoria_esperada, antes: r[field], despues: s[field], estado };
  });
  const count = (e) => rows.filter((r) => r.estado === e).length;
  return {
    errores: [],
    resumen: { mejora: count('mejora'), empeora: count('empeora'), igual_bien: count('igual_bien'), igual_mal: count('igual_mal') },
    filas: rows,
  };
}

// ---------------------------------------------------------------------------------------------
// Utilidades

function pick(c) {
  return Object.fromEntries(CASE_COLUMNS.map((k) => [k, c[k]]));
}

/** Porcentaje con un decimal; null si no hay base. */
export function pct(part, whole) {
  return whole > 0 ? Math.round((part / whole) * 1000) / 10 : null;
}

function groupStats(rows, key, stats) {
  const groups = new Map();
  for (const r of rows) groups.set(r[key], [...(groups.get(r[key]) ?? []), r]);
  return Object.fromEntries([...groups.entries()].sort(([x], [y]) => x.localeCompare(y)).map(([k, v]) => [k, stats(v)]));
}

/** Fallos agrupados por categoría esperada, con lo que se obtuvo en su lugar. */
function failuresBy(rows, got, field) {
  const out = {};
  for (const r of rows) {
    if (r[field] === r.categoria_esperada) continue;
    (out[r.categoria_esperada] ??= []).push({ id: r.id, descripcion: r.descripcion, obtenida: got(r) });
  }
  return out;
}

/**
 * Valida --pausa-ms: entero de 0 a 600000. Menos de 7000 ms se permite pero avisa.
 * @param {string} value
 * @returns {number}
 */
export function parsePause(value) {
  if (!/^\d+$/.test(String(value))) throw new Error(`--pausa-ms debe ser un número entero de milisegundos (recibí «${value}»)`);
  const ms = Number(value);
  if (ms > 600000) throw new Error('--pausa-ms no puede pasar de 600000 (10 minutos)');
  return ms;
}

async function writeJson(path, data) {
  await writeFile(path, JSON.stringify(data, null, 2) + '\n');
}

// ---------------------------------------------------------------------------------------------
// Línea de comandos

async function main() {
  const { values: o } = parseArgs({
    options: {
      modo: { type: 'string' },
      fintrack: { type: 'string' },
      casos: { type: 'string', default: join(HERE, 'casos.csv') },
      salida: { type: 'string', default: join(HERE, 'resultados') },
      'pausa-ms': { type: 'string', default: String(DEFAULT_PAUSE_MS) },
      desde: { type: 'string' },
      hasta: { type: 'string' },
      reintento: { type: 'boolean', default: false },
      'sin-congelar': { type: 'boolean', default: false },
      antes: { type: 'string' },
      despues: { type: 'string' },
      campo: { type: 'string', default: 'resultado' },
    },
  });

  if (o.modo === 'comparar') {
    if (!o.antes || !o.despues) throw new Error('Faltan --antes y --despues');
    const before = parseCsv(await readFile(o.antes, 'utf8')).rows;
    const after = parseCsv(await readFile(o.despues, 'utf8')).rows;
    const cmp = compareRuns(before, after, o.campo);
    if (cmp.errores.length) throw new Error(cmp.errores.join('\n'));
    console.log(`Columna comparada: ${o.campo}`);
    console.log(JSON.stringify(cmp.resumen, null, 2));
    for (const r of cmp.filas.filter((x) => x.estado === 'mejora' || x.estado === 'empeora')) {
      console.log(`${r.estado}\t${r.id}\t${r.antes || '—'} → ${r.despues || '—'}\t${r.descripcion}`);
    }
    return;
  }

  if (!['validar', 'palabras', 'ia', 'unir'].includes(o.modo)) {
    throw new Error('Usa --modo validar | palabras | ia | unir | comparar');
  }
  const pauseMs = parsePause(o['pausa-ms']);
  if (!o.fintrack) throw new Error('Falta --fintrack <ruta a la copia de fintrack>');
  const fintrack = resolve(o.fintrack);
  const casesPath = resolve(o.casos);
  const raw = await readFile(casesPath);
  const parsed = parseCsv(raw.toString('utf8'));
  const hash = sha256(raw);
  const catalog = readCatalog(await readFile(join(fintrack, 'db', 'init', '02_seed_categorias.sql'), 'utf8'));
  const types = TYPES.map((t) => `${keysOf(catalog, t).size} de ${t}`).join(' y ');
  if (catalog.length !== 15) console.warn(`Aviso: el seed tiene ${catalog.length} categorías (${types}); se esperaban 15.`);

  const errors = validateCases(parsed, catalog);
  if (errors.length) throw new Error(`casos.csv no es válido:\n${errors.join('\n')}`);
  const cases = parsed.rows;
  const freeze = casesFreezeInfo(casesPath);
  console.log(
    `casos.csv: ${cases.length} casos válidos · sha256 ${hash.slice(0, 12)}… · ` +
      `${freeze.casos_congelado ? `congelado en ${freeze.casos_commit.slice(0, 10)}` : 'SIN CONGELAR'} · catálogo: ${types}`,
  );
  if (o.modo === 'validar') return;

  // Medir exige casos.csv con commit y sin cambios (David: commit antes de medir).
  if (!freeze.casos_congelado && o.modo !== 'unir') {
    if (!o['sin-congelar']) {
      throw new Error('casos.csv no está congelado: haz commit antes de medir. Para pruebas, --sin-congelar (el resultado queda marcado como BORRADOR).');
    }
    console.warn('Aviso: casos.csv sin congelar. Resultado marcado como BORRADOR; no sirve como línea base.');
  }
  const draft = !freeze.casos_congelado;

  const info = fintrackInfo(fintrack);
  if (info.fintrack_cambios_locales) console.warn('Aviso: la copia de fintrack tiene cambios locales en backend/src o db/init.');
  const meta = {
    casos_sha256: hash,
    casos: cases.length,
    ...freeze,
    borrador: draft,
    ...info,
    node: process.version,
  };
  await mkdir(o.salida, { recursive: true });

  if (o.modo === 'palabras') {
    const server = await loadServer(fintrack);
    const rows = measureKeywords(cases, catalog, server.guessByKeyword);
    await writeFile(join(o.salida, 'resultados-palabras.csv'), toCsv(rows, KEYWORD_COLUMNS));
    const summary = summarizeKeywords(rows);
    await writeJson(join(o.salida, 'resumen-palabras.json'), { meta: { ...meta, fecha: new Date().toISOString() }, ...summary });
    console.log(`Palabras clave: ${summary.total.aciertos}/${cases.length} aciertos (${summary.total.pct_aciertos} %), ${summary.total.sin_respuesta} sin respuesta.`);
    return;
  }

  const iaDir = join(o.salida, 'ia');
  await mkdir(iaDir, { recursive: true });
  const loadTramos = async () => {
    const files = (await readdir(iaDir)).filter((f) => f.startsWith('tramo-') && f.endsWith('.json')).sort();
    return Promise.all(files.map(async (f) => JSON.parse(await readFile(join(iaDir, f), 'utf8'))));
  };

  if (o.modo === 'ia') {
    const server = await loadServer(fintrack, { ai: true });
    if (!server.aiInfo.clave_presente) {
      throw new Error('El servidor no tiene AI_API_KEY. Córrelo con node --env-file=<fintrack>/backend/.env');
    }
    if (pauseMs < DEFAULT_PAUSE_MS) console.warn(`Aviso: pausa de ${pauseMs} ms, menor que la acordada (${DEFAULT_PAUSE_MS} ms).`);
    const runMeta = { ...meta, proveedor: server.aiInfo.proveedor, modelo: server.aiInfo.modelo, pausa_ms: pauseMs };
    const previous = await loadTramos();
    for (const t of previous) {
      for (const k of SAME_RUN) {
        if (t.meta[k] !== runMeta[k]) {
          throw new Error(`Ya hay tramos de otra medición en ${iaDir} (${k} distinto). Usa otra --salida.`);
        }
      }
    }

    let selected;
    let from;
    let to;
    if (o.reintento) {
      if (o.desde || o.hasta) throw new Error('El reintento repite todos los fallos técnicos: no acepta --desde ni --hasta.');
      if (previous.some((t) => t.meta.intento === 'reintento')) throw new Error('Ya hay un reintento: solo se permite uno.');
      const check = mergeTramos(previous, { ids: cases.map((c) => c.id), casos_sha256: hash });
      if (check.faltantes.length || check.errores.length) {
        throw new Error('El reintento va después de medir todos los casos una vez. Faltan casos o hay errores en los tramos.');
      }
      const failed = new Set(technicalFailures(previous));
      selected = cases.filter((c) => failed.has(c.id));
      from = 0;
      to = 0;
      console.log(`Reintento: ${selected.length} casos con fallo técnico (todos, ninguno más).`);
      if (selected.length === 0) {
        console.log('No hay fallos técnicos: no hace falta reintento.');
        return;
      }
    } else {
      from = Number(o.desde ?? 1);
      to = Number(o.hasta ?? cases.length);
      if (!(Number.isInteger(from) && Number.isInteger(to) && from >= 1 && to <= cases.length && from <= to)) {
        throw new Error(`Tramo inválido: ${o.desde ?? 1}-${o.hasta ?? cases.length}`);
      }
      selected = cases.slice(from - 1, to);
    }

    const fecha = new Date().toISOString();
    const rows = await runAi({
      cases: selected,
      catalog,
      createCategorizer: server.createCategorizer,
      completeText: server.completeText,
      pauseMs,
      onProgress: (i, n) => process.stdout.write(`\r${i}/${n}`),
    });
    process.stdout.write('\n');
    const intento = o.reintento ? 'reintento' : 'original';
    const archivo = `tramo-${fecha.replace(/[:.]/g, '-')}-${intento}${o.reintento ? '' : `-${from}-${to}`}.json`;
    await writeJson(join(iaDir, archivo), {
      meta: { ...runMeta, intento, desde: from, hasta: to, fecha, archivo },
      filas: rows.map((r) => ({ ...r, intento })),
    });
    const s = summarizeAi(rows);
    console.log(
      `Tramo guardado: ${archivo}. Válidas ${s.ia_pura.total.validas}/${rows.length}; técnicos ${s.fallos_ia.tecnicos}; ` +
        `fuera del catálogo ${s.fallos_ia.fuera_catalogo}; errores de ejecución ${s.fallos_ia.errores_ejecucion}.`,
    );
    for (const n of s.avisos) console.warn(`Aviso: ${n}`);
    console.log('Esto es un tramo. Las cifras salen con --modo unir.');
    return;
  }

  // unir: las cifras salen de los tramos; el commit y el modelo son los que se midieron.
  const tramos = await loadTramos();
  const merged = mergeTramos(tramos, { ids: cases.map((c) => c.id), casos_sha256: hash });
  if (merged.errores.length) throw new Error(`Los tramos no se pueden juntar:\n${merged.errores.join('\n')}`);
  const measured = tramos[0].meta;
  if (measured.fintrack_commit !== info.fintrack_commit) {
    console.warn(`Aviso: tu copia de fintrack está en ${String(info.fintrack_commit).slice(0, 10)}; se midió ${String(measured.fintrack_commit).slice(0, 10)}. El informe usa el medido.`);
  }
  for (const f of ['resultados-ia.csv', 'resumen-ia.json', 'resultados-ia-PARCIAL.csv', 'resumen-ia-PARCIAL.json']) {
    await rm(join(o.salida, f), { force: true });
  }
  let estado = 'completa';
  if (!merged.completa) estado = `PARCIAL: faltan ${merged.faltantes.length} casos. No es la medición completa.`;
  else if (merged.con_errores_ejecucion) estado = 'completa, CON ERRORES DE EJECUCIÓN: revisar antes de usar las cifras.';
  if (measured.borrador) estado = `BORRADOR (casos sin congelar) · ${estado}`;
  const suffix = merged.completa ? '' : '-PARCIAL';
  const fechas = tramos.map((t) => t.meta.fecha).sort();
  await writeFile(join(o.salida, `resultados-ia${suffix}.csv`), toCsv(merged.final, AI_COLUMNS));
  await writeJson(join(o.salida, `resumen-ia${suffix}.json`), {
    meta: {
      estado,
      casos_sha256: measured.casos_sha256,
      casos_commit: measured.casos_commit,
      casos_congelado: measured.casos_congelado,
      casos: cases.length,
      fintrack_commit: measured.fintrack_commit,
      fintrack_cambios_locales: measured.fintrack_cambios_locales,
      proveedor: measured.proveedor,
      modelo: measured.modelo,
      pausa_ms: [...new Set(tramos.map((t) => t.meta.pausa_ms))],
      fecha_primera_llamada: fechas[0],
      fecha_ultima_llamada: fechas.at(-1),
      fecha_union: new Date().toISOString(),
      faltantes: merged.faltantes,
      tramos: tramos.map((t) => t.meta.archivo),
      reintento: merged.reintento,
    },
    primer_intento: summarizeAi(merged.primer_intento),
    con_reintento: summarizeAi(merged.final),
  });
  console.log(`Medición de IA: ${estado} (${merged.final.length}/${cases.length} casos).`);
  if (!merged.completa) console.warn(`Faltan: ${merged.faltantes.join(', ')}`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main().catch((err) => {
    console.error(err.message);
    process.exitCode = 1;
  });
}
