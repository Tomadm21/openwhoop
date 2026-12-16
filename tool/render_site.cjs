// Generate both language versions from the same markup, without a runtime translator.
const fs = require('node:fs');
const path = require('node:path');
const root = 'https://tomadm21.github.io/pulshain/';
const template = fs.readFileSync('site/index.html', 'utf8');
const write = (file, data) => fs.writeFileSync(path.join(process.argv[2], file), data);
const guide = require('./field_guide.cjs');
const guideUrls = [];
const pages = {
  en: {
    url: root, locale: 'en_US',
    title: 'Pulshain – Open-source fitness app for iPhone and Android',
    description: 'Track sleep, recovery, strength training and nutrition with Pulshain. Explore the app, try sample data and get the iPhone or Android preview.',
    alt: ['Sleep, recovery and strain dashboard', 'Strength training plan with exercises', 'Nutrition diary with meals and daily targets', 'Weekly training statistics'],
  },
  de: {
    url: root + 'de.html', locale: 'de_DE',
    title: 'Pulshain – Open-Source-Fitnessapp für iPhone und Android',
    description: 'Erfasse Schlaf, Erholung, Krafttraining und Ernährung mit Pulshain. Entdecke die App mit Beispieldaten und lade die Testversion für iPhone oder Android herunter.',
    alt: ['Übersicht zu Schlaf, Erholung und Belastung', 'Krafttrainingsplan mit Übungen', 'Ernährungstagebuch mit Mahlzeiten und Tageszielen', 'Trainingsstatistik der Woche'],
  },
};
const alternates = { en: pages.en.url, de: pages.de.url, 'x-default': root };
for (const [lang, {url, locale, title, description, alt}] of Object.entries(pages)) {
  const de = lang === 'de';
  const image = root + 'pulshain.png';
  const schema = {
    '@context': 'https://schema.org', '@type': 'MobileApplication',
    name: 'Pulshain', url, description, inLanguage: lang,
    operatingSystem: 'iOS, Android', applicationCategory: 'HealthApplication',
    image, screenshot: ['today','activity','nutrition','statistics'].map(view => root + lang + '-' + view + '.png'),
    downloadUrl: 'https://github.com/Tomadm21/pulshain/releases',
    license: 'https://github.com/Tomadm21/pulshain/blob/main/LICENSE',
  };
  const head = `<title>${title}</title>
<meta name="description" content="${description}">
<link rel="canonical" href="${url}">
${Object.entries(alternates).map(([code, href]) => `<link rel="alternate" hreflang="${code}" href="${href}">`).join('\n')}
<meta property="og:type" content="website">
<meta property="og:site_name" content="Pulshain">
<meta property="og:locale" content="${locale}">
<meta property="og:url" content="${url}">
<meta property="og:title" content="${title}">
<meta property="og:description" content="${description}">
<meta property="og:image" content="${image}">
<meta property="og:image:alt" content="Pulshain – ${alt[0]}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="${title}">
<meta name="twitter:description" content="${description}">
<meta name="twitter:image" content="${image}">
<script type="application/ld+json">${JSON.stringify(schema)}</script>`;
  let page = template.replace('<!-- page metadata -->', head)
    .replace(/ data-de="([^"]*)">([^<]*)</g, (_, german, english) => '>' + (de ? german : english) + '<');
  if (page.includes('data-de=')) throw Error('Translations must be on plain text elements');
  if (de) {
    page = page.replace('<html lang="en">','<html lang="de">')
      .replace('href="de.html" lang="de" hreflang="de" aria-label="Deutsch">DE', 'href="index.html" lang="en" hreflang="en" aria-label="English">EN')
      .replaceAll('src="en-', 'src="de-')
      .replace('aria-label="Previous"', 'aria-label="Vorherige Ansicht"')
      .replace('aria-label="Next"', 'aria-label="Nächste Ansicht"')
      .replaceAll('aria-label="Close"', 'aria-label="Schließen"');
  }
  ['Today', 'Activity', 'Nutrition', 'Statistics'].forEach((view, i) => {
    page = page.replace('alt="' + view + '"', 'alt="' + alt[i] + '"');
  });
  const section = guide(process.argv[2], root, lang, alt, page);
  guideUrls.push(...section.urls);
  page = page.replace('<!-- guides -->',section.links).replace('DEMO_LINK',section.demo);
  write(de ? 'de.html' : 'index.html', page);
}
write('sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${[...Object.values(pages).map(p=>p.url), ...guideUrls].map(url => '  <url><loc>' + url + '</loc></url>').join('\n')}
</urlset>
`);
