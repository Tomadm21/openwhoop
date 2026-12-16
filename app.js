const $ = selector => document.querySelector(selector);
const views = [...document.querySelectorAll('.views button')];
const slides = [...document.querySelectorAll('[data-view]')];
const language = $('#lang');
const locale = document.documentElement.lang;
const requested = new URL(location.href).searchParams.get('lang');
if (['en', 'de'].includes(requested) && requested !== locale) {
  location.replace(language.href + location.hash);
}
let current = 0;
const motion = matchMedia('(prefers-reduced-motion: no-preference)');
const tint = ['#dcd5e9', '#f1d9cb', '#cfe4d2', '#ecd8c9'];
const ease = 'cubic-bezier(.2,.72,.24,1)';

function placeIndicator() {
  const button = views[current];
  $('.views').style.setProperty('--left', button.offsetLeft + 'px');
  $('.views').style.setProperty('--width', button.offsetWidth + 'px');
}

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
  placeIndicator();
  if (change && motion.matches) {
    document.getElementById(id).animate([
      { opacity: 0, transform: 'translateY(8px)' },
      { opacity: 1, transform: 'none' }
    ], { duration: 380, easing: ease });
  }
  $('#index').textContent = '0' + (current + 1) + ' / 04';
}

if ('ResizeObserver' in window) {
  const observer = new ResizeObserver(placeIndicator);
  views.forEach(button => observer.observe(button));
  observer.observe($('.views'));
}
const route = new URL(location.href);
const selected = views.findIndex(button => button.getAttribute('aria-controls') === route.searchParams.get('view'));
show(Math.max(0, selected));
language.onclick = () => {
  const target = new URL(language.href);
  if (current) target.searchParams.set('view', views[current].getAttribute('aria-controls'));
  target.hash = location.hash;
  language.href = target.href;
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
// Keep vertical scrolling and pinch zoom native. Capture only horizontal drags.
const stage = $('.stage');
let drag;
let swiped = false;
function releaseDrag() {
  drag = null;
  stage.classList.remove('dragging');
  stage.style.removeProperty('--drag');
}
stage.onpointerdown = event => {
  if (!event.isPrimary || event.button !== 0) return releaseDrag();
  swiped = false;
  drag = { id: event.pointerId, x: event.clientX, y: event.clientY };
};
stage.onpointermove = event => {
  if (drag?.id !== event.pointerId) return;
  const dx = event.clientX - drag.x;
  const dy = event.clientY - drag.y;
  if (!swiped) {
    if (Math.abs(dx) < 8) return;
    if (Math.abs(dx) <= Math.abs(dy)) return releaseDrag();
    swiped = true;
    stage.setPointerCapture(event.pointerId);
    stage.classList.add('dragging');
  }
  if (motion.matches) stage.style.setProperty('--drag', Math.max(-65, Math.min(dx * .5, 65)) + 'px');
};
stage.onpointerup = event => {
  if (drag?.id !== event.pointerId) return;
  const dx = event.clientX - drag.x;
  if (swiped && Math.abs(dx) > 40) show(current - Math.sign(dx));
  releaseDrag();
};
stage.onpointercancel = releaseDrag;
stage.onlostpointercapture = event => { if (event.target === stage) releaseDrag(); };
stage.onpointerleave = () => { if (!swiped) releaseDrag(); };
const viewer = $('#viewer');
slides.forEach((slide, i) => {
  slide.onclick = event => {
    if (swiped && event.detail > 0) return;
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

const orbit = $('.orbit g');
for (let i = 0; i < 30; i++) {
  const ellipse = document.createElementNS('http://www.w3.org/2000/svg', 'ellipse');
  ellipse.setAttribute('cx', 800);
  ellipse.setAttribute('cy', 320);
  ellipse.setAttribute('rx', 795 - i * 7);
  ellipse.setAttribute('ry', 80 + i * 6);
  ellipse.setAttribute('transform', 'rotate(' + (i * .68 - 12) + ' 800 320)');
  ellipse.setAttribute('pathLength', 1);
  ellipse.style.animationDelay = i * 24 + 'ms';
  orbit.append(ellipse);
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
