// Run with playwright-core and CHROME_BIN after exporting the site.
const {chromium} = require('playwright-core');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {pathToFileURL,fileURLToPath} = require('node:url');
const out = path.resolve(process.argv[2]);
const root = 'https://tomadm21.github.io/pulshain/';
const urls = [...fs.readFileSync(path.join(out,'sitemap.xml'),'utf8').matchAll(/<loc>(.*?)<\/loc>/g)].map(m=>m[1]);
assert.equal(new Set(urls).size,20);

(async()=>{
  const browser=await chromium.launch({executablePath:process.env.CHROME_BIN,args:['--allow-file-access-from-files']});
  try {
    const p=await browser.newPage({reducedMotion:'reduce'});
    p.setDefaultTimeout(4000);
    const errors=[];
    p.on('pageerror',e=>errors.push(String(e)));
    p.on('requestfailed',r=>errors.push(r.url()));
    for(const url of urls){
      assert(url.startsWith(root));
      const file=path.join(out,url.slice(root.length),url.endsWith('/')?'index.html':'');
      await p.goto(pathToFileURL(file).href);
      assert.equal(await p.locator('h1').count(),1);
      assert.equal(await p.getAttribute('link[rel=canonical]','href'),url);
      const alternates=await p.locator('link[hreflang]').evaluateAll(ls=>ls.map(l=>l.href));
      assert.equal(alternates.length,3);
      assert(alternates.every(l=>urls.includes(l)));
      for(const link of await p.locator('a').evaluateAll(ls=>ls.map(l=>l.href))){
        if(!link.startsWith('file:')) continue;
        const dest=fileURLToPath(link);
        assert(fs.existsSync(dest.endsWith('/')?dest+'index.html':dest),link);
      }
      await p.evaluate(()=>document.fonts.ready);
      for(const width of [320,390,820,1440]){
        await p.setViewportSize({width,height:844});
        assert(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth),url+' '+width);
      }
      if(url===root || url===root+'de.html'){
        const lang = url===root ? 'en':'de';
        for(const view of ['today','activity','nutrition','statistics']){
          const tab = p.locator('.views [aria-controls='+view+']');
          if(view!=='today') await tab.click();
          assert.equal(await p.getAttribute('#screen','src'),lang+'-'+view+'.png');
          await p.locator('#screen').evaluate(img=>img.decode());
        }
        await p.click('.phone');
        assert.equal(await p.locator('#viewer img').evaluate(i=>i.src),await p.locator('#screen').evaluate(i=>i.src));
        await p.keyboard.press('Escape');
        await p.click('.tour');
        await p.waitForSelector('#movie[open]');
        await p.waitForFunction(()=>document.querySelector('video').currentTime>0);
        await p.keyboard.press('Escape');
        await p.waitForSelector('#movie[open]',{state:'detached'});
        await p.click('#lang');
        await p.waitForLoadState('load');
        const other=lang==='en'?'de':'en';
        assert.equal(await p.getAttribute('html','lang'),other);
        assert.equal(await p.getAttribute('#screen','src'),other+'-statistics.png');
      }
      if(url.endsWith('/demo/')){
        assert.equal(await p.locator('.hero header .brand svg').count(),1);
        assert.equal(await p.locator('.hero .orbit ellipse').count(),30);
        assert.equal(await p.locator('footer .signature').count(),1);
        await p.click('.side+.side');
        assert.equal(await p.getAttribute('.sandbox','data-view'),'activity');
        await p.click('.choices [data-screen=today]');
        await p.setViewportSize({width:320,height:844});
        assert(await p.locator('.sandbox').evaluate(el=>el.scrollWidth<=el.clientWidth));
        const act = action => p.click('.sandbox [data-action="'+action+'"]');
        const go = index => act('go:'+index);
        const close = () => act('close');
        assert.equal(await p.locator('.dock button').count(),4);
        assert.equal(await p.innerText('.line[data-action=recovery] strong'),'72');
        await act('day:0');
        assert.equal(await p.locator('.line[data-action=recovery] strong').count(),0);
        await act('day:1');
        await go(1);
        assert(await p.locator('.pose1').evaluate((el,lang)=>getComputedStyle(el).backgroundImage.includes(lang+'-activity.png'),url.endsWith('/de/demo/')?'de':'en'));
        await p.click('.move[data-action="lift:1"]');
        await close();
        await p.click('.primary[data-action=plan]');
        assert.equal(await p.locator('.panel .line').count(),5);
        await p.click('.panel [data-action="lift:1"]');
        await p.fill('[name=kg]','50');
        await p.click('#log button');
        assert.match(await p.innerText('#volume'),/^400 /);
        await p.click('#log button');
        await p.click('#sets li:last-child button');
        assert.match(await p.innerText('#volume'),/^400 /);
        await p.keyboard.press('Escape');
        assert(await p.locator('.sheet').isHidden());
        await act('sub:2');
        assert.match(await p.innerText('.display'),/400 kg/);
        await go(2);
        await act('meal:0');
        await act('add:1');
        assert.match(await p.innerText('#protein'),/110 kcal · 18 g/);
        await close();
        assert.match(await p.innerText('.macros'),/110 kcal/);
        await act('goal');
        await p.fill('[name=energy]','2450');
        await p.click('#goal button');
        assert.match(await p.innerText('.macros'),/2450/);
        await go(3);
        assert.match(await p.innerText('.display'),/400/);
        await act('sub:1');
        assert.match(await p.innerText('.display'),/110/);
        await p.click('#restart');
        await go(2);
        assert.equal(await p.innerText('.macros strong'),'—');
        await go(1);
        await act('lift:1');
        assert.equal(await p.locator('#sets li').count(),0);
        await close();
        const other = url.endsWith('/de/demo/') ? 'en':'de';
        const alternate = await p.locator('#lang').evaluate(a=>a.href);
        await p.goto(alternate+'index.html');
        assert.equal(await p.getAttribute('html','lang'),other);
        assert.equal(await p.locator('.dock button').count(),4);
      }
    }
    assert.deepEqual(errors,[]);
    console.log(urls.length+' pages passed');
  } finally {await browser.close();}
})();
