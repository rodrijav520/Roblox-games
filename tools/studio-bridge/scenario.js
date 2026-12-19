// node scenario.js <pasos.json>
// Pasos: {"wait":s} {"luau":"Client|Server|Edit","code":"..."} {"keys":[...user_keyboard_input actions]}
//        {"capture":"nombre"} {"output":true}. Siempre arranca Play al inicio y lo detiene al final.
const fs = require("fs");
const path = require("path");
const { openSession, textOf, firstStudioId } = require("./mcp");

const steps = JSON.parse(fs.readFileSync(process.argv[2], "utf8").replace(/^\uFEFF/, ""));
const outDir = path.join(__dirname, "out");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  const s = openSession();
  let studio_id;
  try {
    await s.ready;
    studio_id = await firstStudioId(s);
    console.log(textOf(await s.call("start_stop_play", { studio_id, is_start: true })));
    for (const st of steps) {
      if (st.wait) await sleep(st.wait * 1000);
      else if (st.luau) console.log(`--- ${st.luau} ---\n` + textOf(await s.call("execute_luau", { studio_id, datamodel_type: st.luau, code: st.code })));
      else if (st.keys) console.log(textOf(await s.call("user_keyboard_input", { studio_id, datamodel_type: "Client", actions: st.keys })));
      else if (st.output) console.log("--- output ---\n" + textOf(await s.call("get_console_output", { studio_id })));
      else if (st.capture) {
        const r = await s.call("screen_capture", { studio_id, datamodel_type: "Client", capture_id: "ScreenCapture_1" });
        for (const c of r.content || []) {
          if (c.type !== "image") continue;
          fs.mkdirSync(outDir, { recursive: true });
          const file = path.join(outDir, `${st.capture}.png`);
          fs.writeFileSync(file, Buffer.from(c.data, "base64"));
          console.log("[imagen] " + file);
        }
      }
    }
  } catch (e) {
    console.error(e.message);
    process.exitCode = 1;
  } finally {
    try { if (studio_id) console.log(textOf(await s.call("start_stop_play", { studio_id, is_start: false }))); } catch (e) { console.error(e.message); }
    s.close();
  }
})();
