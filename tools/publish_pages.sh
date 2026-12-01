#!/usr/bin/env bash
# Publishes a Web build to the gh-pages branch (used by CI).
#
#   main              -> site root            https://<owner>.github.io/<repo>/
#   any other branch  -> branches/<name>/     (slashes in the branch name become dashes)
#
# Other builds already on gh-pages are kept. The branch is rewritten as a single
# commit each time so it never accumulates history, and --force-with-lease makes a
# concurrent publish from another branch retry instead of being overwritten.
#
# Env: GITHUB_REF_NAME, GITHUB_SHA, and either GH_TOKEN + GITHUB_REPOSITORY or
# PAGES_REPO_URL (any git URL; used for local testing).
set -euo pipefail

SRC=$(realpath "${1:-build/web}")
REF="${GITHUB_REF_NAME:?}"
SHA="${GITHUB_SHA:-local}"
REPO_URL="${PAGES_REPO_URL:-https://x-access-token:${GH_TOKEN:?}@github.com/${GITHUB_REPOSITORY:?}.git}"
if [[ "$REF" == "main" ]]; then DEST="."; else DEST="branches/${REF//\//-}"; fi

for attempt in 1 2 3 4 5; do
  WORK=$(mktemp -d)
  BASE=""
  if git clone -q --depth 1 --branch gh-pages "$REPO_URL" "$WORK/site" 2>/dev/null; then
    BASE=$(git -C "$WORK/site" rev-parse HEAD)
    rm -rf "$WORK/site/.git"
  else
    mkdir -p "$WORK/site"
  fi
  (
    cd "$WORK/site"
    if [[ "$DEST" == "." ]]; then
      find . -mindepth 1 -maxdepth 1 ! -name branches -exec rm -rf {} +
    else
      rm -rf "$DEST"
    fi
    mkdir -p "$DEST"
    cp -r "$SRC"/. "$DEST"/
    touch .nojekyll
    git init -q -b gh-pages
    git add -A
    git -c user.name="github-actions[bot]" \
        -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
        commit -q -m "Web build ${SHA::7} from ${REF}"
    git push -q --force-with-lease="gh-pages:${BASE}" "$REPO_URL" gh-pages
  ) && { echo "Published ${REF} to ${DEST}"; rm -rf "$WORK"; exit 0; }
  rm -rf "$WORK"
  echo "gh-pages changed during publish (attempt ${attempt}); retrying" >&2
  sleep $((attempt * 3))
done
echo "FAILED to publish to gh-pages" >&2
exit 1
