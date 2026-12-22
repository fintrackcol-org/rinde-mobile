// Pruebas de medir.mjs con datos simulados: ninguna llama a la IA ni usa claves.
//
//   FINTRACK=<ruta a fintrack> node --test medir.test.mjs
//
// Usan el categorizador real de fintrack (backend con `npm ci`) y una IA simulada.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import {
  parseCsv,
  toCsv,
  readCatalog,
  validateCases,
  loadServer,
  measureKeywords,
  summarizeKeywords,
  runAi,
  summarizeAi,
  mergeTramos,
  compareRuns,
  parsePause,
  DEFAULT_PAUSE_MS,
  sha256,
} from './medir.mjs';

const FINTRACK = process.env.FINTRACK;
if (!FINTRACK) throw new Error('Define FINTRACK con la ruta a la copia de fintrack');

const catalog = readCatalog(await readFile(join(FINTRACK, 'db', 'init', '02_seed_categorias.sql'), 'utf8'));
const server = await loadServer(FINTRACK);
const { AppError } = await import(pathToFileURL(join(FINTRACK, 'backend', 'src', 'errors', 'app-error.js')).href);
const down = () => new AppError(503, 'AI_UNAVAILABLE', 'no disponible');

const caso = (id, descripcion, tipo, categoria_esperada, estilo = 'directa') => ({
  id,
  descripcion,
  tipo,
  categoria_esperada,
  estilo,
});

/** IA simulada: responde según la descripción y cuenta las llamadas. */
function fakeAi(answers) {
  const fn = async ({ prompt }) => {
    fn.calls++;
    const description = prompt.split('Descripción: ')[1];
    const a = answers[description];
    if (a instanceof Error) throw a;
    return a;
  };
  fn.calls = 0;
  return fn;
}

const run = (cases, completeText) =>
  runAi({ cases, catalog, createCategorizer: server.createCategorizer, completeText });

test('catálogo: 15 categorías del seed, 11 de gasto y 4 de ingreso', () => {
  assert.equal(catalog.length, 15);
  assert.equal(catalog.filter((c) => c.type === 'gasto').length, 11);
  assert.equal(catalog.filter((c) => c.type === 'ingreso').length, 4);
});

test('el casos.csv del borrador es válido: 213 casos, 165 de gasto y 48 de ingreso, reparto por estilo', async () => {
  const { header, rows } = parseCsv(await readFile(new URL('./casos.csv', import.meta.url), 'utf8'));
  assert.deepEqual(validateCases({ header, rows }, catalog), []);
  assert.equal(rows.length, 213);
  assert.equal(rows.filter((r) => r.tipo === 'gasto').length, 165);
  assert.equal(rows.filter((r) => r.tipo === 'ingreso').length, 48);
  for (const c of catalog) {
    const n = rows.filter((r) => r.categoria_esperada === c.key).length;
    assert.equal(n, c.type === 'gasto' ? 15 : 12, c.key);
  }
});

test('hash: igual con saltos de línea LF o CRLF', () => {
  assert.equal(sha256('a,b\nc,d\n'), sha256(Buffer.from('a,b\r\nc,d\r\n')));
});

test('CSV: comillas, comas y saltos de línea van y vuelven igual', () => {
  const rows = [{ a: 'con, coma', b: 'con "comillas"', c: 'dos\nlíneas' }];
  assert.deepEqual(parseCsv(toCsv(rows, ['a', 'b', 'c'])).rows, rows);
});

