#!/usr/bin/env node
// Renders the 1024 master for Manabee's launcher icon from the 3D critter (never the 2D sticker).
// Ported from Kaopop's tool/render_icon.mjs (stagfoo/thistledown).
//
// The pose is Al's call of 26 Dec 2026 (tk-c848): "default sitting-down thinking pose (favourite) for all
// shelf mascots via stagfoo-design". That is the pose Al approved for Kaopop on 24 Dec: the pinned critter
// (Manabee: seed 207415, the gene from stagfoo-design tokens.json mascots, copied to
// assets/icon/manabee-gene-207415.json) with the empty face, sitting (vinish.dev's "Sitting On Ground"
// clip, the shelf apps' empty-state move and playkit's "sit"), three-quarter view. The frame is stagfoo-design web/critter3d.js
// critterPNG's own pixels, sticker rim and all; nothing is redrawn.
//
// How: the stagfoo-design commit in DESIGN_REF is exported (git archive) from the local clone, a page
// served next to its web/ files calls critterPNG in headless Chrome, and the PNG comes back here. It's
// centred on Night's obsidian (Manabee is a night app) and written as
// assets/icon/manabee-icon-1024.png; tool/make_icons.py cuts
// every launcher size and the Play 512 from that.
//
// Needs: google-chrome, git, Pillow (python3), network for three.js (jsdelivr).
// Usage:  node tool/render_icon.mjs [path/to/stagfoo-design]  (default ../stagfoo-design)
//         AT=0.6 node tool/render_icon.mjs   (a different moment of the clip; FRAMES=1 writes a strip of
//         candidate moments to the scratch folder instead, to pick from)
import { execFileSync, spawn } from "node:child_process";
import { createServer } from "node:http";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname, extname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const DESIGN = resolve(args.find((a) => !a.startsWith("--")) || join(ROOT, "..", "stagfoo-design"));
const DESIGN_REF = "ebc323a"; // stagfoo-design origin/main, 2026-12-26 (the pin in tokens.json mascots)
const GENE = JSON.parse(readFileSync(join(ROOT, "assets", "icon", "manabee-gene-207415.json"), "utf8"));
const MOVE = "Sitting On Ground";
const AT = process.env.FRAMES ? [0.15, 0.3, 0.45, 0.6, 0.75, 0.9] : [+(process.env.AT || 0.6)];
const OUT = join(ROOT, "assets", "icon", "manabee-icon-1024.png");
const BG = "#0D0D11"; // Night obsidian, the app's own ground (C.ground)

const page = () => `<!doctype html><meta charset="utf-8"><body><script type="module">
import { critterPNG } from "./critter3d.js";
const post = (p, b) => fetch(p, { method: "POST", body: b });
try {
  const gene = ${JSON.stringify(GENE)};
  for (const at of ${JSON.stringify(AT)}) {
    const r = await critterPNG({ gene, name: "manabee", mood: "empty", move: ${JSON.stringify(MOVE)}, at, view: "three-quarter", px: 1024 });
    const url = typeof r === "string" ? r : r.url;
    await post("/png?at=" + at, url.split(",")[1]);
  }
  await post("/done", "ok");
} catch (e) { await post("/done", String(e && e.stack || e)); }
</script>`;

const work = mkdtempSync(join(tmpdir(), "manabee-icon-"));
try {
  try { execFileSync("git", ["-C", DESIGN, "cat-file", "-e", DESIGN_REF + "^{commit}"]); }
  catch { execFileSync("git", ["-C", DESIGN, "fetch", "-q", "origin"]); }
  execFileSync("sh", ["-c", `git -C "${DESIGN}" archive ${DESIGN_REF} web | tar -x -C "${work}"`]);
  const web = join(work, "web");
  writeFileSync(join(web, "icon.html"), page());
  const pngs = {};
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
        if (u.pathname === "/png") pngs[u.searchParams.get("at")] = Buffer.from(body, "base64");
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
  const chrome = spawn("google-chrome", ["--headless=new", "--no-first-run", "--no-default-browser-check",
    `--user-data-dir=${join(work, "profile")}`, "--use-angle=swiftshader", "--enable-unsafe-swiftshader",
    "--window-size=800,800", `http://127.0.0.1:${server.address().port}/icon.html`], { stdio: "ignore" });
  const timer = setTimeout(() => finish("timeout"), 3 * 60 * 1000);
  const result = await done;
  clearTimeout(timer);
  const exited = new Promise((r) => chrome.once("exit", r));
  chrome.kill(); await exited; server.close();
  if (result !== "ok") throw new Error("render failed: " + result);

  for (const [at, buf] of Object.entries(pngs)) writeFileSync(join(work, `at-${at}.png`), buf);
  const py = (code, ...a) => execFileSync("python3", ["-I", "-c", code, ...a], { stdio: "inherit" });
  if (process.env.FRAMES) {
    const dir = process.env.SCRATCH || work;
    py(`import sys
from PIL import Image
ims=[Image.open(f).convert("RGBA") for f in sys.argv[2:]]
h=400; ims=[i.resize((round(i.width*h/i.height),h)) for i in ims]
s=Image.new("RGBA",(sum(i.width for i in ims)+20*len(ims),h),"${BG}")
x=0
for i in ims: s.alpha_composite(i,(x,0)); x+=i.width+20
s.save(sys.argv[1])`, join(dir, "icon-frames.png"), ...Object.keys(pngs).map((at) => join(work, `at-${at}.png`)));
    console.log("wrote " + join(dir, "icon-frames.png") + " (moments " + Object.keys(pngs).join(", ") + ")");
  } else {
    // the critter fills 72% of the square's height, centred: inside the circle a launcher's mask leaves
    py(`import sys
from PIL import Image
c=Image.open(sys.argv[1]).convert("RGBA"); c=c.crop(c.getbbox())
s=0.72*1024/max(c.width,c.height); c=c.resize((round(c.width*s),round(c.height*s)),Image.LANCZOS)
m=Image.new("RGBA",(1024,1024),"${BG}")
m.alpha_composite(c,((1024-c.width)//2,(1024-c.height)//2))
m.convert("RGB").save(sys.argv[2])`, join(work, `at-${AT[0]}.png`), OUT);
    console.log("wrote " + OUT);
  }
} finally {
  rmSync(work, { recursive: true, force: true });
}
