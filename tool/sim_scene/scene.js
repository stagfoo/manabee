// The Simulation tab's live 3D scene (tk-155c): a little stage in a little world, and Ari-kun and
// Maki-chan on it as live three.js critters (stagfoo-design web/critter3d.js buildRig, the same rig
// and kaomoji faces as everywhere else), walking, hopping and cheering with vinish.dev's mocap clips.
//
// Bundled into assets/simulation/scene.html by tool/build_sim_scene.mjs, which inlines three.js, the
// critter code, the two genes and the clips used, so the scene runs with no network.
//
// The Dart side (lib/simulation/) decides where everyone stands and what that means; this only shows
// it. Flutter -> scene: sim.place(spots, instant), sim.cheer(ids), sim.setActive(bool).
// Scene -> Flutter (the SimBridge channel): {type: "ready"}, {type: "moved"}, {type: "error", message}.
import * as THREE from "three";
import { buildRig, applyClip } from "../design/critter3d.js";
import { sanitizeGene, faceFor } from "../design/critter.js";

const post = (m) => { try { window.SimBridge && window.SimBridge.postMessage(JSON.stringify(m)); } catch (_) {} };
window.addEventListener("error", (e) => post({ type: "error", message: String(e.message || e) }));

// ---------------------------------------------------------------- the stage, in world units (metres)
// A spot's x (-1..1) runs left to right, z (0..1) from the front of the stage to the back, y is in
// critter heights (1 = standing on someone's head). Same units as lib/simulation/relations.dart.
const STAGE_W = 1.25, STAGE_D = 2.5, HEIGHT = 1.0;
const worldX = (x) => x * STAGE_W;
const worldZ = (z) => (0.5 - z) * STAGE_D;

const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);

const scene = new THREE.Scene();
scene.background = new THREE.Color(0x9fd7ff);
scene.fog = new THREE.Fog(0x9fd7ff, 12, 26);
const camera = new THREE.PerspectiveCamera(50, 1, 0.1, 60);
camera.position.set(0, 2.3, 3.3);
camera.lookAt(0, 0.4, -0.1);

scene.add(new THREE.HemisphereLight(0xeaf4ff, 0x6b8a4e, 0.75));
const sun = new THREE.DirectionalLight(0xffffff, 0.85);
sun.position.set(3.5, 7, 4);
sun.castShadow = true;
sun.shadow.mapSize.set(1024, 1024);
Object.assign(sun.shadow.camera, { left: -5, right: 5, top: 5, bottom: -5, near: 1, far: 20 });
sun.shadow.bias = -0.0008;
scene.add(sun);

const mat = (color, extra = {}) => new THREE.MeshLambertMaterial({ color, ...extra });
const mesh = (geo, m, { cast = true, receive = true } = {}) => {
  const o = new THREE.Mesh(geo, m); o.castShadow = cast; o.receiveShadow = receive; return o;
};

// grass, and the stage: a raised, rounded wooden-ish platform with a faint grid so depth reads
const grass = mesh(new THREE.PlaneGeometry(60, 60), mat(0x86c96a), { cast: false });
grass.rotation.x = -Math.PI / 2;
scene.add(grass);
{
  const w = STAGE_W * 2 + 1.0, d = STAGE_D + 1.0, r = 0.35, s = new THREE.Shape();
  s.moveTo(-w / 2 + r, -d / 2); s.lineTo(w / 2 - r, -d / 2); s.quadraticCurveTo(w / 2, -d / 2, w / 2, -d / 2 + r);
  s.lineTo(w / 2, d / 2 - r); s.quadraticCurveTo(w / 2, d / 2, w / 2 - r, d / 2); s.lineTo(-w / 2 + r, d / 2);
  s.quadraticCurveTo(-w / 2, d / 2, -w / 2, d / 2 - r); s.lineTo(-w / 2, -d / 2 + r); s.quadraticCurveTo(-w / 2, -d / 2, -w / 2 + r, -d / 2);
  const g = new THREE.ExtrudeGeometry(s, { depth: 0.12, bevelEnabled: false });
  const stage = mesh(g, mat(0xf3e2c3), { cast: false });
  stage.rotation.x = -Math.PI / 2;
  scene.add(stage);
  const grid = new THREE.GridHelper(Math.max(w, d), 12, 0xd9c29a, 0xd9c29a);
  grid.position.y = 0.121; grid.scale.set(w / Math.max(w, d), 1, d / Math.max(w, d));
  grid.material.transparent = true; grid.material.opacity = 0.55;
  scene.add(grid);
}
const FLOOR = 0.12;

