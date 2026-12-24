// Sesion con el MCP integrado de Roblox Studio por stdio.
const { spawn } = require("child_process");
const path = require("path");

function openSession({ warmupMs = 4000, timeoutMs = 300000 } = {}) {
  const bat = path.join(process.env.LOCALAPPDATA, "Roblox", "mcp.bat");
  const child = spawn("cmd.exe", ["/c", bat], { stdio: ["pipe", "pipe", "pipe"] });
  let buf = "";
  let nextId = 1;
  const pending = new Map();

  child.stdout.on("data", (d) => {
    buf += d.toString("utf8");
    let i;
    while ((i = buf.indexOf("\n")) >= 0) {
      const line = buf.slice(0, i).trim();
      buf = buf.slice(i + 1);
      if (!line) continue;
      let msg;
      try { msg = JSON.parse(line); } catch { continue; }
      const p = pending.get(msg.id);
      if (p) {
        pending.delete(msg.id);
        clearTimeout(p.timer);
        msg.error ? p.reject(new Error(JSON.stringify(msg.error))) : p.resolve(msg.result);
      }
    }
  });
  child.stderr.on("data", (d) => {
    const s = d.toString();
    if (!/No proxy found waiting/.test(s)) process.stderr.write(s);
  });

  function request(method, params) {
    const id = nextId++;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => { pending.delete(id); reject(new Error("TIMEOUT " + method)); }, timeoutMs);
      pending.set(id, { resolve, reject, timer });
      child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
    });
  }

  const ready = request("initialize", {
    protocolVersion: "2025-06-18",
    capabilities: {},
    clientInfo: { name: "claude-bridge", version: "1.0" },
  }).then(async () => {
    child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) + "\n");
    await new Promise((r) => setTimeout(r, warmupMs));
  });

  return {
    ready,
    listTools: () => request("tools/list", {}),
    call: (name, args) => request("tools/call", { name, arguments: args || {} }),
    close: () => child.kill(),
  };
}

function textOf(result) {
  return (result.content || []).filter((c) => c.type === "text").map((c) => c.text).join("\n");
}

// Con ROBLOX_PLACE=<placeId> elige ese juego. Sin el, usa el unico Studio abierto; si hay varios, se detiene.
async function firstStudioId(session) {
  const env = process.env.ROBLOX_PLACE || "";
  if (env && !/^\d+$/.test(env)) throw new Error("ROBLOX_PLACE tiene que ser solo el numero del place: " + env);
  const want = Number(env || 0);
  let list = [];
  for (let i = 0; i < 5; i++) {
    const r = await session.call("list_roblox_studios", {});
    list = JSON.parse(textOf(r)).studios || [];
    const hit = want ? list.find((s) => Number(s.placeId) === want) : list.length === 1 && list[0];
    if (hit) return hit.id;
    if (!want && list.length > 1) break;
    await new Promise((res) => setTimeout(res, 2000));
  }
  const open = list.map((s) => s.name).join(", ");
  if (!open) throw new Error("No hay Studio conectado (revisar que diga MCP Ready)");
  throw new Error(want ? `El place ${want} no esta abierto (abiertos: ${open})` : `Hay varios Studio abiertos, decir cual con ROBLOX_PLACE=<placeId>: ${open}`);
}

module.exports = { openSession, textOf, firstStudioId };
