#!/usr/bin/env bash
# Runs the automated checks for System Anomaly.
#
#   tools/run_checks.sh            import + tests + boot smoke test
#   tools/run_checks.sh --web      ...plus Web export (+ browser smoke test if Playwright exists)
#   tools/run_checks.sh --web --no-browser   export only, skip the browser test (CI)
#
# Env: GODOT=/path/to/godot (default: godot on PATH). Logs go to build/logs/.
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-godot}"
WEB=0
BROWSER=1
for arg in "$@"; do
  case "$arg" in
    --web) WEB=1 ;;
    --no-browser) BROWSER=0 ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

LOGS=build/logs
mkdir -p "$LOGS"
touch build/.gdignore  # keep Godot from importing exported files

# Fails if a log contains engine or script errors (tests can pass while a coroutine
# silently aborted on a script error, so the log is checked separately).
check_log() {
  if grep -nE "SCRIPT ERROR|Parse Error|^ERROR:|^USER ERROR" "$1"; then
    echo "FAILED: engine/script errors in $1" >&2
    exit 1
  fi
}

echo "== Godot: $("$GODOT" --version)"

echo "== [1] Import project"
"$GODOT" --headless --path . --import >"$LOGS/import.log" 2>&1
check_log "$LOGS/import.log"

echo "== [2] Unit and integration tests"
"$GODOT" --headless --path . --fixed-fps 60 -s res://tests/test_runner.gd 2>&1 | tee "$LOGS/tests.log"
check_log "$LOGS/tests.log"

echo "== [3] Boot smoke test: main scene, auto-started, 30 simulated seconds"
"$GODOT" --headless --path . --fixed-fps 60 --quit-after 1800 -- --autostart >"$LOGS/boot.log" 2>&1
check_log "$LOGS/boot.log"

if [[ "$WEB" == 1 ]]; then
  echo "== [4] Web export"
  rm -rf build/web && mkdir -p build/web
  "$GODOT" --headless --path . --export-release "Web" build/web/index.html >"$LOGS/export_web.log" 2>&1
  check_log "$LOGS/export_web.log"
  for f in index.html index.js index.wasm index.pck; do
    [[ -s "build/web/$f" ]] || { echo "FAILED: build/web/$f missing" >&2; exit 1; }
  done
  ls -la build/web
  if [[ "$BROWSER" == 1 ]] && command -v node >/dev/null && node -e "require('playwright')" 2>/dev/null; then
    echo "== [5] Browser smoke test (headless Chromium)"
    node tools/web_smoke_test.cjs build/web build/web-screenshots
  elif [[ "$BROWSER" == 1 ]]; then
    echo "== [5] Browser smoke test skipped (node/playwright not available)"
  fi
fi

echo "== All checks passed"
