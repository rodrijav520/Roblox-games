// node studio.js list
// node studio.js call <tool> [args.json]
// Si falta studio_id se usa el primer Studio conectado. Una clave "x@file" se reemplaza por el contenido del archivo.
const fs = require("fs");
const path = require("path");
const { openSession, firstStudioId } = require("./mcp");

const [, , mode, tool, argsFile] = process.argv;
const outDir = path.join(__dirname, "out");

function loadArgs(file) {
  if (!file) return {};
  const base = path.dirname(path.resolve(file));
  const obj = JSON.parse(fs.readFileSync(file, "utf8"));
  for (const k of Object.keys(obj)) {
    if (k.endsWith("@file")) {
      obj[k.slice(0, -5)] = fs.readFileSync(path.resolve(base, obj[k]), "utf8");
      delete obj[k];
    }
  }
  return obj;
}

function printResult(result) {
  for (const c of result.content || []) {
    if (c.type === "text") console.log(c.text);
    else if (c.type === "image") {
      fs.mkdirSync(outDir, { recursive: true });
      const ext = (c.mimeType || "image/png").split("/")[1];
      const file = path.join(outDir, `capture-${Date.now()}.${ext}`);
      fs.writeFileSync(file, Buffer.from(c.data, "base64"));
      console.log("[imagen] " + file);
    } else console.log(JSON.stringify(c));
  }
  if (result.isError) process.exitCode = 1;
}

(async () => {
  const s = openSession();
  try {
    await s.ready;
    if (mode === "list") {
      const r = await s.listTools();
      for (const t of r.tools) console.log("## " + t.name + "\n" + JSON.stringify(t.inputSchema) + "\n");
      return;
    }
    const args = loadArgs(argsFile);
    if (tool !== "list_roblox_studios" && !args.studio_id) args.studio_id = await firstStudioId(s);
    printResult(await s.call(tool, args));
  } catch (e) {
    console.error(e.message);
    process.exitCode = 1;
  } finally {
    s.close();
  }
})();
