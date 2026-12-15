# OpenWhoop artwork

- [Vector logo](openwhoop.svg) for the open ring and pulse-shaped W.
- [App icon](../../assets/images/icon.png) at 1024 × 1024.
- [Project preview](openwhoop.png) at 1280 × 640 for link previews and launch posts. It uses the repository's [dashboard](../../screenshots/today.png) and [sleep](../../screenshots/sleep.png) screenshots.

## Rebuild native icons

From the repository root with Node.js 22 and npm installed, run

```sh
deps=$(mktemp -d)
npm install --prefix "$deps" --no-audit --no-fund sharp@0.34.5
NODE_PATH="$deps/node_modules" node tool/render_brand.cjs
git diff --stat
```

The renderer reads the SVG, Android densities and Apple icon catalogs. Android masks crop the foreground, so it has extra space around the mark. The iOS primary and monochrome icons have opaque backgrounds. The project preview is separate from the icon build.
