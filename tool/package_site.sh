#!/usr/bin/env bash
# Export only the public landing page and its assets. Run from repository root.
set -euo pipefail
out=${1:?Pass an empty output directory}
mkdir -p "$out"
test -z "$(ls -A "$out")"
cp site/{style.css,demo.css,orbit.js,demo.js,app.js,tour.mp4} \
  docs/brand/{tempo,pulshain}.png docs/brand/dashboard/{en,de}-*.png \
  docs/brand/fonts/{Manrope-400.ttf,Manrope-700.ttf,OFL.txt} "$out/"
node tool/render_site.cjs "$out"
touch "$out/.nojekyll"
