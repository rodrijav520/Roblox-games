// Arma en Studio criaturas ya importadas (workspace.Import_<Nombre>) y borra el Import_ que uso.
//   node tools/monsters/armar.js Pete Tomas ...      necesita docs/modelos/<Nombre>.json (lo deja monsters.py)
const fs = require("fs");
const path = require("path");
const { openSession, textOf, firstStudioId } = require("../studio-bridge/mcp.js");
const ROOT = path.resolve(__dirname, "..", "..");

(async () => {
  const s = openSession({ warmupMs: 2000, timeoutMs: 60000 });
  try {
    await s.ready;
    const studio_id = await firstStudioId(s);
    const src = fs.readFileSync(path.join(__dirname, "armar.luau"), "utf8").replace("local NAME, JSON = ...", "");
    for (const n of process.argv.slice(2)) {
      const j = fs.readFileSync(path.join(ROOT, "docs", "modelos", n + ".json"), "utf8");
      const code = `local NAME, JSON = "${n}", [==[${j}]==]\nlocal function build()\n${src}\nend\nlocal r = build()\nfor _, c in workspace:GetChildren() do if c.Name == "Import_" .. NAME then c:Destroy() end end\nreturn r`;
      const r = await s.call("execute_luau", { studio_id, datamodel_type: "Edit", code });
      console.log(textOf(r));
      if (r.isError) process.exitCode = 1;
    }
  } catch (e) {
    console.log("FALLO", e.message);
    process.exitCode = 1;
  } finally {
    s.close();
    process.exit();
  }
})();
