# Pulshain artwork

The [logo](pulshain.svg) shows a runner in a lime-to-mint gradient on a dark background. The [app icon](../../assets/images/icon.png) is 1024 × 1024.

The [English](dashboard-en.png) and [German](dashboard-de.png) README images show Today, Activity, Nutrition and Statistics. The [social preview](pulshain.png) pairs the [Tempo icon](tempo.png) with the Today and Activity captures in [iPhone frames](iphone.svg) at 1280 × 640.

## Rebuild icons and previews

The [source captures](dashboard/) show the Flutter app with demo data. To update the screens, replace the matching 804 × 1748 PNGs in both languages. Keep the entire screen and use demo data only.
The interactive diary uses the three exercise illustrations from the Activity capture. When its layout changes, check the .pose positions in [demo.css](../../site/demo.css) in both languages.

From the repository root with Node.js 22 and npm installed, run

```sh
deps=$(mktemp -d)
npm install --prefix "$deps" --no-audit --no-fund sharp@0.34.5
NODE_PATH="$deps/node_modules" node tool/render_brand.cjs
git diff --stat
```

The renderer reads the SVG, Android densities and Apple icon catalogs. Android masks crop the foreground, so it has extra space around the mark. The iOS primary and monochrome icons have opaque backgrounds.

## Website and preview video

Run `node tool/render_tour.cjs` with the same sharp dependency, DejaVu Sans and
FFmpeg to generate the silent 20-second video. The README uses an animated WebP
with one frame per dashboard. Export the website with
`bash tool/package_site.sh /path/to/empty-directory`. The published branch
`gh-pages` contains only the exported static files.

The export script uses Node.js to render English at the project root and German
at `de.html`. Edit the English copy and its `data-de` translation together in
`site/index.html`. Put translations on elements containing plain text. Page
metadata, language alternates and the sitemap come from `tool/render_site.cjs`.
Check both exported pages with JavaScript disabled when changing the template.
