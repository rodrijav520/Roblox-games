// Corre un archivo Luau en Studio (modo edicion) e imprime lo que devuelva.   node luau.js archivo.luau [Edit|Server|Client]
const fs = require('fs'); const { openSession, textOf, firstStudioId } = require('./mcp.js');
(async () => {
  const s = openSession({ timeoutMs: 90000 });
  try { await s.ready; const id = await firstStudioId(s);
    console.log(textOf(await s.call('execute_luau', { studio_id: id, datamodel_type: process.argv[3] || 'Edit', code: fs.readFileSync(process.argv[2], 'utf8') })));
  } catch (e) { console.log('FALLO', e.message); process.exitCode = 1; } finally { s.close(); process.exit(); }
})();
