// Mete en Studio los scripts de un commit del repo, como lo haria Rojo, sin sacar archivos al disco.
// El repo es el que contiene a este archivo (tools/studio-bridge/). Si sync.js se copio a otra carpeta, se usa el
// clon de ../roblox-games (puede ser --no-checkout). Solo escribe en el Studio que tenga abierto el place del juego.
// node sync.js <sha> all                     -> todo: scripts, RemoteEvents, mapa y borra scripts que ya no existen
// node sync.js <sha> <ruta> [<ruta> ...]     -> solo esos archivos (map/BuildMap.lua reconstruye el mapa)
// Agregar --save para guardar el place despues.
const { execFileSync } = require("child_process");
const path = require("path");
const { openSession, textOf } = require("./mcp");

// Fijo por repo a proposito (no obedece ROBLOX_PLACE): con `all` borra scripts, y no puede caer en otro juego
const PLACE_ID = 96932212060485; // Don't Trust the Neighbors. En un juego nuevo, cambiarlo aqui
const ROOT = path.resolve(__dirname, "..", "..");
// La raiz del repo; si no, ../roblox-games (junto al repo o junto a la carpeta de estos scripts)
const CANDIDATES = [ROOT, path.resolve(ROOT, "..", "roblox-games"), path.resolve(__dirname, "..", "roblox-games")];

const argv = process.argv.slice(2);
const save = argv.includes("--save");
const [sha, ...wanted] = argv.filter((a) => a !== "--save");
if (!/^[0-9a-f]{40}$/.test(sha || "")) {
  console.error("Uso: node sync.js <sha completo> all|rutas...");
  process.exit(1);
}
const all = wanted.includes("all");

// Primera carpeta que sea un repo git y tenga ese commit con el proyecto
function hasCommit(dir) {
  try {
    execFileSync("git", ["-C", dir, "cat-file", "-e", `${sha}:default.project.json`], { stdio: "ignore" });
    return true;
  } catch {
    return false;
  }
}
const repo = CANDIDATES.find(hasCommit);
if (!repo) {
  console.error(`No encuentro el commit ${sha} en:\n  ${CANDIDATES.join("\n  ")}\nHaz git fetch o revisa el sha.`);
  process.exit(1);
}

const git = (...args) => execFileSync("git", ["-C", repo, ...args], { encoding: "utf8", maxBuffer: 64 * 1024 * 1024 });
const show = (p) => git("show", `${sha}:${p}`).replace(/\r\n/g, "\n");
const tree = git("ls-tree", "-r", "--name-only", sha).split("\n").filter(Boolean);

function longString(s) {
  let n = 2;
  while (s.includes("]" + "=".repeat(n) + "]")) n++;
  const eq = "=".repeat(n);
  return `[${eq}[\n${s}]${eq}]`;
}
const q = (s) => JSON.stringify(s);

const project = JSON.parse(show("default.project.json"));
const ops = [];
const managedRoots = [];
const expected = [];

function scriptInfo(file) {
  const base = path.posix.basename(file);
  if (base.endsWith(".server.lua")) return ["Script", base.slice(0, -11)];
  if (base.endsWith(".client.lua")) return ["LocalScript", base.slice(0, -11)];
  if (base.endsWith(".lua")) return ["ModuleScript", base.slice(0, -4)];
  return null;
}

function walk(node, exprParts) {
  if (node.$path) {
    const dir = node.$path.replace(/\/$/, "");
    managedRoots.push(exprParts);
    for (const file of tree) {
      if (!file.startsWith(dir + "/")) continue;
      const info = scriptInfo(file);
      if (!info) continue;
      const rel = file.slice(dir.length + 1).split("/");
      const folders = rel.slice(0, -1).map((name) => ({ name, cls: "Folder" }));
      const parts = [...exprParts, ...folders, { name: info[1], cls: info[0] }];
      expected.push(parts.map((p) => p.name).join("/"));
      if (all || wanted.includes(file)) ops.push({ parts, source: show(file), file });
    }
  }
  for (const key of Object.keys(node)) {
    if (key.startsWith("$")) continue;
    const child = node[key];
    walk(child, [...exprParts, { name: key, cls: child.$className || null }]);
  }
}
for (const service of Object.keys(project.tree)) {
  if (service.startsWith("$")) continue;
  walk(project.tree[service], [{ name: service, cls: null }]);
}

