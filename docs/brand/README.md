# OpenWhoop artwork

- [Vector logo](openwhoop.svg) for the open ring and pulse-shaped W.
- [App icon](../../assets/images/icon.png) at 1024 × 1024.
- [Project preview](openwhoop.png) at 1280 × 640 for link previews and launch posts. It renders the Today and Day strain screens in dark mode with [test data](../../test/support/guide_demo_data.dart).

## Rebuild native icons and the project preview

From the repository root with Node.js 22 and npm installed, run

```sh
deps=$(mktemp -d)
npm install --prefix "$deps" --no-audit --no-fund sharp@0.34.5
NODE_PATH="$deps/node_modules" node tool/render_brand.cjs
flutter test tool/render_preview_test.dart
git diff --stat
```

The renderer reads the SVG, Android densities and Apple icon catalogs. Android masks crop the foreground, so it has extra space around the mark. The iOS primary and monochrome icons have opaque backgrounds. The Flutter preview uses the new icon and the local date of the render.
