#!/usr/bin/env node
// Renders the Simulation tab's two critters, Ari-kun and Maki-chan, as looping transparent animated
// WebPs (plus a still of each), from the real 3D critter, never a 2D drawing (tk-6dc5).
//
// Every frame is the web canvas's own pixels: stagfoo-design web/critter3d.js <sf-critter3d>, the same
// three.js model and kaomoji faces the design page draws. Flutter only places, scales and stacks the
// finished pictures, so a critter always moves as one piece and its limbs can't come apart. The pattern
// is Kaopop's tool/render_mascot.mjs (itself Filefoto's tool/state_critters.mjs).
//
// Neither critter has a pin in stagfoo-design's tokens, so each is the critter its name gives
// (mascotGene("Ari-kun"), mascotGene("Maki-chan")): the stagfoo rule for anything without a pin. The genes
// the page resolved are written to assets/simulation/critters.json, so the pictures can be traced back
// to them, and to pin a different critter you put its gene in GENES below and re-render.
//
// The motion is the critter's own procedural idle (critter.js motion(), move="none"): a breath, a lagged
// sway, the arms easing, a blink. Each loop is two whole breaths, so it's seamless.
//
// Writes assets/simulation/<shot>.webp (the loop) and <shot>.png (its first frame), and critters.json.
// Used by lib/simulation/sim_critter.dart.
//
// Needs: google-chrome, img2webp (libwebp), git, network for three.js (jsdelivr).
// Usage:  node tool/render_sim_critters.mjs [path/to/stagfoo-design]   (default ../stagfoo-design)
import { execFileSync, spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, rmSync, readdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname, extname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const DESIGN = resolve(args.find((a) => !a.startsWith("--")) || join(ROOT, "..", "stagfoo-design"));
// stagfoo-design's commit, pinned so a re-render gives the same pictures.
const DESIGN_REF = "4faf680"; // origin/main, 2026-12-26

// who: the name the critter is generated from, or a gene to pin instead (null = from the name)
const GENES = {
  ari: { name: "Ari-kun", gene: null },
  maki: { name: "Maki-chan", gene: null },
};
// shot: [who, mood, view, css px tall at 2x]. Both drawn at the same size: the scene scales them by depth.
const SHOTS = {
  ari_idle: ["ari", "idle", "three-quarter", 200],
  ari_happy: ["ari", "happy", "three-quarter", 200], // a right answer
  maki_idle: ["maki", "idle", "three-quarter", 200],
  maki_happy: ["maki", "happy", "three-quarter", 200],
};
const ONLY = process.env.ONLY ? process.env.ONLY.split(",") : null;
const JOBS = Object.entries(SHOTS)
  .filter(([name]) => !ONLY || ONLY.includes(name))
  .map(([name, [who, mood, view, size]]) => ({ name, who, mood, view, size }));
const FPS = 24, DPR = 2, LOOP = 4.8; // critter.js motion(): a breath every 2.4 s, two a loop

const work = mkdtempSync(join(tmpdir(), "manabee-sim-"));
try {
  try { execFileSync("git", ["-C", DESIGN, "cat-file", "-e", DESIGN_REF + "^{commit}"]); }
  catch { execFileSync("git", ["-C", DESIGN, "fetch", "-q", "origin"]); }
  execFileSync("sh", ["-c", `git -C "${DESIGN}" archive ${DESIGN_REF} web | tar -x -C "${work}"`]);
  const web = join(work, "web"), frames = join(work, "frames");
  mkdirSync(frames);
  writeFileSync(join(web, "capture.html"), capturePage());

  const meta = {};
  let genes = {};
  let finish;
  const done = new Promise((r) => (finish = r));
  const types = { ".html": "text/html", ".js": "text/javascript", ".json": "application/json", ".css": "text/css" };
  const server = createServer((req, res) => {
    const u = new URL(req.url, "http://x");
    if (req.method === "POST") {
      const chunks = [];
      req.on("data", (c) => chunks.push(c));
      req.on("end", () => {
        const body = Buffer.concat(chunks).toString();
        if (u.pathname === "/frame") {
          const name = u.searchParams.get("name"), i = +u.searchParams.get("i");
          mkdirSync(join(frames, name), { recursive: true });
          writeFileSync(join(frames, name, String(i).padStart(4, "0") + ".png"), Buffer.from(body, "base64"));
        } else if (u.pathname === "/meta") Object.assign(meta, JSON.parse(body));
        else if (u.pathname === "/genes") genes = JSON.parse(body);
        else if (u.pathname === "/log") console.log("  page:", body);
        else if (u.pathname === "/done") finish(body);
        res.end("ok");
      });
      return;
    }
    try {
      const f = join(web, decodeURIComponent(u.pathname)), body = readFileSync(f);
      res.writeHead(200, { "content-type": types[extname(f)] || "application/octet-stream" });
      res.end(body);
    } catch { res.writeHead(404); res.end(); }
  });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const url = `http://127.0.0.1:${server.address().port}/capture.html`;
  console.log(`==> stagfoo-design ${DESIGN_REF}, ${JOBS.length} loops`);
  const chrome = spawn("google-chrome", ["--headless=new", "--no-first-run", "--no-default-browser-check",
    `--user-data-dir=${join(work, "profile")}`, "--use-angle=swiftshader", "--enable-unsafe-swiftshader",
    // reduced motion: the live critters wait for draw() calls instead of ticking on their own
    "--force-prefers-reduced-motion", `--force-device-scale-factor=${DPR}`, "--window-size=800,800", url], { stdio: "ignore" });
  const timer = setTimeout(() => finish("timeout"), 10 * 60 * 1000);
  const result = await done;
  clearTimeout(timer);
  const exited = new Promise((r) => chrome.once("exit", r));
  chrome.kill(); await exited; server.close();
  if (result !== "ok") throw new Error("capture failed: " + result);

  const out = join(ROOT, "assets", "simulation");
  mkdirSync(out, { recursive: true });
  for (const { name } of JOBS) {
    const dir = join(frames, name), files = readdirSync(dir).sort().map((f) => join(dir, f));
    if (!files.length || !meta[name]) throw new Error("no frames for " + name);
    execFileSync("img2webp", ["-loop", "0", "-min_size", "-lossy", "-q", "82", "-m", "6", "-d", String(Math.round(1000 / FPS)),
      ...files, "-o", join(out, name + ".webp")]);
    writeFileSync(join(out, name + ".png"), readFileSync(files[0]));
    console.log(`  assets/simulation/${name}.webp: ${files.length} frames, ${meta[name].w}x${meta[name].h}`);
  }
  writeFileSync(join(out, "critters.json"), JSON.stringify({
    $about: "Genes the Simulation tab's critters were rendered from (tool/render_sim_critters.mjs, stagfoo-design " + DESIGN_REF + ").",
    ...genes,
  }, null, 2) + "\n");
} finally {
  rmSync(work, { recursive: true, force: true });
}

function capturePage() {
  return `<!doctype html><meta charset="utf-8"><body style="margin:0;background:transparent">
<div id="host"></div>
<script type="module">
import "./critter3d.js";
import { mascotGene } from "./critter.js";
const post = (p, b) => fetch(p, { method: "POST", body: b });
const who = ${JSON.stringify(GENES)}, jobs = ${JSON.stringify(JOBS)}, FPS = ${FPS}, LOOP = ${LOOP};
try {
  if (document.fonts) await document.fonts.ready;
  const genes = {};
  for (const [k, { name, gene }] of Object.entries(who)) genes[k] = { name, gene: gene || mascotGene(name) };
  await post("/genes", JSON.stringify(genes));
  const meta = {};
  for (const { name, who: w, mood, view, size } of jobs) {
    const host = document.getElementById("host");
    host.innerHTML = "";
    const el = document.createElement("sf-critter3d");
    for (const [k, v] of Object.entries({ gene: JSON.stringify(genes[w].gene), mood, view, size, move: "none" })) el.setAttribute(k, v);
    host.append(el);
    let c; for (let k = 0; k < 400 && !(c = el._live); k++) await new Promise((r) => setTimeout(r, 25));
    if (!c) throw new Error("no live critter for " + name);
    // the pose and face stay the mood's; the motion is the calm breath (happy would hop)
    if (mood === "happy") c.mood = "idle";
    const n = Math.round(LOOP * FPS), W = c.canvas.width, H = c.canvas.height, shots = [];
    let x0 = W, x1 = -1, y0 = H, y1 = -1;
    for (let i = 0; i < n; i++) {
      c.draw(0, i / FPS);
      const d = c.g.getImageData(0, 0, W, H);
      shots.push(d);
      for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if (d.data[(y * W + x) * 4 + 3] > 4) {
        if (x < x0) x0 = x; if (x > x1) x1 = x; if (y < y0) y0 = y; if (y > y1) y1 = y; }
    }
    x0 = Math.max(0, x0 - 2); y0 = Math.max(0, y0 - 2); x1 = Math.min(W - 1, x1 + 2); y1 = Math.min(H - 1, y1 + 2);
    const cw = x1 - x0 + 1, ch = y1 - y0 + 1, cv = document.createElement("canvas"); cv.width = cw; cv.height = ch;
    const g = cv.getContext("2d");
    for (let i = 0; i < shots.length; i++) {
      g.clearRect(0, 0, cw, ch); g.putImageData(shots[i], -x0, -y0);
      await post("/frame?name=" + name + "&i=" + i, cv.toDataURL("image/png").split(",")[1]);
    }
    meta[name] = { frames: n, w: cw, h: ch };
    await post("/log", name + " " + n + " frames " + cw + "x" + ch);
  }
  await post("/meta", JSON.stringify(meta));
  await post("/done", "ok");
} catch (e) { await post("/done", String(e && e.stack || e)); }
</script>`;
}