// props round the edge: a house, trees, bushes, a fence, rocks. Off the stage, so they never block a critter.
function house(x, z, rot, wall, roof) {
  const g = new THREE.Group();
  const body = mesh(new THREE.BoxGeometry(1.5, 1.1, 1.3), mat(wall)); body.position.y = 0.55; g.add(body);
  const top = mesh(new THREE.ConeGeometry(1.2, 0.8, 4), mat(roof)); top.position.y = 1.5; top.rotation.y = Math.PI / 4; g.add(top);
  const door = mesh(new THREE.BoxGeometry(0.34, 0.56, 0.05), mat(0x7a5236)); door.position.set(0, 0.28, 0.66); g.add(door);
  for (const s of [-1, 1]) { const w = mesh(new THREE.BoxGeometry(0.28, 0.26, 0.05), mat(0xbfe8ff)); w.position.set(s * 0.45, 0.66, 0.66); g.add(w); }
  g.position.set(x, 0, z); g.rotation.y = rot; scene.add(g);
}
function tree(x, z, s = 1) {
  const g = new THREE.Group();
  const trunk = mesh(new THREE.CylinderGeometry(0.09, 0.12, 0.6, 8), mat(0x8a5a3b)); trunk.position.y = 0.3; g.add(trunk);
  const a = mesh(new THREE.ConeGeometry(0.55, 0.9, 10), mat(0x4fa55a)); a.position.y = 0.95; g.add(a);
  const b = mesh(new THREE.ConeGeometry(0.42, 0.7, 10), mat(0x5dbb63)); b.position.y = 1.35; g.add(b);
  g.position.set(x, 0, z); g.scale.setScalar(s); scene.add(g);
}
function bush(x, z, s = 1) {
  const b = mesh(new THREE.SphereGeometry(0.32, 12, 10), mat(0x5fb04f)); b.position.set(x, 0.22 * s, z); b.scale.set(s, s * 0.75, s); scene.add(b);
}
function rock(x, z, s = 1) {
  const r = mesh(new THREE.DodecahedronGeometry(0.2 * s), mat(0xb9b4c4)); r.position.set(x, 0.1 * s, z); r.rotation.set(0.3, x, 0.2); scene.add(r);
}
house(-3.7, -3.2, 0.35, 0xfff6e6, 0x7b52f8);
house(3.9, -3.6, -0.4, 0xeef7ff, 0xff6fae);
tree(-3.6, -0.9, 1.1); tree(3.7, -1.2, 1.25); tree(-1.6, -4.6, 1.3); tree(1.8, -4.9, 1.1); tree(0.1, -5.6, 1.4);
bush(-3.4, 0.8, 1.1); bush(3.5, 0.9, 1); bush(-2.9, 1.9, 0.8); rock(3.0, 2.0, 1.2); rock(-3.6, 2.4, 0.9);
for (let i = -4; i <= 4; i++) {
  const p = mesh(new THREE.BoxGeometry(0.08, 0.45, 0.08), mat(0xffffff)); p.position.set(i * 0.55, 0.22, -2.75); scene.add(p);
}
{ const rail = mesh(new THREE.BoxGeometry(4.6, 0.06, 0.05), mat(0xffffff)); rail.position.set(0, 0.34, -2.75); scene.add(rail); }

