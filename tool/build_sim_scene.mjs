#!/usr/bin/env node
// Builds assets/simulation/scene.html, the Simulation tab's live 3D scene (tk-155c), as one file the
// app's WebView loads with no network: tool/sim_scene/scene.js, bundled with three.js r128 (the version
// stagfoo-design's critter3d.js is written against), stagfoo-design's critter code at DESIGN_REF, the
// two critters' genes (assets/simulation/critters.json) and the mocap clips the scene plays.
//
// critter3d.js imports three.js from jsdelivr; here that import is pointed at the npm package, so the
// app never fetches it. applyClip (posing a rig from a clip) isn't exported upstream yet, so the copy
// built from gets an export line added.
//
// Needs: node, npm, git, network for npm (three, esbuild) at build time only.
// Usage:  node tool/build_sim_scene.mjs [path/to/stagfoo-design]   (default ../stagfoo-design)
import { execFileSync } from "node:child_process";
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, appendFileSync, rmSync, renameSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const args = process.argv.slice(2);
const DESIGN = resolve(args.find((a) => !a.startsWith("--")) || join(ROOT, "..", "stagfoo-design"));
const DESIGN_REF = "4faf680"; // stagfoo-design origin/main, 2026-12-26; the genes were made at this commit too
const THREE_VERSION = "0.128.0";
const ESBUILD_VERSION = "0.24.2";
// vinish.dev clips the scene plays (web/moves/vinish.json, CC BY 4.0)
const CLIPS = ["Idle", "Walk", "Jump", "Cheering"];

const work = mkdtempSync(join(tmpdir(), "manabee-scene-"));
try {
  try { execFileSync("git", ["-C", DESIGN, "cat-file", "-e", DESIGN_REF + "^{commit}"]); }
  catch { execFileSync("git", ["-C", DESIGN, "fetch", "-q", "origin"]); }
  execFileSync("sh", ["-c", `git -C "${DESIGN}" archive ${DESIGN_REF} web | tar -x -C "${work}"`]);
  renameSync(join(work, "web"), join(work, "design"));
  appendFileSync(join(work, "design", "critter3d.js"), "\nexport { applyClip };\n");
  // critter.js fetches stagfoo.com's shape library with a top-level await when served over http(s). The
  // app is offline and both genes use built-in shapes, so that line is dropped (an IIFE can't await anyway).
  const cj = join(work, "design", "critter.js"), lib = readFileSync(cj, "utf8");
  const tla = /^if \(.*\) await loadShapeLibrary\(\);$/m;
  if (!tla.test(lib)) throw new Error("critter.js: the shape-library await moved; update this tool");
  writeFileSync(cj, lib.replace(tla, ""));

  execFileSync("npm", ["init", "-y"], { cwd: work, stdio: "ignore" });
  execFileSync("npm", ["install", "--no-audit", "--no-fund", "--silent", `three@${THREE_VERSION}`, `esbuild@${ESBUILD_VERSION}`],
    { cwd: work, stdio: "inherit" });

  const genes = JSON.parse(readFileSync(join(ROOT, "assets", "simulation", "critters.json"), "utf8"));
  delete genes.$about;
  const moves = JSON.parse(readFileSync(join(work, "design", "moves", "vinish.json"), "utf8"));
  const all = moves.clips || moves, clips = {};
  for (const name of CLIPS) { if (!all[name]) throw new Error("no clip " + name); clips[name] = all[name]; }

  mkdirSync(join(work, "sim"));
  const src = readFileSync(join(ROOT, "tool", "sim_scene", "scene.js"), "utf8")
    .replace("__GENES__", JSON.stringify(genes))
    .replace("__CLIPS__", JSON.stringify(clips));
  writeFileSync(join(work, "sim", "scene.js"), src);

  const esbuild = createRequire(join(work, "package.json"))("esbuild");
  const threeModule = join(work, "node_modules", "three", "build", "three.module.js");
  const result = await esbuild.build({
    entryPoints: [join(work, "sim", "scene.js")],
    // import.meta.url (used for the shape library's and moves' addresses, neither fetched here)
    define: { "import.meta.url": JSON.stringify("file:///android_asset/scene/") },
    bundle: true, format: "iife", minify: true, write: false, target: "es2019", legalComments: "none",
    plugins: [{
      name: "three-local",
      setup(b) {
        b.onResolve({ filter: /^(three|https:\/\/cdn\.jsdelivr\.net\/npm\/three@.*\/three\.module\.js)$/ }, () => ({ path: threeModule }));
        // nothing else may come off the network
        b.onResolve({ filter: /^https?:/ }, (a) => ({ errors: [{ text: "network import: " + a.path }] }));
      },
    }],
  });
  const js = result.outputFiles[0].text.replace(/<\/script/gi, "<\\/script");
  const html = `<!doctype html>
<html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<!-- Built by tool/build_sim_scene.mjs from tool/sim_scene/scene.js, stagfoo-design ${DESIGN_REF}, three.js ${THREE_VERSION}. Do not edit. -->
<style>html,body{margin:0;height:100%;overflow:hidden;background:#9fd7ff;touch-action:none}canvas{display:block}</style>
</head><body><script>${js}</script></body></html>
`;
  const out = join(ROOT, "assets", "simulation", "scene.html");
  writeFileSync(out, html);
  console.log(`assets/simulation/scene.html: ${(html.length / 1024).toFixed(0)} KB`);
} finally {
  rmSync(work, { recursive: true, force: true });
}
