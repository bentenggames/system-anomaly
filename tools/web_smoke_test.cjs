#!/usr/bin/env node
// Browser smoke test for the Web export.
//
// Serves build/web locally, opens it in headless Chromium (software WebGL via
// SwiftShader), clicks to start, holds movement keys, casts the active ability,
// pauses, takes screenshots and fails on page errors, engine errors, a covered
// canvas or frames that stop changing.
//
//   node tools/web_smoke_test.cjs [build/web] [build/web-screenshots]
//
// Requires the `playwright` package and a Chromium build (preinstalled in the
// Claude Code cloud container). This automates checks; it is not a human playtest.

const http = require("http");
const fs = require("fs");
const path = require("path");
const { chromium } = require("playwright");

const webDir = path.resolve(process.argv[2] || "build/web");
const shotDir = path.resolve(process.argv[3] || "build/web-screenshots");
const MIME = {
  ".html": "text/html", ".js": "application/javascript", ".wasm": "application/wasm",
  ".pck": "application/octet-stream", ".png": "image/png", ".json": "application/json",
};

function serve(dir) {
  return new Promise((resolve) => {
    const server = http.createServer((req, res) => {
      const urlPath = decodeURIComponent(req.url.split("?")[0]);
      const file = path.join(dir, urlPath === "/" ? "index.html" : urlPath);
      if (!file.startsWith(dir) || !fs.existsSync(file)) {
        res.writeHead(404);
        return res.end("not found");
      }
      res.writeHead(200, { "Content-Type": MIME[path.extname(file)] || "application/octet-stream" });
      fs.createReadStream(file).pipe(res);
    });
    server.listen(0, "127.0.0.1", () => resolve(server));
  });
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  fs.mkdirSync(shotDir, { recursive: true });
  const server = await serve(webDir);
  const url = `http://127.0.0.1:${server.address().port}/index.html`;
  const browser = await chromium.launch({
    args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"],
  });
  const page = await browser.newPage({ viewport: { width: 1280, height: 720 } });
  const problems = [];
  const logs = [];
  page.on("console", (msg) => {
    const text = msg.text();
    logs.push(`[${msg.type()}] ${text}`);
    if (msg.type() === "error" || /SCRIPT ERROR|^ERROR:/.test(text)) problems.push(`console: ${text}`);
  });
  page.on("pageerror", (err) => problems.push(`pageerror: ${err.message}`));

  const frames = {};
  const shot = async (name) => {
    frames[name] = await page.screenshot({ path: path.join(shotDir, `${name}.png`) });
    console.log(`screenshot ${name}`);
  };
  // The game canvas must be what the player actually sees (no loading card or
  // overlay left on top of it).
  const expectCanvasVisible = async (when) => {
    const tag = await page.evaluate(() => {
      const el = document.elementFromPoint(window.innerWidth / 2, window.innerHeight / 2);
      return el ? el.tagName : "none";
    });
    if (tag !== "CANVAS") problems.push(`${when}: element at screen centre is <${tag}>, not the game canvas`);
  };

  try {
    await page.goto(url);
    // Godot prints its banner once the engine has booted.
    await page.waitForEvent("console", { predicate: (m) => m.text().includes("Godot Engine"), timeout: 90000 });
    await sleep(2500);
    await shot("01_ready");

    await page.mouse.click(640, 360); // focus canvas + start
    await sleep(500);
    await page.keyboard.down("KeyD");
    await page.keyboard.down("KeyW");
    await sleep(900);
    await page.keyboard.up("KeyW");
    await page.keyboard.press("Space"); // dash
    await sleep(600);
    await page.keyboard.up("KeyD");
    await sleep(3000);
    await expectCanvasVisible("while playing");
    await shot("02_playing");

    await page.mouse.move(800, 420);
    await page.keyboard.press("KeyQ");
    await sleep(120);
    await shot("03_burst");
    if (frames["02_playing"].equals(frames["03_burst"])) problems.push("frames did not change: the game is not rendering");

    await page.keyboard.down("KeyA");
    await sleep(1500);
    await page.keyboard.up("KeyA");
    await page.keyboard.press("Escape");
    await sleep(500);
    await shot("04_paused");
    await page.keyboard.press("KeyR");
    await sleep(1500);
    await shot("05_restarted");
  } catch (err) {
    problems.push(`harness: ${err.message}`);
  }

  fs.writeFileSync(path.join(shotDir, "console.log"), logs.join("\n"));
  await browser.close();
  server.close();
  if (problems.length) {
    console.error("Web smoke test FAILED:");
    for (const p of problems) console.error("  " + p);
    process.exit(1);
  }
  console.log(`Web smoke test passed (${logs.length} console lines, see ${shotDir}/console.log)`);
})();
