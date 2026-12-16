const $ = selector => document.querySelector(selector);
const views = [...document.querySelectorAll('.views button')];
const slides = [...document.querySelectorAll('[data-view]')];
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
  slides.forEach((slide, i) => {
    const offset = (i - current + slides.length) % slides.length;
    const position = offset === slides.length - 1 ? -1 : offset;
    slide.dataset.position = position;
    slide.inert = position === 2;
    slide.classList.toggle('phone', position === 0);
    slide.querySelector('img').id = position === 0 ? 'screen' : '';
    const action = position === 0
      ? (locale === 'de' ? ' vergrößern' : ' — enlarge')
      : (locale === 'de' ? ' ansehen' : ' — preview');
    slide.setAttribute('aria-label', views[i].textContent + action);
  });
  $('.hero').style.setProperty('--tint', tint[current]);
  if (change && motion.matches) {
    document.getElementById(id).animate([
      { opacity: 0, transform: 'translateY(8px)' },
      { opacity: 1, transform: 'none' }
    ], { duration: 380, easing: ease });
  }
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
  slides.forEach((slide, i) => {
    const image = slide.querySelector('img');
    image.src = locale + '-' + slide.dataset.view + '.png';
    image.alt = views[i].textContent;
  });
  show(current);
}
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
    const delta = {ArrowRight: 1, ArrowLeft: -1}[event.key];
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
$('.stage').ontouchstart = event => {
  swiped = false;
  start = event.touches.length === 1 ? event.touches[0] : null;
};
$('.stage').ontouchend = event => {
  if (!start) return;
  const end = event.changedTouches[0];
  const dx = end.clientX - start.clientX;
  swiped = Math.abs(dx) > Math.max(50, Math.abs(end.clientY - start.clientY));
  if (swiped) show(current - Math.sign(dx));
  start = null;
};
const viewer = $('#viewer');
slides.forEach((slide, i) => {
  slide.onclick = event => {
    if (swiped && event.pointerType === 'touch') return;
    if (i !== current) {
      show(i);
      return;
    }
    const image = viewer.querySelector('img');
    image.src = slide.querySelector('img').src;
    image.alt = views[i].textContent;
    viewer.showModal();
    viewer.querySelector('.detail').scrollTop = 0;
  };
});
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
