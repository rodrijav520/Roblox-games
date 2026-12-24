// Sube modelos .glb a Roblox por Studio, espera la moderacion y los deja en workspace como Import_<Nombre>.
//   node subir.js Nombre=ruta.glb [Nombre2=ruta2.glb ...]      sube e inserta
//   node subir.js Nombre=op:<operationId>                      ya subido: solo espera e inserta
//   node subir.js Nombre=<assetId>                             solo inserta
// La carpeta de los archivos tiene que estar compartida en Assistant Settings -> MCP Permissions -> Local file access.
const path = require("path");
const { openSession, textOf, firstStudioId } = require("./mcp.js");
const CREATOR = process.env.ROBLOX_CREATOR || "12225881403";
// .ogg, .mp3 y .wav suben como audio y no se insertan: solo se imprime su id
const kind = (f) => (/\.(ogg|mp3|wav)$/i.test(f) ? "Audio" : "Model");
const json = (t) => JSON.parse(t.slice(t.indexOf("{")));

(async () => {
  const s = openSession({ warmupMs: 2000, timeoutMs: 60000 });
  try {
    await s.ready;
    const studio_id = await firstStudioId(s);
    const call = async (n, a) => textOf(await s.call(n, { studio_id, ...a }));
    const items = await Promise.all(process.argv.slice(2).map(async (arg) => {
      const i = arg.indexOf("=");
      const name = arg.slice(0, i), src = arg.slice(i + 1);
      if (/^\d+$/.test(src)) return { name, id: src };
      if (src.startsWith("op:")) return { name, op: src.slice(3) };
      const r = await call("open_cloud_invoke", {
        method: "POST", endpoint: "/assets/v1/assets", scopes: ["asset:read", "asset:write"],
        body: JSON.stringify({ request: { assetType: kind(src), displayName: name, description: kind(src) === "Audio" ? "Game audio" : "Store prop", creationContext: { creator: { userId: CREATOR } } } }),
        files: [{ name: "fileContent", path: path.resolve(src) }],
      });
      if (!/200 OK/.test(r)) throw new Error(name + ": " + r);
      const op = json(r).operationId;
      console.log(name, "subiendo, op:" + op);
      return { name, op, audio: kind(src) === "Audio" };
    }));
    const t0 = Date.now();
    while (items.some((x) => !x.id) && Date.now() - t0 < 45000) {
      for (const x of items.filter((y) => !y.id)) {
        const j = json(await call("open_cloud_invoke", { method: "GET", endpoint: "/assets/v1/operations/" + x.op, scopes: ["asset:read"] }));
        if (j.error) throw new Error(x.name + ": " + JSON.stringify(j.error));
        if (j.done) {
          x.id = j.response.assetId;
          console.log(x.name, x.id, j.response.moderationResult && j.response.moderationResult.moderationState);
        }
      }
      if (items.some((x) => !x.id)) await new Promise((r) => setTimeout(r, 2000));
    }
    for (const x of items) {
      if (x.audio && x.id) continue;
      if (!x.id) console.log(x.name, "sigue pendiente: node subir.js " + x.name + "=op:" + x.op);
      else console.log((await call("insert_asset", { datamodel_type: "Edit", assetId: String(x.id), assetName: "Import_" + x.name, assetType: "Model" })).slice(0, 120));
    }
  } catch (e) {
    console.log("FALLO", e.message);
    process.exitCode = 1;
  } finally {
    s.close();
    process.exit();
  }
})();
