// Run from the repository root with sharp 0.34.5, DejaVu Sans and FFmpeg.
const fs = require('node:fs');
const {execFileSync} = require('node:child_process');
const sharp = require('sharp');
const dir = fs.mkdtempSync(require('node:os').tmpdir() + '/pulshain-');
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
const scenes = [
  ['today','Today','How did you sleep?','Review sleep and recovery before training.','#baacff'],
  ['activity','Activity','Plan your next set.','Choose a workout and log sets and reps.','#ff9965'],
  ['nutrition','Nutrition','What’s on the menu?','Track meals, energy and protein.','#69e992'],
  ['statistics','Statistics','Look back a week.','Compare training load and recovery.','#ff9965'],
];
(async()=>{
  for (const [i,[screen,title,headline,sub,color]] of scenes.entries()) {
    const svg = Buffer.from(`<svg width="1280" height="720" xmlns="http://www.w3.org/2000/svg"><defs><radialGradient id="light"><stop stop-color="${color}" stop-opacity=".26"/><stop offset="1" stop-color="${color}" stop-opacity="0"/></radialGradient></defs>
    <rect width="1280" height="720" fill="#0c0d0f"/><circle cx="993" cy="332" r="525" fill="url(#light)"/>
    <g font-family="DejaVu Sans" fill="#fafafa">
    <text x="158" y="115" font-weight="bold" font-size="32">Pulshain</text>
    <text x="84" y="268" font-weight="bold" font-size="22" fill="${color}">0${i+1}   /   ${title.toUpperCase()}</text>
    <text x="80" y="356" font-size="55" letter-spacing="-2" font-weight="bold">${headline}</text>
    <text x="84" y="416" fill="#c6c6ca" font-size="27">${sub}</text>
    <text x="84" y="628" font-size="20" fill="#adadb7">github.com/Tomadm21/pulshain     ·     Demo data</text>
    ${scenes.map((_,j)=>`<rect x="${84+150*j}" y="666" width="141" height="5" rx="2" fill="${j===i?color:'#37373a'}"/>`).join('')}</g></svg>`);
    await sharp(svg).composite([{input:await iphone(screen),left:848,top:60},
      {input:await sharp('docs/brand/tempo.png').resize(60).png().toBuffer(),left:82,top:75}])
      .png().toFile(dir+'/'+i+'.png');
  }
  execFileSync('ffmpeg',['-loglevel','error','-y','-framerate','1/5','-i',dir+'/%d.png','-vf',
    "fps=24,drawbox=x=0:y=714:w=1280:h=6:color=0x202126:t=fill,"+
    "fade=in:d=0.22,fade=out:st=19.7:d=0.3,format=yuv420p",
    '-c:v','libx264','-threads','3','-crf','16','-movflags','+faststart','site/tour.mp4']);
  execFileSync('ffmpeg',['-loglevel','error','-y','-i','site/tour.mp4','-vf',
    "select='eq(n,24)+eq(n,144)+eq(n,264)+eq(n,384)',scale=960:-2,setpts=N*5/TB",
    '-fps_mode','passthrough','-c:v','libwebp_anim','-quality','84','-loop','0','docs/brand/tour.webp']);
  fs.rmSync(dir,{recursive:true});
})();
