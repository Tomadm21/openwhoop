# OpenWhoop artwork

The [logo](openwhoop.svg) forms a W from a folded wristband in the violet of the Today dashboard. The [app icon](../../assets/images/icon.png) is 1024 × 1024.

The [English](dashboard-en.png) and [German](dashboard-de.png) README images show Today, Activity, Nutrition and Statistics. The [social preview](openwhoop.png) uses the same English captures at 1280 × 640.

## Rebuild icons and previews

The [source captures](dashboard/) show the Flutter app with demo data. To update the screens, replace the matching 804 × 1748 PNGs in both languages. Keep the entire screen and use demo data only.

From the repository root with Node.js 22 and npm installed, run

```sh
deps=$(mktemp -d)
npm install --prefix "$deps" --no-audit --no-fund sharp@0.34.5
NODE_PATH="$deps/node_modules" node tool/render_brand.cjs
git diff --stat
```

The renderer reads the SVG, Android densities and Apple icon catalogs. Android masks crop the foreground, so it has extra space around the mark. The iOS primary and monochrome icons have opaque backgrounds.