test('validar: categoría de otro tipo, inexistente, repetidos y estilo inválido (ruido ya no vale)', () => {
  const header = ['id', 'descripcion', 'tipo', 'categoria_esperada', 'estilo'];
  const rows = [
    caso('A', 'almuerzo', 'gasto', 'alimentacion'),
    caso('A', 'otra cosa', 'gasto', 'salario'),
    caso('B', 'Almuerzo', 'gasto', 'comida'),
    caso('C', 'x', 'gasto', 'otros', 'ruido'),
  ];
  const errors = validateCases({ header, rows }, catalog);
  assert.ok(errors.some((e) => e.includes('id repetido')));
  assert.ok(errors.some((e) => e.includes('«salario» no es una categoría de gasto')));
  assert.ok(errors.some((e) => e.includes('«comida»')));
  assert.ok(errors.some((e) => e.includes('misma descripción')));
  assert.ok(errors.some((e) => e.includes('estilo «ruido»')));
  assert.deepEqual(validateCases({ header: ['id', 'descripcion', 'tipo', 'categoria_esperada', 'estrato'], rows: [] }, catalog), [
    'Faltan columnas: estilo',
  ]);
});

test('pausa: 7000 ms por defecto; rechaza valores no enteros, negativos o enormes', () => {
  assert.equal(DEFAULT_PAUSE_MS, 7000);
  assert.equal(parsePause('7000'), 7000);
  assert.equal(parsePause('0'), 0);
  for (const bad of ['-1', '7.5', 'abc', '', '700000']) assert.throws(() => parsePause(bad), undefined, bad);
});

test('palabras clave: dos corridas dan exactamente lo mismo', () => {
  const cases = [
    caso('1', 'almuerzo', 'gasto', 'alimentacion'),
    caso('2', 'tinto', 'gasto', 'alimentacion'),
    caso('3', 'quincena', 'ingreso', 'salario'),
  ];
  const a = measureKeywords(cases, catalog, server.guessByKeyword);
  assert.deepEqual(a, measureKeywords(cases, catalog, server.guessByKeyword));
  const s = summarizeKeywords(a);
  assert.equal(s.total.aciertos + s.total.errores + s.total.sin_respuesta, 3);
  assert.ok('por_estilo' in s);
});

test('IA válida: cuenta como IA, una sola llamada por caso', async () => {
  const ai = fakeAi({ 'compré algo': 'alimentacion' });
  const [r] = await run([caso('1', 'compré algo', 'gasto', 'alimentacion')], ai);
  assert.equal(ai.calls, 1, 'la validación no vuelve a llamar a la IA');
  assert.equal(r.ia_categoria, 'alimentacion');
  assert.equal(r.origen_real, 'ia');
  assert.equal(r.falla_ia, '');
  assert.equal(r.coherente, 'si');
});

test('IA válida con comillas, espacios, mayúsculas y punto final: la normaliza el servidor', async () => {
  const [r] = await run([caso('1', 'algo', 'gasto', 'transporte')], fakeAi({ algo: '  "Transporte".\n' }));
  assert.equal(r.ia_categoria, 'transporte');
  assert.equal(r.ia_respuesta, '  "Transporte".\n', 'guarda la respuesta original completa');
});

test('fuera del catálogo: si deciden las palabras clave es respaldo, aunque el servidor diga ia', async () => {
  const cases = [caso('1', 'almuerzo', 'gasto', 'alimentacion'), caso('2', 'zzz', 'gasto', 'otros')];
  const rows = await run(cases, fakeAi({ almuerzo: 'comida', zzz: 'no sé' }));
  assert.equal(rows[0].falla_ia, 'fuera_catalogo');
  assert.equal(rows[0].resultado, 'alimentacion');
  assert.equal(rows[0].resultado_origen_servidor, 'ia', 'el problema que documenta linea-base.md');
  assert.equal(rows[0].origen_real, 'respaldo');
  assert.equal(rows[1].origen_real, 'sin_clasificar');
  const s = summarizeAi(rows);
  assert.equal(s.servidor_completo.respaldo_marcado_como_ia, 1);
  assert.deepEqual(s.fallos_ia.respuestas_fuera_catalogo.map((x) => x.respuesta), ['comida', 'no sé']);
});

test('IA responde una categoría del otro tipo: fuera del catálogo', async () => {
  const [r] = await run([caso('1', 'algo', 'gasto', 'otros')], fakeAi({ algo: 'salario' }));
  assert.equal(r.falla_ia, 'fuera_catalogo');
});

