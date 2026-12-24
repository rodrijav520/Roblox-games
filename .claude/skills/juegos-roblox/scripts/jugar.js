// Entra a Play, corre una lista de pasos, sale y junta las fotos en una hoja.   node jugar.js pasos.json hoja.jpg [columnas]
// Pasos:
//   {"wait": s}                                        {"luau": "Server|Client", "code": "return ..."}
//   {"tool": "user_keyboard_input", "args": {...}}     cualquier herramienta del MCP de Studio
//   {"capture": 1}                                     lo que ve el jugador
//   {"cam": [x,y,z], "look": [x,y,z]}                  foto desde un punto
//   {"snap": n, "every": s, "follow": "Modelo", "off": [x,y,z], "up": h}   n fotos siguiendo a un modelo: asi se revisa una animacion
//   {"output": 1}                                      consola resumida (lineas repetidas contadas)
// KEEP=1 usa el Play que ya esta corriendo. LEAVE=1 lo deja corriendo al terminar.
const fs = require('fs'), os = require('os'), path = require('path'); const { execFileSync } = require('child_process');
const { openSession, textOf, firstStudioId } = require('./mcp.js');
if (!process.argv[3]) { console.log('Uso: node jugar.js pasos.json hoja.jpg [columnas]'); process.exit(1); }
const steps = JSON.parse(fs.readFileSync(process.argv[2], 'utf8')); const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'jugar-')); const files = [];
(async () => {
  const s = openSession({ timeoutMs: 60000 }); let id; const call = (n, a) => s.call(n, { studio_id: id, ...a });
  const shot = async (a) => { const r = await call('screen_capture', { datamodel_type: 'Client', capture_id: 'c', ...a });
    for (const c of r.content || []) if (c.type === 'image') { const f = path.join(dir, files.length + '.png'); fs.writeFileSync(f, Buffer.from(c.data, 'base64')); files.push(f); } else if (!/Captured/.test(c.text || '')) console.log(c.text); };
  try {
    await s.ready; id = await firstStudioId(s);
    if (!process.env.KEEP) console.log(textOf(await call('start_stop_play', { is_start: true })));
    for (const st of steps) {
      if (st.tool) console.log('- ' + textOf(await call(st.tool, st.args)).slice(0, 200));
      else if (st.wait) await sleep(st.wait * 1000);
      else if (st.luau) console.log('- ' + textOf(await call('execute_luau', { datamodel_type: st.luau, code: st.code })));
      else if (st.output) { const n = {};
        for (const l of textOf(await call('get_console_output', {})).split('\n')) { const k = l.replace(/\d+(\.\d+)?/g, '#').slice(0, 150); n[k] = n[k] || [0, l.slice(0, 200)]; n[k][0]++; }
        for (const [c, l] of Object.values(n).sort((a, b) => b[0] - a[0]).slice(0, 20)) console.log('  x' + c + ' ' + l); }
      else if (st.cam) await shot({ camera_position: st.cam, look_at_position: st.look });
      else if (st.snap) for (let i = 0; i < st.snap; i++) {
        const p = textOf(await call('execute_luau', { datamodel_type: 'Client', code: `local m=workspace:FindFirstChild("${st.follow}",true) if not m then return "no" end local h=m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart local c=h.CFrame*CFrame.new(${st.off.join(',')}) local p=h.Position return string.format("%.2f,%.2f,%.2f,%.2f,%.2f,%.2f",c.X,math.max(1,c.Y),c.Z,p.X,p.Y+${st.up || 1},p.Z)` }));
        const v = p.split(',').map(Number); if (v.length === 6 && !v.some(isNaN)) await shot({ camera_position: v.slice(0, 3), look_at_position: v.slice(3) }); else console.log('sin modelo', p);
        await sleep((st.every || 0.2) * 1000); }
      else if (st.capture) await shot({});
    }
  } catch (e) { console.log('FALLO', e.message); process.exitCode = 1; }
  finally {
    try { if (!process.env.LEAVE) console.log(textOf(await call('start_stop_play', { is_start: false }))); } catch (e) {} s.close();
    if (files.length) console.log(execFileSync('python', ['-c', `
import sys
from PIL import Image
c=int(sys.argv[2]);ims=[Image.open(f).convert('RGB') for f in sys.argv[3:]];w=1920//c;h=int(ims[0].size[1]*w/ims[0].size[0])
W=Image.new('RGB',(w*c,h*((len(ims)+c-1)//c)))
for i,m in enumerate(ims): W.paste(m.resize((w,h)),((i%c)*w,(i//c)*h))
W.save(sys.argv[1],quality=88);print(len(ims),'fotos')`, process.argv[3], process.argv[4] || '3', ...files]).toString());
    process.exit();
  }
})();
