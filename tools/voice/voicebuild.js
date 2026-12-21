// Arma las voces del juego a partir de los audios generados con ElevenLabs (fal.ai).
// Corre en la PC (necesita node y ffmpeg). Carpeta de trabajo: ./voice junto a este script o la que diga VOICE_DIR.
//
//   node voicebuild.js fetch jobs.json      baja cada audio a voice/raw/<key>.mp3
//   node voicebuild.js split jobs.json      corta cada audio en frases (por silencios) -> voice/clips/<lineId>.wav
//   node voicebuild.js sprites <en|es>      junta las frases en archivos largos (sprites) -> voice/sprites/<lang>_<n>.mp3
//                                           y voice/manifest_<lang>.json con {s, t, d} de cada frase
//   node voicebuild.js lua uploaded.json    escribe voice/VoiceLines.lua con los ids subidos ({"<archivo>": assetId})
//
// jobs.json: [{"key": "es_Louie", "lang": "es", "url": "https://...", "lines": ["N_Louie_1", "N_Louie_2", ...]}]
// Un trabajo con varias frases se generó con pausas largas entre frase y frase; si el número de cortes no coincide,
// se avisa y esas frases se tienen que generar una por una.

const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");

const ROOT = path.resolve(process.env.VOICE_DIR || path.join(__dirname, "voice"));
const RAW = path.join(ROOT, "raw");
const CLIPS = path.join(ROOT, "clips");
const SPRITES = path.join(ROOT, "sprites");
const GAP = 0.35;           // silencio entre frases dentro de un sprite
const SPRITE_MAX = 290;     // segundos por sprite
const RATE = 44100;