// ---------------------------------------------------------------- the critters
const GENES = __GENES__; // { ari: {name, gene}, maki: {...} }, filled in by the build
const CLIPS = __CLIPS__; // the vinish.dev clips used here (CC BY 4.0)
const critters = {};
for (const [id, { gene: g }] of Object.entries(GENES)) {
  const gene = sanitizeGene(g);
  const face = gene.face || faceFor(gene, { mood: "idle" });
  const rig = buildRig(gene, face);
  rig.root.traverse((o) => { if (o.isMesh) { o.castShadow = true; o.receiveShadow = false; } });
  const holder = new THREE.Group();
  const scale = HEIGHT / rig.headTop;
  holder.scale.setScalar(scale);
  holder.add(rig.root);
  scene.add(holder);
  critters[id] = {
    id, gene, face, rig, holder, height: HEIGHT,
    pos: new THREE.Vector3(0, FLOOR, 0), yaw: 0, wantYaw: 0,
    clip: "Idle", t: Math.random() * 3, steps: [], step: null, cheerUntil: 0, blinkAt: 1 + Math.random() * 3,
  };
}

// where a spot is in the world; on top of someone is their head height above the floor
function spotPos(s, onto) {
  if (s.y > 0.5 && onto) {
    return new THREE.Vector3(onto.x, onto.y + HEIGHT * 0.86, onto.z);
  }
  return new THREE.Vector3(worldX(s.x), FLOOR, worldZ(s.z));
}
const faceCamYaw = (p) => Math.atan2(camera.position.x - p.x, camera.position.z - p.z) * 0.6;

// ---------------------------------------------------------------- moving between rounds
const WALK = 1.35; // metres a second
let pending = 0, active = true, lastTime = performance.now();

// A walk that doesn't pass through the other critter: round it, by its side, if the straight line comes close.
function walkPath(from, to, avoid) {
  const pts = [to];
  if (!avoid) return pts;
  const d = new THREE.Vector3().subVectors(to, from), len = d.length();
  if (len < 0.05) return pts;
  const u = d.clone().divideScalar(len), w = new THREE.Vector3().subVectors(avoid, from);
  const along = THREE.MathUtils.clamp(w.dot(u), 0, len), near = from.clone().addScaledVector(u, along);
  const gap = near.distanceTo(avoid);
  if (gap < 0.62 && along > 0.2 && along < len - 0.2) {
    const side = new THREE.Vector3(-u.z, 0, u.x);
    if (side.dot(new THREE.Vector3().subVectors(near, avoid)) < 0) side.negate();
    pts.unshift(avoid.clone().addScaledVector(side, 0.75).setY(FLOOR));
  }
  return pts;
}

window.sim = {
  // spots: { ari: {x, z, y}, maki: {...} }, from relations.dart. instant: no walking (the first round).
  place(spots, instant = false) {
    const ids = Object.keys(spots);
    const ground = ids.filter((id) => !(spots[id].y > 0.5)), top = ids.filter((id) => spots[id].y > 0.5);
    const finals = {};
    for (const id of ground) finals[id] = spotPos(spots[id]);
    for (const id of top) { const under = ground[0]; finals[id] = spotPos(spots[id], finals[under]); }
    if (instant) {
      for (const id of ids) { const c = critters[id]; c.pos.copy(finals[id]); c.steps = []; c.step = null; c.yaw = c.wantYaw = faceCamYaw(c.pos); }
      post({ type: "moved" });
      return;
    }
    pending = 0;
    for (const id of ids) {
      const c = critters[id], to = finals[id], from = c.pos.clone(), steps = [];
      const wasUp = from.y > FLOOR + 0.2, goesUp = to.y > FLOOR + 0.2;
      const other = critters[ids.find((o) => o !== id)];
      const stays = wasUp === goesUp && from.distanceTo(to) < 0.05;
      if (!stays) {
        let at = from;
        if (wasUp) { // hop down in front of whoever they were standing on
          const down = new THREE.Vector3(from.x + 0.55, FLOOR, from.z + 0.35);
          steps.push({ kind: "hop", to: down }); at = down;
        }
        if (goesUp) { // walk to just in front of them, then hop up
          const under = finals[ground[0]], base = new THREE.Vector3(under.x, FLOOR, under.z + 0.6);
          for (const p of walkPath(at, base, null)) steps.push({ kind: "walk", to: p });
          steps.push({ kind: "hop", to, after: ground[0] });
        } else {
          for (const p of walkPath(at, to, other && !(spots[other.id].y > 0.5) ? finals[other.id] : null)) steps.push({ kind: "walk", to: p });
        }
      }
      c.steps = steps; c.step = null;
      if (steps.length) pending++;
    }
    if (!pending) post({ type: "moved" });
  },
  // a right answer: everyone named cheers for a moment
  cheer(ids) {
    const now = performance.now() / 1000;
    for (const id of ids) { const c = critters[id]; if (c && !c.step && !c.steps.length) { c.cheerUntil = now + 2.6; c.t = 0; } }
  },
  // off-screen (another tab): stop drawing
  setActive(on) { active = !!on; if (active) { lastTime = performance.now(); requestAnimationFrame(frame); } },
};

