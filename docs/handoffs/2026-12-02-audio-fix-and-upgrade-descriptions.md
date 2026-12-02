# System Anomaly — Short Handoff Report: browser audio fix and upgrade descriptions

**Date:** 2026-12-02 · **Branch:** `claude/milestone-3` (not merged) · **Dev build:** https://bentenggames.github.io/system-anomaly/branches/claude-milestone-3/

This follows the Milestone 3 report (`docs/handoffs/2026-12-02-milestone-3.md`).

## 1. Changes
- **Bug fix: no sound in the browser** (reported by the director).
  - **Cause:** the browser build started sounds but output silence. Godot's web default ("sample" playback, where the browser plays each sound itself) did not work with our code-generated sounds and audio buses.
  - **Fix:** switched the web build to "stream" playback, where Godot mixes the audio as it does on desktop.
  - **Desktop:** was never affected.
- **Upgrade descriptions** (director request): the rest stop's Train choice now shows what each level of each upgrade adds, and the result screen repeats it. Upgrades gained at random (from Train, the Goblin Shrine or the Wandering Tinker) now show their description too. Reward cards, the merchant and treasure already did.
- **Test improvement:** the browser smoke test now measures real audio output. Before, it only checked that the audio system was running, which is why the silence was missed.

## 2. Numerical values
- **Gameplay and balance:** no values changed.
- **Measured audio output peak** in headless Chromium (0 = silence, 1 = full scale):

  | Moment | Before | After |
  |---|---|---|
  | Town music | 0 | 0.057 |
  | Fight | 0 | 0.083 |
  | Arcane Burst | 0 | 0.36 |

- **Browser frame rate** (War Camp, software rendering): 37 → 34 FPS after the fix, versus 36 → 33 before. No measurable cost.

## 3. Test results
- **Automated tests:** 123 passed, 0 failed.
- **Full check script:** passed (import, tests, boot smoke test, Web export, browser smoke test with output peak 0.184).
- **New audio check:** confirmed to fail on the old build and pass on the fixed build.
- **Train panel:** verified in a screenshot.

## 4. Known issues and unverified items
- **Not heard:** sound has still not been heard by anyone on the development side. Loudness and quality are measured, not judged. Music sits noticeably quieter than effects (peak 0.057 vs 0.36); please judge the balance by ear.
- **Browsers:** only Chromium was tested; Firefox and Safari were not.
- **Human playtest:** none yet for Milestone 3.

## 5. Deployment status
- **Deployed commit:** `6a87a9a` on the dev URL. CI passed, and the build stamp `6a87a9a · claude/milestone-3` was verified.
- **Smoke test on the deployed files:** passed, including the new audio check (output peak 0.063).
- **Stable build:** unchanged (`cf6390a`, Milestone 2).
- **Note:** the stable build may have the same silent-audio problem only if it had sound. It has none, because Milestone 2 had no audio.
