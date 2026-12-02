#!/usr/bin/env node
// Browser performance soak for the Web export.
//
// Serves a Web build, starts a fight with the debug flags --room=N and
// --invulnerable injected into the page config (the published page is unchanged),
// walks the player in a square for a full encounter, and reports the frame rate the
// page actually achieved (requestAnimationFrame rate, which Godot's main loop follows).
//
//   node tools/web_perf.cjs [build/web] [seconds=60]
//   ROOM=4 node tools/web_perf.cjs       # combat pool entry (default 4, War Camp);
//                                        # a number past the pool is the boss
//   DPR=2 node tools/web_perf.cjs        # emulate a HiDPI (Retina) screen
//   (builds before Milestone 3 ignore --room and start room 1)
//
// Headless Chromium renders WebGL in software (SwiftShader), so absolute FPS is far
// below a real GPU. Use it to compare builds and to spot slow-downs over time.

const http = require("http");
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const webDir = path.resolve(process.argv[2] || "build/web");
const seconds = Number(process.argv[3] || 60);
const dpr = Number(process.env.DPR || 1);
const room = Number(process.env.ROOM || 4);
const MIME = { ".html": "text/html", ".js": "application/javascript", ".wasm": "application/wasm", ".png": "image/png" };

const server = http.createServer((req, res) => {
  const urlPath = decodeURIComponent(req.url.split("?")[0]);
  const file = path.join(webDir, urlPath === "/" ? "index.html" : urlPath);
  if (!file.startsWith(webDir) || !fs.existsSync(file)) {
    res.writeHead(404);
    return res.end();
  }
  res.writeHead(200, { "Content-Type": MIME[path.extname(file)] || "application/octet-stream" });
  if (file.endsWith("index.html")) {
    const html = fs.readFileSync(file, "utf8").replace('"args":[]', `"args":["--","--autostart","--room=${room}","--invulnerable"]`);
    return res.end(html);
  }
  fs.createReadStream(file).pipe(res);
});

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

server.listen(0, "127.0.0.1", async () => {
  const browser = await chromium.launch({ args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"] });
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: dpr });
  const errors = [];
  page.on("pageerror", (e) => errors.push(e.message));
  page.on("console", (m) => { if (m.type() === "error") errors.push(m.text()); });
  await page.addInitScript(() => {
    window.__frames = [];
    const tick = (t) => { window.__frames.push(t); requestAnimationFrame(tick); };
    requestAnimationFrame(tick);
  });
  await page.goto(`http://127.0.0.1:${server.address().port}/index.html`);
  await page.waitForEvent("console", { predicate: (m) => m.text().includes("Godot Engine"), timeout: 90000 });
  await page.mouse.click(640, 360);
  const start = await page.evaluate(() => performance.now());

  const keys = ["KeyD", "KeyS", "KeyA", "KeyW"];
  for (let s = 0; s < seconds; s += 3) {
    const key = keys[(s / 3) % 4];
    await page.keyboard.down(key);
    await sleep(3000);
    await page.keyboard.up(key);
  }

  const frames = await page.evaluate((t0) => window.__frames.filter((t) => t >= t0), start);
  await browser.close();
  server.close();

  const windows = [];
  for (let w = 0; w < seconds; w += 5) {
    const inWin = frames.filter((t) => t >= start + w * 1000 && t < start + (w + 5) * 1000);
    let worst = 0;
    for (let i = 1; i < inWin.length; i++) worst = Math.max(worst, inWin[i] - inWin[i - 1]);
    windows.push({ from: w, fps: inWin.length / 5, worst });
  }
  console.log(`build=${webDir} room=${room} dpr=${dpr} seconds=${seconds}`);
  for (const w of windows) console.log(`  t=${String(w.from).padStart(2)}-${w.from + 5}s  fps=${w.fps.toFixed(1).padStart(5)}  worst_frame=${w.worst.toFixed(0)}ms`);
  const avg = (ws) => ws.reduce((a, w) => a + w.fps, 0) / ws.length;
  console.log(`SUMMARY early_fps=${avg(windows.slice(0, 2)).toFixed(1)} late_fps=${avg(windows.slice(-2)).toFixed(1)} errors=${errors.length}`);
  if (errors.length) console.log("  first error: " + errors[0].slice(0, 200));
});
