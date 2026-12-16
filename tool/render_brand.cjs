// Run from the project root with Node and sharp 0.34.5 on NODE_PATH.
// Renders the vector master at each native size without rewriting Xcode settings.
const fs = require('node:fs');
const sharp = require('sharp');
const source = fs.readFileSync('docs/brand/pulshain.svg', 'utf8');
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
// Reserve space above the Flutter capture for the status bar and below
// it for the home indicator. Render the thin frame at 3x before downsampling.
async function iphone(screen) {
  const {data, info} = await sharp(`docs/brand/dashboard/en-${screen}.png`)
    .resize(246 * 3).extend({top: 30 * 3, extendWith: 'copy'})
    .png().toBuffer({resolveWithObject: true});
  const display = `<image x="15" y="12" width="246" height="${info.height / 3}"
    xlink:href="data:image/png;base64,${data.toString('base64')}"/>`;
  const frame = fs.readFileSync('docs/brand/iphone.svg', 'utf8')
    .replace('<!-- Flutter capture -->', display);
  return sharp(Buffer.from(frame)).resize(276).png().toBuffer();
}
// Use the same logo, typography and full screens as the app and README.
async function socialPreview() {
  const logo = await sharp(Buffer.from(source)).resize(192).composite([{
    input: Buffer.from('<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192"><rect width="192" height="192" rx="44" fill="white"/></svg>'),
    blend: 'dest-in',
  }]).png().toBuffer();
  await sharp(logo).toFile('docs/brand/tempo.png');
  const layers = [{input: await sharp(logo).resize(112).png().toBuffer(), left: 66, top: 85}];
  async function label(text, size, weight, color, top) {
    const font = weight === 700 ? 'Manrope Bold' : 'Manrope';
    const input = await sharp({text: {
      text: `<span foreground="${color}">${text}</span>`,
      font: `${font} ${size}`, fontfile: `docs/brand/fonts/Manrope-${weight}.ttf`, rgba: true,
    }}).png().toBuffer();
    layers.push({input, top, left: 68});
  }
  await label('Pulshain', 80, 700, '#ffffff', 231);
  await label('Sleep, recovery and strength', 33, 400, '#dedde7', 361);
  await label('training on your phone.', 33, 400, '#dedde7', 410);
  await label('iOS   /   Android     ·     Open source', 23, 700, '#87f2a4', 533);
  for (const [i, screen] of ['today','activity'].entries()) {
    const input = await iphone(screen);
    layers.push({input, left: 646 + i * 298, top: 20});
  }
  const base = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="640">
    <defs><radialGradient id="wash" cx="0" cy="0" r="0.76">
      <stop stop-color="#443562"/><stop offset="1" stop-color="#101014"/>
    </radialGradient></defs>
    <rect width="1280" height="640" fill="url(#wash)"/>
  </svg>`);
  await sharp(base).composite(layers).png().toFile('docs/brand/pulshain.png');
}
async function main() {
  const readme = {width: 1092, height: 580, screenWidth: 266, gap: 7, left: 0, top: 0};
  for (const language of ['en', 'de']) {
    await gallery(language, `dashboard-${language}.png`, readme);
  }
  await socialPreview();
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
