#!/usr/bin/env bash
# Export only the public landing page and its assets. Run from repository root.
set -euo pipefail
out=${1:?Pass an empty output directory}
mkdir -p "$out"
test -z "$(ls -A "$out")"
cp site/{index.html,tour.mp4} docs/brand/{tempo,pulshain}.png docs/brand/dashboard/en-*.png "$out/"
touch "$out/.nojekyll"
