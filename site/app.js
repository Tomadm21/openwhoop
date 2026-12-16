const $ = selector => document.querySelector(selector);
const views = [...document.querySelectorAll('.views button')];
const screenImage = $('#screen');
const translations = [...document.querySelectorAll('[data-de]')];
const language = $('#lang');
const query = new URL(location.href);
let current = 0;
let locale = query.searchParams.get('lang') || navigator.language.split('-')[0];
translations.forEach(el => { el.dataset.en = el.textContent; });

const motion = matchMedia('(prefers-reduced-motion: no-preference)');
const tint = ['#dcd5e9', '#f1d9cb', '#cfe4d2', '#ecd8c9'];
const ease = 'cubic-bezier(.2,.72,.24,1)';

function show(index) {
  const change = index - current;
  current = (index + views.length) % views.length;
  views.forEach((button, i) => {
    button.setAttribute('aria-expanded', String(i === current));
    button.setAttribute('aria-disabled', String(i === current));
    document.getElementById(button.getAttribute('aria-controls')).hidden = i !== current;
  });
  const button = views[current];
  const id = button.getAttribute('aria-controls');
  screenImage.src = locale + '-' + id + '.png';
  $('figure').style.setProperty('--tint', tint[current]);
  if (change && motion.matches) {
    const step = Math.sign(change);
    screenImage.animate([
      { opacity: .35, transform: 'translateX(' + step * 12 + '%)' },
      { opacity: 1, transform: 'none' }
    ], { duration: 450, easing: ease });
    document.getElementById(id).animate([
      { opacity: 0, transform: 'translateY(8px)' },
      { opacity: 1, transform: 'none' }
    ], { duration: 380, easing: ease });
  }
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
  document.querySelectorAll('dialog button').forEach(button => {
    button.setAttribute('aria-label', german ? 'Schließen' : 'Close');
  });
  $('.phone').setAttribute('aria-label', german ? 'Ansicht vergrößern' : 'Enlarge preview');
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
let swiped = false;
screenImage.ontouchstart = event => {
  swiped = false;
  start = event.touches.length === 1 ? event.touches[0] : null;
};
screenImage.ontouchend = event => {
  if (!start) return;
  const end = event.changedTouches[0];
  const dx = end.clientX - start.clientX;
  swiped = Math.abs(dx) > Math.max(50, Math.abs(end.clientY - start.clientY));
  if (swiped) show(current - Math.sign(dx));
  start = null;
};
const viewer = $('#viewer');
$('.phone').onclick = event => {
  if (swiped && event.pointerType === 'touch') return;
  const image = viewer.querySelector('img');
  image.src = screenImage.src;
  image.alt = screenImage.alt;
  viewer.showModal();
  viewer.querySelector('.detail').scrollTop = 0;
};
const dialog = $('#movie');
const video = $('video');
$('.tour').onclick = event => {
  if (!dialog.showModal) return;
  event.preventDefault();
  dialog.showModal();
  video.play().catch(() => { /* Native controls remain available. */ });
};
for (const modal of [dialog, viewer]) {
  modal.onclick = event => { if (event.target === modal) modal.close(); };
}
dialog.onclose = () => { video.pause(); video.currentTime = 0; };

// Draw a single flowing ribbon with an offset between adjacent curves.
const ribbon = $('.trace g');
for (let line = 0; line < 42; line++) {
  const t = line / 41;
  const path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
  path.setAttribute('pathLength', '1');
  path.setAttribute('d', [
    'M -10 ' + (605 + t * 170),
    'C 360 ' + (870 - t * 170) + ' 625 ' + (864 - t * 148) + ' 836 ' + (522 + t * 135),
    'S 1240 ' + (84 + t * 620) + ' 1620 ' + (180 + t * 212)
  ].join(' '));
  path.style.animationDelay = line * 10 + 'ms';
  ribbon.append(path);
}

if ('IntersectionObserver' in window && motion.matches) {
  const reveal = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      entry.target.classList.add('arrive');
      reveal.unobserve(entry.target);
    }
  }, { threshold: .06 });
  document.querySelectorAll('.split > *, aside').forEach(el => reveal.observe(el));
}
