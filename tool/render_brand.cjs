// Run from the project root with Node and sharp 0.34.5 on NODE_PATH.
// Renders the vector master at each native size without rewriting Xcode settings.
const fs = require('node:fs');
const sharp = require('sharp');
const source = fs.readFileSync('docs/brand/openwhoop.svg', 'utf8');
const mono = source.replace('fill="url(#bg)"', 'fill="#000000"')
  .replace('fill="url(#ink)"', 'fill="#ffffff"');
const adaptive = source.replace(/<rect[^>]+\/>/, '')
  .replace('<g fill=', '<g transform="translate(128 128) scale(.666667) translate(-128 -128)"><g fill=')
  .replace('</svg>', '</g></svg>');
async function render(path, size, svg = source) {
  const img = sharp(Buffer.from(svg)).resize(size, size);
  if (svg !== adaptive) img.removeAlpha();
  await img.png().toFile(path);
}
// Keep the full Flutter captures, including the floating navigation dock.
async function gallery(language, path, {width, height, screenWidth, gap, left, top}) {
  const names = ['today', 'activity', 'nutrition', 'statistics'];
  const screens = await Promise.all(names.map(async (name, i) => {
    const input = await sharp(`docs/brand/dashboard/${language}-${name}.png`)
      .resize(screenWidth).png().toBuffer();
    return {input, left: left + i * (screenWidth + gap), top};
  }));
  await sharp({create: {width, height, channels: 3, background: '#000000'}})
    .composite(screens).png().toFile('docs/brand/' + path);
}
async function main() {
  const readme = {width: 1092, height: 580, screenWidth: 266, gap: 7, left: 0, top: 0};
  for (const language of ['en', 'de']) {
    await gallery(language, `dashboard-${language}.png`, readme);
  }
  await gallery('en', 'openwhoop.png', {
    width: 1280, height: 640, screenWidth: 288, gap: 12, left: 46, top: 7,
  });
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