function finishStep(c) {
  c.step = null;
  if (!c.steps.length) {
    c.wantYaw = faceCamYaw(c.pos);
    if (--pending <= 0) { pending = 0; post({ type: "moved" }); }
  }
}

function update(c, dt, now) {
  if (!c.step && c.steps.length) {
    const s = c.steps[0];
    // a hop onto someone waits until they've got where they're going
    if (s.after && (critters[s.after].step || critters[s.after].steps.length)) return idle(c, dt, now);
    c.step = { ...c.steps.shift(), from: c.pos.clone(), t: 0 };
    c.t = 0;
    const d = new THREE.Vector3().subVectors(c.step.to, c.pos);
    if (d.x * d.x + d.z * d.z > 1e-4) c.wantYaw = Math.atan2(d.x, d.z);
    c.step.dur = c.step.kind === "hop" ? 0.75 : Math.max(0.25, Math.hypot(d.x, d.z) / WALK);
  }
  const s = c.step;
  if (s) {
    s.t += dt;
    const k = Math.min(1, s.t / s.dur);
    if (s.kind === "walk") {
      c.pos.lerpVectors(s.from, s.to, k);
      c.clip = "Walk";
    } else {
      const e = k < 0.5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2;
      c.pos.lerpVectors(s.from, s.to, e);
      c.pos.y += Math.sin(Math.PI * k) * 0.45;
      c.clip = "Jump";
    }
    // turn towards where they're going, quickly but not instantly
    c.yaw += angleDiff(c.wantYaw, c.yaw) * Math.min(1, dt * 10);
    c.t += dt;
    if (k >= 1) { c.pos.copy(s.to); finishStep(c); }
    return;
  }
  idle(c, dt, now);
}
function idle(c, dt, now) {
  c.clip = now < c.cheerUntil ? "Cheering" : "Idle";
  c.yaw += angleDiff(c.wantYaw, c.yaw) * Math.min(1, dt * 6);
  c.t += dt;
}
const angleDiff = (a, b) => { let d = a - b; while (d > Math.PI) d -= 2 * Math.PI; while (d < -Math.PI) d += 2 * Math.PI; return d; };

function frame(ms) {
  if (!active) return;
  const now = ms / 1000, dt = Math.min(0.05, (ms - lastTime) / 1000);
  lastTime = ms;
  for (const c of Object.values(critters)) {
    update(c, dt, now);
    const clip = CLIPS[c.clip] || CLIPS.Idle;
    // a blink every few seconds
    if (now > c.blinkAt + 0.14) c.blinkAt = now + 2.5 + Math.random() * 3;
    applyClip(c.rig, clip, c.t, c.face, now > c.blinkAt);
    c.holder.position.copy(c.pos);
    c.holder.rotation.y = c.yaw;
  }
  renderer.render(scene, camera);
  requestAnimationFrame(frame);
}

function resize() {
  const w = window.innerWidth || 1, h = window.innerHeight || 1;
  renderer.setSize(w, h, false);
  renderer.domElement.style.width = "100%"; renderer.domElement.style.height = "100%";
  camera.aspect = w / h;
  // a narrow view backs the camera off so the whole stage still fits
  camera.fov = w / h < 0.9 ? 50 / Math.max(0.6, w / h / 0.9) : 50;
  camera.updateProjectionMatrix();
}
// for tool/sim_scene/snap.py
window.__sim = { renderer, scene, camera, critters };
window.addEventListener("resize", resize);
resize();
renderer.render(scene, camera);
requestAnimationFrame(frame);
post({ type: "ready" });
