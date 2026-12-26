#!/usr/bin/env python3
# Screenshot check for the Simulation scene: renders assets/simulation/scene.html in headless Chrome
# (software WebGL), runs some setup JS, and grabs the canvas after <ms> of animation, with each
# critter's position and clip printed on top. Headless Chrome doesn't run animation frames under
# virtual time, so frames are driven by timers here.
#   python3 tool/sim_scene/snap.py assets/simulation/scene.html out.png 'sim.place({"ari":{"x":0.5,"z":0.4,"y":0},"maki":{"x":0,"z":0.4,"y":0}},true)' 800
import sys, subprocess, os, random
src, out, setup, ms = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
h = open(src).read()
h = h.replace("<head>", "<head><script>window.requestAnimationFrame=cb=>setTimeout(()=>cb(performance.now()),33)</script>", 1)
tail = """<img id=shot style="position:fixed;inset:0;width:100%%;height:100%%"><pre id=log style="position:fixed;top:0;left:0;margin:0;font:11px monospace;background:#fffa"></pre>
<script>window.SimBridge={postMessage:m=>log.textContent+=m+' '};%s;
setTimeout(()=>{const s=__sim;s.renderer.render(s.scene,s.camera);shot.src=s.renderer.domElement.toDataURL();
for(const c of Object.values(s.critters))log.textContent+='\\n'+c.id+': '+c.pos.toArray().map(v=>v.toFixed(2))+' '+c.clip;
window.requestAnimationFrame=()=>0},%d)</script></body>""" % (setup, ms)
h = h.replace("</body>", tail, 1)
d = os.path.dirname(out); page = os.path.join(d, "snap.html"); open(page, "w").write(h)
subprocess.run(["timeout", "120", "google-chrome", "--headless=new", "--no-first-run", f"--user-data-dir={d}/prof-{random.randint(0,10**9)}",
  "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--window-size=400,400", f"--virtual-time-budget={ms+1500}",
  f"--screenshot={out}", "file://" + page], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
