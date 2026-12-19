// Mete en Studio los scripts de un commit del repo, como lo haria Rojo, sin sacar archivos al disco.
// El repo debe estar clonado en ../roblox-games (puede ser --no-checkout).
// node sync.js <sha> all                     -> todo: scripts, RemoteEvents, mapa y borra scripts que ya no existen
// node sync.js <sha> <ruta> [<ruta> ...]     -> solo esos archivos (map/BuildMap.lua reconstruye el mapa)
// Agregar --save para guardar el place despues.
const { execFileSync } = require("child_process");
const path = require("path");
const { openSession, textOf, firstStudioId } = require("./mcp");

const repo = path.join(__dirname, "..", "roblox-games");
const argv = process.argv.slice(2);
const save = argv.includes("--save");
const [sha, ...wanted] = argv.filter((a) => a !== "--save");
if (!/^[0-9a-f]{40}$/.test(sha || "")) {
  console.error("Uso: node sync.js <sha completo> all|rutas...");
  process.exit(1);
}
const all = wanted.includes("all");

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

let code = `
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
code += `return "Sincronizado: " .. table.concat(log, ", ")\n`;

(async () => {
  const s = openSession();
  try {
    await s.ready;
    const studio_id = await firstStudioId(s);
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