function ff(args) {
  return execFileSync("ffmpeg", ["-hide_banner", "-y", ...args], { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], maxBuffer: 64 << 20 });
}
function duration(file) {
  const out = execFileSync("ffprobe", ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", file], { encoding: "utf8" });
  return parseFloat(out.trim());
}
function silences(file) {
  // ffmpeg escribe el resultado de silencedetect en stderr
  let log = "";
  try {
    const r = require("child_process").spawnSync("ffmpeg", ["-hide_banner", "-i", file, "-af", "silencedetect=noise=-42dB:d=0.55", "-f", "null", "-"], { encoding: "utf8" });
    log = r.stderr || "";
  } catch (e) {
    log = String(e.stderr || "");
  }
  const out = [];
  let start = null;
  for (const line of log.split(/\r?\n/)) {
    let m = line.match(/silence_start: ([\d.]+)/);
    if (m) start = parseFloat(m[1]);
    m = line.match(/silence_end: ([\d.]+)/);
    if (m && start !== null) {
      out.push([start, parseFloat(m[1])]);
      start = null;
    }
  }
  return out;
}
// Recorta silencio al principio y al final, normaliza volumen, mono 44.1 kHz
const CLEAN = "silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.04," +
  "areverse,silenceremove=start_periods=1:start_threshold=-48dB:start_silence=0.06,areverse," +
  "loudnorm=I=-16:TP=-1.5:LRA=11";

async function fetchAll(jobs) {
  fs.mkdirSync(RAW, { recursive: true });
  for (const j of jobs) {
    const dest = path.join(RAW, j.key + ".mp3");
    if (fs.existsSync(dest) && fs.statSync(dest).size > 1000) continue;
    const res = await fetch(j.url);
    if (!res.ok) {
      console.log("FALLO " + j.key + " " + res.status);
      continue;
    }
    fs.writeFileSync(dest, Buffer.from(await res.arrayBuffer()));
    console.log("ok " + j.key);
  }
}

function splitAll(jobs) {
  fs.mkdirSync(CLIPS, { recursive: true });
  const bad = [];
  for (const j of jobs) {
    const src = path.join(RAW, j.key + ".mp3");
    if (!fs.existsSync(src)) {
      bad.push(j.key + " (sin audio)");
      continue;
    }
    if (j.lines.length === 1) {
      ff(["-i", src, "-af", CLEAN, "-ar", String(RATE), "-ac", "1", path.join(CLIPS, `${j.lang}_${j.lines[0]}.wav`)]);
      continue;
    }
    const total = duration(src);
    // Silencios internos (no los del principio ni del final), los mas largos primero
    const sil = silences(src).filter(([a, b]) => a > 0.15 && b < total - 0.15);
    const need = j.lines.length - 1;
    if (sil.length < need) {
      bad.push(`${j.key} (${sil.length + 1} partes, se esperaban ${j.lines.length})`);
      continue;
    }
    const cuts = sil.map(([a, b]) => ({ a, b, len: b - a })).sort((x, y) => y.len - x.len).slice(0, need).sort((x, y) => x.a - y.a);
    let from = 0;
    j.lines.forEach((id, i) => {
      const to = i < need ? cuts[i].a + 0.05 : total;
      ff(["-ss", from.toFixed(3), "-to", to.toFixed(3), "-i", src, "-af", CLEAN, "-ar", String(RATE), "-ac", "1", path.join(CLIPS, `${j.lang}_${id}.wav`)]);
      if (i < need) from = Math.max(0, cuts[i].b - 0.05);
    });
    if (sil.length > need) console.log(`aviso ${j.key}: ${sil.length + 1} partes para ${j.lines.length} frases, se usaron los ${need} silencios mas largos`);
  }
  if (bad.length) console.log("REVISAR:\n" + bad.join("\n"));
  else console.log("todo cortado");
}

function buildSprites(lang) {
  fs.mkdirSync(SPRITES, { recursive: true });
  const files = fs.readdirSync(CLIPS).filter((f) => f.startsWith(lang + "_") && f.endsWith(".wav")).sort();
  const manifest = { sprites: [], lines: {} };
  let group = [];
  let t = 0;
  const flush = () => {
    if (!group.length) return;
    const n = manifest.sprites.length + 1;
    const name = `${lang}_${n}.mp3`;
    const silence = path.join(SPRITES, "_gap.wav");
    ff(["-f", "lavfi", "-i", `anullsrc=r=${RATE}:cl=mono`, "-t", String(GAP), silence]);
    const list = path.join(SPRITES, `_list_${lang}_${n}.txt`);
    const lines = [];
    for (const g of group) {
      lines.push(`file '${path.join(CLIPS, g).replace(/\\/g, "/")}'`);
      lines.push(`file '${silence.replace(/\\/g, "/")}'`);
    }
    fs.writeFileSync(list, lines.join("\n"));
    ff(["-f", "concat", "-safe", "0", "-i", list, "-ac", "1", "-ar", String(RATE), "-c:a", "libmp3lame", "-q:a", "3", path.join(SPRITES, name)]);
    manifest.sprites.push(name);
    group = [];
    t = 0;
  };
  for (const f of files) {
    const d = duration(path.join(CLIPS, f));
    if (t + d > SPRITE_MAX) flush();
    const id = f.slice(lang.length + 1, -4);
    manifest.lines[id] = { s: manifest.sprites.length + 1, t: +t.toFixed(3), d: +d.toFixed(3) };
    group.push(f);
    t += d + GAP;
  }
  flush();
  fs.writeFileSync(path.join(ROOT, `manifest_${lang}.json`), JSON.stringify(manifest, null, 1));
  console.log(`${lang}: ${Object.keys(manifest.lines).length} frases en ${manifest.sprites.length} sprites`);
  for (const s of manifest.sprites) console.log("  " + s + " " + duration(path.join(SPRITES, s)).toFixed(1) + " s");
}

function writeLua(uploaded) {
  const langs = ["en", "es"];
  const out = ["-- VoiceLines (ModuleScript). Generado por tools/voice/voicebuild.js: no editar a mano.",
    "-- Sprites: audios largos subidos a Roblox. Lines[id][idioma] = {s = sprite, t = inicio (s), d = duracion (s)}.",
    "return {", "\tSprites = {"];
  const lines = {};
  for (const lang of langs) {
    const mf = path.join(ROOT, `manifest_${lang}.json`);
    if (!fs.existsSync(mf)) continue;
    const m = JSON.parse(fs.readFileSync(mf, "utf8"));
    out.push(`\t\t${lang} = {` + m.sprites.map((s) => `"rbxassetid://${uploaded[s] || 0}"`).join(", ") + "},");
    for (const [id, v] of Object.entries(m.lines)) {
      lines[id] = lines[id] || {};
      lines[id][lang] = v;
    }
  }
  out.push("\t},", "\tLines = {");
  for (const id of Object.keys(lines).sort()) {
    const parts = Object.entries(lines[id]).map(([lang, v]) => `${lang} = {s = ${v.s}, t = ${v.t}, d = ${v.d}}`);
    out.push(`\t\t["${id}"] = {${parts.join(", ")}},`);
  }
  out.push("\t},", "}", "");
  fs.writeFileSync(path.join(ROOT, "VoiceLines.lua"), out.join("\n"));
  console.log("VoiceLines.lua: " + Object.keys(lines).length + " frases");
}

(async () => {
  const [, , cmd, arg] = process.argv;
  if (cmd === "fetch") await fetchAll(JSON.parse(fs.readFileSync(arg, "utf8")));
  else if (cmd === "split") splitAll(JSON.parse(fs.readFileSync(arg, "utf8")));
  else if (cmd === "sprites") buildSprites(arg);
  else if (cmd === "lua") writeLua(JSON.parse(fs.readFileSync(arg, "utf8")));
  else console.log("uso: fetch|split jobs.json, sprites en|es, lua uploaded.json");
})();
