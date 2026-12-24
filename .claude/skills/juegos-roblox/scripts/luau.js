// Corre un archivo Luau en Studio (modo edicion) e imprime lo que devuelva.   node luau.js archivo.luau [Edit|Server|Client]
const fs = require('fs'); const { openSession, textOf, firstStudioId } = require('./mcp.js');
if (!process.argv[2]) { console.log('Uso: node luau.js archivo.luau [Edit|Server|Client]'); process.exit(1); }
(async () => {
  const s = openSession({ timeoutMs: 90000 });
  try { await s.ready; const id = await firstStudioId(s);
    const r = await s.call('execute_luau', { studio_id: id, datamodel_type: process.argv[3] || 'Edit', code: fs.readFileSync(process.argv[2], 'utf8') });
    console.log(textOf(r)); if (r.isError) process.exitCode = 1;
  } catch (e) { console.log('FALLO', e.message); process.exitCode = 1; } finally { s.close(); process.exit(); }
})();
