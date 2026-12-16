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
      [t('Interactive fitness diary','Interaktives Fitnesstagebuch'), t('Explore four dashboards with sample data. Your changes stay in this tab until you reload.', 'Teste vier Ansichten mit Beispieldaten. Deine Änderungen bleiben bis zum Neuladen in diesem Tab.')] : item[de ? 4 : 3];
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
<link rel="icon" href="${prefix}tempo.png"><link rel="stylesheet" href="${prefix}style.css?v=studio4">
${isDemo ? `<link rel="stylesheet" href="${prefix}demo.css?v=studio4">` : ''}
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
  const views = ['today','activity','nutrition','statistics'];
  const labels = t(['Today','Activity','Nutrition','Statistics'],['Heute','Training','Ernährung','Statistiken']);
  return `${top}
  <div class="intro wrap"><div class="headline">
    <h1>Pulshain <em>Demo</em></h1>
    <p>${t('Try the app with sample data.','Teste die App mit Beispieldaten.')}</p>
  </div></div>
  <div id="app">
    <div class="choices views" role="group" aria-label="Demo">
      ${views.map((v,i)=>`<button data-screen="${v}" aria-pressed="${i===0}">${labels[i]}</button>`).join('')}
    </div>
    <figure>
      ${part('<svg class="orbit"', '</svg>')}
      <div class="desk">
        <button class="side" aria-label="${labels[3]}"><img class="wing" alt="" src="${prefix+lang}-statistics.png" width="804" height="1748"></button>
        <button class="side" aria-label="${labels[1]}"><img class="wing" alt="" src="${prefix+lang}-activity.png" width="804" height="1748"></button>
        <section class="sandbox" data-view="today" aria-label="Pulshain">
          <noscript><img src="${prefix+lang}-today.png" alt="${labels[0]}" width="804" height="1748"></noscript>
          <div class="display" tabindex="0"></div>
          <nav class="dock" aria-label="${t('App navigation','App-Navigation')}"></nav>
          <div class="sheet" hidden><div class="panel" role="dialog" aria-labelledby="panel-title"></div></div>
          <span class="announce" role="status"></span>
        </section>
      </div>
      <figcaption class="wrap"><button id="restart">↺ ${t('Reset demo','Demo zurücksetzen')}</button></figcaption>
    </figure>
    <a class="button" href="${prefix+home}#install">${t('Get Pulshain','App holen')} <svg aria-hidden="true"><use href="#down"/></svg></a>
  </div></section></main>
  ${links(prefix)}${footer}
  <script src="${prefix}orbit.js" defer></script><script src="${prefix}demo.js?v=studio4" defer></script></body></html>`;
}
