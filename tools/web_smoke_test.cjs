#!/usr/bin/env node
// Browser smoke test for the Web export.
//
// Serves build/web locally, opens it in headless Chromium (software WebGL via
// SwiftShader), goes town -> map -> first fight with the keyboard (Enter, 1),
// holds movement keys, dashes, casts the active ability, pauses and resumes, then
// reloads the page and resumes the saved expedition (fight restarts from its entry
// checkpoint), and wins that fight with the developer console (/win). Takes screenshots and fails on page errors, engine errors, silent audio
// output, a covered canvas, frames that stop changing or a save that did not persist.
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

  // Route everything the engine sends to the speakers through an analyser, so the
  // test can check that real sound comes out (not just that audio is "running").
  await page.addInitScript(() => {
    window.__analyser = null;
    const connect = AudioNode.prototype.connect;
    AudioNode.prototype.connect = function (target, ...rest) {
      if (typeof AudioDestinationNode !== "undefined" && target instanceof AudioDestinationNode) {
        if (!window.__analyser) {
          window.__analyser = target.context.createAnalyser();
          window.__analyser.fftSize = 2048;
          connect.call(window.__analyser, target);
        }
        return connect.call(this, window.__analyser, ...rest);
      }
      return connect.call(this, target, ...rest);
    };
  });
  const audioPeak = () => page.evaluate(async () => {
    const an = window.__analyser;
    if (!an) return { state: "no audio output", peak: 0 };
    const buf = new Float32Array(an.fftSize);
    let peak = 0;
    for (let i = 0; i < 20; i++) {
      an.getFloatTimeDomainData(buf);
      for (const v of buf) peak = Math.max(peak, Math.abs(v));
      await new Promise((r) => setTimeout(r, 50));
    }
    return { state: an.context.state, peak };
  });

  try {
    await page.goto(url);
    // Godot prints its banner once the engine has booted.
    await page.waitForEvent("console", { predicate: (m) => m.text().includes("Godot Engine"), timeout: 90000 });
    await sleep(2500);
    await shot("01_town");

    // Click an empty corner: focuses the canvas and unlocks Web Audio (browsers only
    // allow sound after a user gesture) without pressing a town button.
    await page.mouse.click(6, 714);
    await sleep(300);
    await page.keyboard.press("Enter"); // town -> enter Goblin Caverns
    await sleep(800);
    await expectCanvasVisible("on the map");
    await shot("02_map");
    if (frames["01_town"].equals(frames["02_map"])) problems.push("Enter did not open the dungeon map");
    await page.keyboard.press("Digit1"); // first available room (row 0 is always a fight)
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
    await shot("03_playing");
    if (frames["02_map"].equals(frames["03_playing"])) problems.push("pressing 1 did not start a fight");

    await page.mouse.move(800, 420);
    await page.keyboard.press("KeyQ");
    await sleep(120);
    await shot("04_burst");
    if (frames["03_playing"].equals(frames["04_burst"])) problems.push("frames did not change: the game is not rendering");

    await page.keyboard.down("KeyA");
    await sleep(1500);
    await page.keyboard.up("KeyA");
    await page.keyboard.press("Escape");
    await sleep(500);
    await shot("05_paused");
    await sleep(700);
    await shot("05b_still_paused");
    if (!frames["05_paused"].equals(frames["05b_still_paused"])) problems.push("the game kept running while paused");
    await page.keyboard.press("Escape");
    await sleep(1500);
    await shot("06_resumed");
    if (frames["05b_still_paused"].equals(frames["06_resumed"])) problems.push("Escape did not resume the game");
    await page.keyboard.press("KeyQ"); // Arcane Burst makes a sound
    const audio = await audioPeak();
    console.log(`audio: context ${audio.state}, output peak ${audio.peak.toFixed(3)}`);
    if (audio.state !== "running") problems.push(`Web Audio is "${audio.state}" after a user gesture`);
    if (audio.peak < 0.01) problems.push(`no sound reaches the speakers (peak ${audio.peak})`);

    // Close and reopen: the fight-entry checkpoint must survive in the browser's
    // storage, and the game must offer to resume it (Milestone 4).
    await sleep(2000); // let the engine flush user:// to IndexedDB
    const restored = page.waitForEvent("console", { predicate: (m) => m.text().includes("Save: expedition restored"), timeout: 90000 });
    await page.reload();
    const line = (await restored).text();
    console.log(`after reload: ${line}`);
    if (!line.includes("FIGHT")) problems.push(`expected the fight-entry checkpoint, got: ${line}`);
    await sleep(2500);
    await shot("07_resume_prompt");
    if (frames["07_resume_prompt"].equals(frames["01_town"])) problems.push("no resume prompt after reloading");
    await page.mouse.click(6, 714);
    await sleep(300);
    await page.keyboard.press("Digit1"); // resume
    await sleep(2500);
    await expectCanvasVisible("after resuming");
    await shot("08_resumed_fight");
    if (frames["07_resume_prompt"].equals(frames["08_resumed_fight"])) problems.push("pressing 1 did not resume the fight");

    // Developer console (dev builds only): ` opens it; typing /win wins the fight.
    const won = page.waitForEvent("console", { predicate: (m) => m.text().includes("Dev console: /win"), timeout: 10000 });
    await page.keyboard.press("Backquote");
    await sleep(300);
    await page.keyboard.type("/win");
    await page.keyboard.press("Enter");
    console.log(`dev console: ${(await won).text()}`);
    await sleep(1500);
    await shot("09_dev_console_win");
    if (frames["08_resumed_fight"].equals(frames["09_dev_console_win"])) problems.push("/win in the dev console changed nothing");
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
