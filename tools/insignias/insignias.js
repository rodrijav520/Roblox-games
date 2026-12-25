// node tools/insignias/insignias.js <carpeta de playwright>   ->  docs/insignias/<Nombre>.png
const path = require("path");
const fs = require("fs");
const { pathToFileURL } = require("url");
const { chromium } = require(process.argv[2] || "playwright");

(async () => {
  const out = path.join(__dirname, "..", "..", "docs", "insignias");
  fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch({ channel: "msedge" });
  const p = await b.newPage({ viewport: { width: 2560, height: 512 } });
  await p.goto(pathToFileURL(path.join(__dirname, "insignias.html")).href);
  for (const e of await p.$$(".pin")) {
    await p.screenshot({ path: path.join(out, (await e.getAttribute("id")) + ".png"), clip: await e.boundingBox(), omitBackground: true });
  }
  await p.screenshot({ path: path.join(out, "hoja.png") });
  await b.close();
})();
