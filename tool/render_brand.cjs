// Run from the project root with Node and sharp 0.34.5 on NODE_PATH.
// Renders the vector master at each native size without rewriting Xcode settings.
const fs = require('node:fs');
const sharp = require('sharp');
const source = fs.readFileSync('docs/brand/openwhoop.svg', 'utf8');
const mono = source.replaceAll(/#[a-f0-9]{6}/g, color => color === '#08151f' ? '#000000' : '#ffffff');
const adaptive = source.replace(/<rect[^>]+\/>/, '')
  .replace('<g fill=', '<g transform="translate(128 128) scale(.666667) translate(-128 -128)"><g fill=')
  .replace('</svg>', '</g></svg>');
async function render(path, size, svg = source) {
  const img = sharp(Buffer.from(svg)).resize(size, size);
  if (svg !== adaptive) img.removeAlpha();
  await img.png().toFile(path);
}
async function main() {
  await render('assets/images/icon.png', 1024);
  await render('assets/images/icon_bw.png', 1024, mono);
  await render('assets/launcher/icon_adaptive.png', 1024, adaptive);
  for (const [density, scale] of Object.entries({mdpi:1, hdpi:1.5, xhdpi:2, xxhdpi:3, xxxhdpi:4})) {
    const dir = 'android/app/src/main/res';
    for (const name of ['ic_launcher', 'launcher_icon']) {
      await render(`${dir}/mipmap-${density}/${name}.png`, 48 * scale);
    }
    await render(`${dir}/drawable-${density}/ic_launcher_foreground.png`, 108 * scale, adaptive);
  }
  for (const [target, set] of [['Runner','AppIcon'], ['Runner','AppIconBW'], ['OpenStrapWatch Watch App','AppIcon']]) {
    const dir = `ios/${target}/Assets.xcassets/${set}.appiconset`;
    const {images} = JSON.parse(fs.readFileSync(dir + '/Contents.json'));
    for (const {filename, size, scale} of images) {
      await render(dir + '/' + filename, parseFloat(size) * parseFloat(scale ?? "1x"), set === 'AppIconBW' ? mono : source);
    }
  }
}
main().catch(error => { console.error(error); process.exitCode = 1; });
