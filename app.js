const $ = selector => document.querySelector(selector);
const views = [...document.querySelectorAll('.views button')];
const screenImage = $('#screen');
const translations = [...document.querySelectorAll('[data-de]')];
const language = $('#lang');
const query = new URL(location.href);
let current = 0;
let locale = query.searchParams.get('lang') || navigator.language.split('-')[0];
translations.forEach(el => { el.dataset.en = el.textContent; });

function show(index) {
  current = (index + views.length) % views.length;
  views.forEach((button, i) => {
    button.setAttribute('aria-expanded', String(i === current));
    button.setAttribute('aria-disabled', String(i === current));
    document.getElementById(button.getAttribute('aria-controls')).hidden = i !== current;
  });
  const button = views[current];
  screenImage.src = locale + '-' + button.getAttribute('aria-controls') + '.png';
  screenImage.alt = 'Pulshain · ' + button.textContent;
  $('#index').textContent = '0' + (current + 1) + ' / 04';
}

function translate(code) {
  locale = code === 'de' ? 'de' : 'en';
  const german = locale === 'de';
  document.documentElement.lang = locale;
  document.title = german ? 'Pulshain — Open-Source-Fitnessapp' : 'Pulshain — Open-source fitness tracking';
  translations.forEach(el => { el.textContent = el.dataset[locale]; });
  language.textContent = german ? 'EN' : 'DE';
  language.setAttribute('aria-label', german ? 'English' : 'Deutsch');
  $('#prev').setAttribute('aria-label', german ? 'Vorherige Ansicht' : 'Previous view');
  $('#next').setAttribute('aria-label', german ? 'Nächste Ansicht' : 'Next view');
  $('dialog button').setAttribute('aria-label', german ? 'Schließen' : 'Close');
  previews.forEach((link, index) => {
    const image = link.querySelector('img');
    image.src = locale + '-' + link.dataset.view + '.png';
    image.alt = views[index].textContent + (german ? ' erkunden' : ' preview');
  });
  show(current);
}
const previews = document.querySelectorAll('[data-view]');
previews.forEach((link, index) => {
  link.onclick = () => show(index);
});
translate(locale);
language.onclick = () => {
  translate(locale === 'de' ? 'en' : 'de');
  const url = new URL(location.href);
  url.searchParams.set('lang', locale);
  history.replaceState(null, '', url);
};
views.forEach((button, i) => {
  button.onclick = () => show(i);
  button.onkeydown = event => {
    const delta = {ArrowDown: 1, ArrowUp: -1}[event.key];
    if (!delta) return;
    event.preventDefault();
    show(i + delta);
    views[current].focus();
  };
});
$('#prev').onclick = () => show(current - 1);
$('#next').onclick = () => show(current + 1);
let start;
screenImage.ontouchstart = event => {
  start = event.touches.length === 1 ? event.touches[0] : null;
};
screenImage.ontouchend = event => {
  if (!start) return;
  const end = event.changedTouches[0];
  const dx = end.clientX - start.clientX;
  if (Math.abs(dx) > Math.max(50, Math.abs(end.clientY - start.clientY))) show(current - Math.sign(dx));
  start = null;
};
const dialog = $('dialog');
const video = $('video');
$('.tour').onclick = event => {
  if (!dialog.showModal) return;
  event.preventDefault();
  dialog.showModal();
  video.play().catch(() => { /* Native controls remain available. */ });
};
dialog.onclick = event => { if (event.target === dialog) dialog.close(); };
dialog.onclose = () => { video.pause(); video.currentTime = 0; };