// Una ruta mal escrita antes daba "Sincronizado:" sin escribir nada
const lost = wanted.filter((w) => w !== "all" && w !== "map/BuildMap.lua" && !ops.some((o) => o.file === w));
if (lost.length || !wanted.length) {
  console.error(wanted.length ? `No son scripts de ese commit: ${lost.join(", ")}. No se escribio nada.` : "Falta decir all o las rutas. No se escribio nada.");
  process.exit(1);
}

// Lee del commit: lo editado sin commit no viaja, y parece que "el cambio no hace nada"
const dirty = git("status", "--porcelain", "--", "src", "map").split("\n").filter(Boolean);
if (dirty.length) console.error("OJO: hay cambios sin commit que NO van en esta sincronizacion:\n" + dirty.join("\n"));

let code = `
if game.PlaceId ~= ${PLACE_ID} then error("Este Studio no es el place ${PLACE_ID}: no se escribe nada") end
local function ensure(parent, name, cls)
	local c = parent:FindFirstChild(name)
	if c and cls and c.ClassName ~= cls then c:Destroy() c = nil end
	if not c then
		c = Instance.new(cls or "Folder")
		c.Name = name
		c.Parent = parent
	end
	return c
end
local function at(parts)
	local inst = game:GetService(parts[1][1])
	for i = 2, #parts do inst = ensure(inst, parts[i][1], parts[i][2]) end
	return inst
end
local log = {}
`;

function luaParts(parts) {
  return "{" + parts.map((p) => `{${q(p.name)}, ${p.cls ? q(p.cls) : "nil"}}`).join(", ") + "}";
}

// Instancias declaradas con $className (RemoteEvents, carpetas)
function declared(node, exprParts) {
  for (const key of Object.keys(node)) {
    if (key.startsWith("$")) continue;
    const child = node[key];
    const parts = [...exprParts, { name: key, cls: child.$className || null }];
    if (child.$className && !child.$path) code += `at(${luaParts(parts)})\n`;
    declared(child, parts);
  }
}
for (const service of Object.keys(project.tree)) {
  if (service.startsWith("$")) continue;
  declared(project.tree[service], [{ name: service, cls: null }]);
}

for (const op of ops) {
  code += `do local s = at(${luaParts(op.parts)}); s.Source = ${longString(op.source)}; table.insert(log, ${q(op.file)}) end\n`;
}

if (all) {
  code += `local expected = {}\n`;
  for (const e of expected) code += `expected[${q(e)}] = true\n`;
  for (const root of managedRoots) {
    code += `do
	local root = at(${luaParts(root)})
	local prefix = ${q(root.map((p) => p.name).join("/"))}
	local function rel(inst)
		local names = {}
		while inst and inst ~= root do table.insert(names, 1, inst.Name) inst = inst.Parent end
		return prefix .. "/" .. table.concat(names, "/")
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d.Parent and d:IsA("LuaSourceContainer") and not expected[rel(d)] then
			table.insert(log, "borrado " .. rel(d)) d:Destroy()
		end
	end
end
`;
  }
}

if ((all || wanted.includes("map/BuildMap.lua")) && tree.includes("map/BuildMap.lua")) {
  code += `;(function()\n${show("map/BuildMap.lua")}\nend)()\ntable.insert(log, "mapa reconstruido")\n`;
}
code += `return "Sincronizado ${sha.slice(0, 7)}: " .. table.concat(log, ", ")\n`;

// El id del Studio que tiene abierto el place del juego (nunca "el primero que haya")
async function gameStudioId(session) {
  let seen = [];
  for (let i = 0; i < 5; i++) {
    seen = JSON.parse(textOf(await session.call("list_roblox_studios", {}))).studios || [];
    const match = seen.find((st) => Number(st.placeId) === PLACE_ID);
    if (match) return match.id;
    await new Promise((res) => setTimeout(res, 2000));
  }
  const open = seen.map((st) => st.name).join(", ") || "ninguno";
  throw new Error(`No hay un Studio con el place ${PLACE_ID} abierto (conectados: ${open}). No se escribio nada.`);
}

(async () => {
  const s = openSession();
  try {
    await s.ready;
    const studio_id = await gameStudioId(s);
    const r = await s.call("execute_luau", { studio_id, datamodel_type: "Edit", code });
    console.log(textOf(r));
    if (r.isError) process.exitCode = 1;
    if (save && !r.isError) console.log(textOf(await s.call("save_place", { studio_id })));
  } catch (e) {
    console.error(e.message);
    process.exitCode = 1;
  } finally {
    s.close();
  }
})();