test('respuesta larga: se guarda completa, sin recortar', async () => {
  const long = 'La categoría más adecuada para esta descripción sería alimentacion porque '.repeat(3);
  const [r] = await run([caso('1', 'algo', 'gasto', 'alimentacion')], fakeAi({ algo: long }));
  assert.equal(r.ia_respuesta, long);
});

test('AI_UNAVAILABLE es fallo técnico; el respaldo del servidor sigue funcionando', async () => {
  const cases = [caso('1', 'almuerzo', 'gasto', 'alimentacion'), caso('2', 'zzz', 'gasto', 'otros')];
  const rows = await run(cases, fakeAi({ almuerzo: down(), zzz: down() }));
  assert.equal(rows[0].falla_ia, 'tecnica');
  assert.equal(rows[0].origen_real, 'respaldo');
  assert.equal(rows[1].origen_real, 'sin_clasificar');
});

test('error inesperado de ejecución: no se confunde con sin clasificar y el resumen avisa', async () => {
  const cases = [caso('1', 'algo', 'gasto', 'otros'), caso('2', 'otro', 'gasto', 'otros')];
  const rows = await run(cases, fakeAi({ algo: new TypeError('boom'), otro: 'otros' }));
  assert.equal(rows[0].falla_ia, 'error_ejecucion');
  assert.equal(rows[0].origen_real, 'error_ejecucion');
  assert.equal(rows[0].resultado, '');
  assert.equal(rows[1].ia_categoria, 'otros');
  const s = summarizeAi(rows);
  assert.equal(s.servidor_completo.total.sin_clasificar, 0);
  assert.equal(s.fallos_ia.errores_ejecucion, 1);
  assert.match(s.avisos.join(' '), /errores de ejecución/);
});

test('salvaguarda: si la IA nunca respondió, no hay cifras de IA', async () => {
  const rows = await run([caso('1', 'a', 'gasto', 'otros'), caso('2', 'b', 'gasto', 'otros')], async () => {
    throw down();
  });
  const s = summarizeAi(rows);
  assert.equal(s.ia_pura.total.pct_aciertos_sobre_total, null);
  assert.match(s.avisos.join(' '), /no respondió en ningún caso/);
});

test('cifras de IA: aciertos sobre el total (principal), precisión sobre válidas y cobertura', async () => {
  const cases = ['a', 'b', 'c', 'd', 'e'].map((x) => caso(x, x, 'gasto', 'otros'));
  // a y b aciertan; c es válida pero equivocada; d fuera del catálogo; e fallo técnico.
  const rows = await run(cases, fakeAi({ a: 'otros', b: 'otros', c: 'salud', d: 'xyz', e: down() }));
  const t = summarizeAi(rows).ia_pura.total;
  assert.equal(t.pct_aciertos_sobre_total, 40, '2 de 5, contando los fallos');
  assert.equal(t.pct_precision_sobre_validas, 66.7);
  assert.equal(t.pct_cobertura, 60);
});

// --- Tramos y reintento -----------------------------------------------------------------------

const META = { casos_sha256: 'h', casos_commit: 'k', fintrack_commit: 'c', fintrack_cambios_locales: false, proveedor: 'g', modelo: 'm' };
const fila = (id, falla_ia) => ({ id, falla_ia });
const tramo = (intento, filas, extra = {}) => ({ meta: { ...META, intento, archivo: `${intento}-${filas.map((f) => f.id).join('')}`, ...extra }, filas });
const IDS = { ids: ['1', '2', '3'], casos_sha256: 'h' };

