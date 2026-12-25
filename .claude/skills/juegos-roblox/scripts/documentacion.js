// Baja la documentacion oficial de Roblox en Markdown, para leerla entera y buscar en ella sin internet.
// uso: node documentacion.js <carpeta> [filtro]     filtro: parte de la ruta, p. ej. "ui/" o "monetization"
// Deja un archivo por pagina, INDICE.txt por tema y best-practices.json. Volver a correrlo solo baja lo que falta.
const fs = require('fs'), path = require('path');
const BASE = 'https://create.roblox.com';
const [dir, filtro = ''] = process.argv.slice(2);
if (!dir) { console.error('uso: node documentacion.js <carpeta> [filtro]'); process.exit(1); }
fs.mkdirSync(dir, { recursive: true });
const pedir = async (u) => {
  for (let i = 0; i < 3; i++) {
    try { const r = await fetch(u, { signal: AbortSignal.timeout(25000) }); if (r.ok) return await r.text(); } catch (e) { if (i === 2) return null; }
  }
  return null;
};
(async () => {
  const llms = await pedir(BASE + '/docs/llms.txt');
  if (!llms) { console.error('No se pudo bajar llms.txt'); process.exit(1); }
  fs.writeFileSync(path.join(dir, 'llms.txt'), llms);
  const bp = await pedir(BASE + '/docs/best-practices.json');
  if (bp) fs.writeFileSync(path.join(dir, 'best-practices.json'), bp);
  // La referencia del motor son miles de paginas: esa se consulta de a una, no se baja
  const rutas = [...new Set([...llms.matchAll(/\/docs\/(?:en-us\/)?([\w\-\/.]+\.md)/g)].map((m) => m[1]))]
    .filter((r) => !r.startsWith('reference/') && r.includes(filtro));
  const temas = {}; let n = 0, fallas = [];
  const cola = [...rutas];
  await Promise.all(Array.from({ length: 10 }, async () => {
    for (let r; (r = cola.shift());) {
      const f = path.join(dir, r.replaceAll('/', '__'));
      if (!fs.existsSync(f)) { const t = await pedir(BASE + '/docs/' + r); if (t && t.length > 200) fs.writeFileSync(f, t); else { fallas.push(r); continue; } }
      n++; (temas[r.split('/')[0].replace('.md', '')] ||= []).push(path.basename(f));
    }
  }));
  fs.writeFileSync(path.join(dir, 'INDICE.txt'), Object.entries(temas).sort().map(([t, l]) => `${t} (${l.length})\n  ${l.sort().join('\n  ')}`).join('\n'));
  console.log(`${n} paginas en ${dir}. Temas: ${Object.entries(temas).map(([t, l]) => t + ' ' + l.length).join(', ')}`);
  if (fallas.length) console.log(`No bajaron ${fallas.length}: ${fallas.slice(0, 10).join(' ')}`);
})();
