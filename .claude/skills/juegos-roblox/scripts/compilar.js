// Compila scripts sin ejecutarlos (loadstring en Studio). No cambia nada.   node compilar.js a.lua b.lua ...
const fs = require('fs'); const { openSession, textOf, firstStudioId } = require('./mcp.js');
const quote = (s) => { let n = 2; while (s.includes(']' + '='.repeat(n) + ']')) n++; const e = '='.repeat(n); return `[${e}[\n${s}]${e}]`; };
if (!process.argv[2]) { console.log('Uso: node compilar.js a.lua b.lua ...'); process.exit(1); }
(async () => {
  const s = openSession({ warmupMs: 2500, timeoutMs: 40000 }); let bad = 0;
  try { await s.ready; const id = await firstStudioId(s);
    for (const f of process.argv.slice(2)) {
      const src = fs.readFileSync(f, 'utf8').replace(/\r\n/g, '\n');
      const r = textOf(await s.call('execute_luau', { studio_id: id, datamodel_type: 'Edit', code: `local f,e=loadstring(${quote(src)},"=x") return f and "OK" or "ERROR "..tostring(e)` }));
      if (r.trim() !== 'OK') bad++; console.log(f.split(/[\\/]/).pop() + ': ' + r);
    }
  } catch (e) { console.log('FALLO ' + e.message); bad++; } finally { s.close(); process.exit(bad ? 1 : 0); }
})();