test('tramos: junta los originales; el reintento repite los técnicos y cuenta como recuperado solo si la IA contestó', () => {
  const m = mergeTramos(
    [
      tramo('original', [fila('1', ''), fila('2', 'tecnica')]),
      tramo('original', [fila('3', 'tecnica')]),
      tramo('reintento', [fila('2', 'fuera_catalogo'), fila('3', 'error_ejecucion')]),
    ],
    IDS,
  );
  assert.deepEqual(m.errores, []);
  assert.equal(m.completa, true);
  assert.equal(m.primer_intento[1].falla_ia, 'tecnica', 'el primer intento se conserva aparte');
  assert.equal(m.final[1].intento, 'reintento');
  // 2 contestó (fuera del catálogo es una respuesta); 3 tuvo error de ejecución: no se recuperó.
  assert.deepEqual(m.reintento, { hecho: true, casos: 2, recuperados: 1 });
  assert.equal(m.con_errores_ejecucion, true);
});

test('reintento: rechaza repetir casos sin fallo técnico (fuera del catálogo o válidos equivocados)', () => {
  const m = mergeTramos(
    [tramo('original', [fila('1', 'fuera_catalogo'), fila('2', ''), fila('3', 'tecnica')]), tramo('reintento', [fila('1', ''), fila('3', '')])],
    IDS,
  );
  assert.match(m.errores.join('\n'), /repitió 1, que no tuvo fallo técnico/);
  assert.equal(m.completa, false);
});

test('reintento: debe repetir todos los fallos técnicos, no una selección', () => {
  const m = mergeTramos(
    [tramo('original', [fila('1', 'tecnica'), fila('2', 'tecnica'), fila('3', '')]), tramo('reintento', [fila('1', '')])],
    IDS,
  );
  assert.match(m.errores.join('\n'), /no repitió 2/);
});

test('reintento: solo uno', () => {
  const m = mergeTramos(
    [
      tramo('original', [fila('1', 'tecnica'), fila('2', ''), fila('3', '')]),
      tramo('reintento', [fila('1', 'tecnica')], { archivo: 'r1' }),
      tramo('reintento', [fila('1', '')], { archivo: 'r2' }),
    ],
    IDS,
  );
  assert.match(m.errores.join('\n'), /solo se permite uno/);
});

test('tramos: faltantes dejan la medición PARCIAL', () => {
  const m = mergeTramos([tramo('original', [fila('1', '')])], IDS);
  assert.equal(m.completa, false);
  assert.deepEqual(m.faltantes, ['2', '3']);
});

test('tramos: rechaza duplicados, otro hash, otro commit de casos, otro modelo y otro commit del servidor', () => {
  const m = mergeTramos(
    [
      tramo('original', [fila('1', '')]),
      tramo('original', [fila('1', '')], { modelo: 'otro', casos_commit: 'k2', fintrack_commit: 'c2' }),
    ],
    { ids: ['1'], casos_sha256: 'otro-hash' },
  );
  const all = m.errores.join('\n');
  for (const re of [/modelo distinto/, /casos_sha256 distinto/, /casos_commit distinto/, /fintrack_commit distinto/, /medido dos veces/]) {
    assert.match(all, re);
  }
});

// --- Comparar (B06-2) ------------------------------------------------------------------------

test('comparar: por defecto contra el servidor completo; cuenta mejoras y empeoramientos', () => {
  const base = (id, got) => ({ id, descripcion: id, categoria_esperada: 'otros', resultado: got });
  const before = [base('1', 'otros'), base('2', ''), base('3', 'salud'), base('4', 'otros')];
  const after = [base('1', 'otros'), base('2', 'otros'), base('3', 'salud'), base('4', '')];
  const c = compareRuns(before, after, 'resultado');
  assert.deepEqual(c.resumen, { mejora: 1, empeora: 1, igual_bien: 1, igual_mal: 1 });
});

test('comparar: rechaza conjuntos distintos o una columna que no existe', () => {
  const r = (id, esp) => ({ id, descripcion: id, categoria_esperada: esp, resultado: '' });
  assert.ok(compareRuns([r('1', 'otros')], [r('1', 'salud')], 'resultado').errores.length > 0);
  assert.ok(compareRuns([r('1', 'otros')], [r('2', 'otros')], 'resultado').errores.length > 0);
  assert.ok(compareRuns([r('1', 'otros')], [r('1', 'otros')], 'palabras_clave').errores.length > 0);
});
