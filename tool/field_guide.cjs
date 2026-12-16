const fs = require('node:fs');
const path = require('node:path');
const topics = require('./topics.cjs');

module.exports = function guide(out, root, lang, alt, landing) {
  const de = lang === 'de';
  const t = (en, german) => de ? german : en;
  const href = (item, german = de) => german ? 'de/' + item[1] + '/' : item[0] + '/';
  const home = de ? 'de.html' : 'index.html';
  const prefix = de ? '../../' : '../';
  const demo = ['demo', 'demo'];
  const links = (base) => `<div class="reads wrap"><h2>${t('Explore Pulshain','Pulshain entdecken')}</h2><div>${
    topics.map(item => `<a href="${base}${href(item)}">${item[de ? 4 : 3][0]} <span>↗</span></a>`).join('')
  }</div></div>`;
  const urls = [];
  for (const item of [...topics, demo]) {
    const isDemo = item === demo;
    const url = root + href(item);
    const [title, description, heading, body, question, answer] = isDemo ?
      [t('Try a workout','Training testen'), t('Log a set, add a meal and see your totals change. Sample data only. Reload to clear everything.', 'Trage einen Satz ein, ergänze eine Mahlzeit und beobachte die Summen. Nur Beispieldaten. Neuladen löscht alle Eingaben.')] : item[de ? 4 : 3];
    const view = item[2];
    const screenshot = lang + '-' + view + '.png';
    const more = item[0] === 'privacy' ? 'blob/main/PRIVACY.md' : '';
    const html = `<!doctype html>
<html lang="${lang}"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title} · Pulshain</title>
<meta name="description" content="${description}">
<link rel="canonical" href="${url}">
<link rel="alternate" hreflang="en" href="${root + href(item,false)}">
<link rel="alternate" hreflang="de" href="${root + href(item,true)}">
<link rel="alternate" hreflang="x-default" href="${root + href(item,false)}">
<meta property="og:url" content="${url}"><meta property="og:title" content="${title} · Pulshain">
<meta property="og:description" content="${description}"><meta property="og:image" content="${root}pulshain.png">
<link rel="icon" href="${prefix}tempo.png"><link rel="stylesheet" href="${prefix}style.css?v=studio3">
</head>`;
    const content = isDemo ? studio({landing,lang,prefix,home,other:href(item,!de),t,description,links}) :
      `<body class="field">
<header class="wrap"><a class="brand" href="${prefix + home}"><img width="34" height="34" src="${prefix}tempo.png" alt="">Pulshain</a>
<a href="${prefix + href(item,!de)}" lang="${de?'en':'de'}">${de?'English':'Deutsch'}</a></header>
<main class="wrap spread">
<article><div class="tag">Pulshain / ${lang.toUpperCase()}</div>
<h1>${title}</h1><p>${description}</p>
<h2>${heading}</h2><p>${body}</p><h2>${question}</h2><p>${answer}</p>
<a class="link" href="https://github.com/Tomadm21/pulshain/${more}">${more ? t('Full privacy notice','Alle Datenschutzhinweise') : t('Source and compatibility','Quellcode und Kompatibilität')} ↗</a>
<div class="actions"><a class="button" href="${prefix+href(demo)}">${t('Try demo','Demo testen')}</a>
<a class="link" href="${prefix+home}#install">${t('Get Pulshain','App holen')} ↓</a></div>
</article>
<figure><img width="804" height="1748" src="${prefix+screenshot}" alt="${alt[['today','activity','nutrition','statistics'].indexOf(view)]}"><figcaption>${t('App preview · Sample data','App-Vorschau · Beispieldaten')}</figcaption></figure>
</main>${links(prefix)}</body></html>`;
    fs.mkdirSync(path.join(out,href(item)), {recursive:true});
    fs.writeFileSync(path.join(out,href(item),'index.html'),html+content);
    urls.push(url);
  }
  return {urls, links:links(''), demo:href(demo)};
};

// Reuse the translated landing page chrome, including its SVG symbols.
function studio({landing,lang,prefix,home,other,t,description,links}) {
  const part = (start,end) => {
    const i=landing.indexOf(start), j=landing.indexOf(end,i);
    if(i<0 || j<0) throw Error('Missing landing section '+start);
    return landing.slice(i,j+end.length);
  };
  const top = part('<body>', '</header>')
    .replace('<body>', '<body class="studio">')
    .replace('href="#top"', `href="${prefix+home}"`)
    .replace(/href="#(privacy|faq|install)"/g, `href="${prefix+home}#$1"`)
    .replace(/id="lang" href="[^"]+"/,`id="lang" href="${prefix+other}"`);
  const footer = part('<footer>', '</footer>')
    .replace('href="#faq"', `href="${prefix+home}#faq"`)
    .replace('href="sitemap.xml"', `href="${prefix}sitemap.xml"`);
  return `${top}
  <div class="intro wrap"><div class="headline">
    <h1>Pulshain <em>Demo</em></h1>
    <p>${t('Log a set. Build your breakfast.','Trag einen Satz ein. Stell dein Frühstück zusammen.')}</p>
  </div></div>
  <div id="app">
    <div class="choices views" role="group" aria-label="Demo">
      <button aria-pressed="true" aria-controls="lift">${t('Activity','Aktivität')}</button>
      <button aria-pressed="false" aria-controls="food">${t('Nutrition','Ernährung')}</button>
    </div>
    <figure>
      ${part('<svg class="orbit"', '</svg>')}
      <div class="desk">
        <img class="wing" alt="" src="${prefix+lang}-today.png" width="804" height="1748">
        <img class="wing" alt="" src="${prefix+lang}-statistics.png" width="804" height="1748">
        <section class="sandbox">
          <div class="sample"><svg aria-hidden="true"><use href="#runner"/></svg>${t('Sample data','Beispieldaten')}</div>
          <noscript>${t('Enable JavaScript to log a set.','Für die Demo bitte JavaScript aktivieren.')}</noscript>
  <div id="lift">
    <h2>${t('Bench press','Bankdrücken')}</h2>
    <output id="volume" aria-live="polite"></output>
    <form id="log" method="dialog" autocomplete="off"><label>kg<input name="kg" type="number" step=".5" min=".5" max="500" required value="40"></label>
    <label>${t('Reps','Wdh.')}<input name="reps" type="number" min="1" max="100" required value="8"></label>
    <button class="button">${t('Add set','Satz hinzufügen')} +</button></form>
    <ol id="sets"></ol>
  </div>
  <div id="food" hidden>
    <h2>${t('Breakfast','Frühstück')}</h2>
    <output id="protein" aria-live="polite"></output>
    <progress max="30" value="0" aria-label="Protein"></progress>
    <div id="menu"><button data-protein="7">${t('Oats','Haferflocken')} · 7 g +</button>
    <button data-protein="18">Skyr · 18 g +</button><button data-protein="5">${t('Nuts','Nüsse')} · 5 g +</button></div>
    <ol id="meals"></ol>
  </div>
  <button id="restart">↺ ${t('Reset demo','Demo zurücksetzen')}</button>
        </section>
      </div>
      <figcaption class="wrap">${description}</figcaption>
    </figure>
    <a class="button" href="${prefix+home}#install">${t('Get Pulshain','App holen')} <svg aria-hidden="true"><use href="#down"/></svg></a>
  </div></section></main>
  ${links(prefix)}${footer}
  <script src="${prefix}orbit.js" defer></script><script src="${prefix}demo.js?v=studio3" defer></script></body></html>`;
}
