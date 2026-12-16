'use strict';
const byId = id => document.getElementById(id);
const de = document.documentElement.lang === 'de';
const number = new Intl.NumberFormat(de ? 'de-DE' : 'en-US');
const log = byId('log');
let sets, meals;

function list(id, entries, describe) {
  byId(id).replaceChildren(...entries.map((entry, index) => {
    const row = document.createElement('li');
    const remove = document.createElement('button');
    remove.textContent = '×';
    remove.setAttribute('aria-label', (de ? 'Entfernen ' : 'Remove ') + describe(entry));
    remove.onclick = () => {
      entries.splice(index, 1);
      render();
    };
    row.append(describe(entry), remove);
    return row;
  }));
}

function render() {
  const volume = sets.reduce((sum, item) => sum + item.kg * item.reps, 0);
  byId('volume').textContent = number.format(volume) + (de ? ' kg Volumen' : ' kg volume');
  list('sets', sets, item => item.reps + ' × ' + number.format(item.kg) + ' kg');
  const grams = meals.reduce((sum, item) => sum + item.grams, 0);
  byId('protein').textContent = grams + ' / 30 g Protein';
  document.querySelector('progress').value = grams;
  list('meals', meals, item => item.label);
}

log.onsubmit = event => {
  event.preventDefault();
  sets.push({kg:log.elements.kg.valueAsNumber, reps:log.elements.reps.valueAsNumber});
  render();
};
for (const button of document.querySelectorAll('#menu button')) {
  button.onclick = () => {
    meals.push({grams:Number(button.dataset.protein), label:button.textContent.slice(0,-2)});
    render();
  };
}
for (const tab of document.querySelectorAll('.choices button')) {
  tab.onclick = () => {
    for (const other of document.querySelectorAll('.choices button')) {
      other.setAttribute('aria-pressed', String(other === tab));
      byId(other.getAttribute('aria-controls')).hidden = other !== tab;
    }
  };
}
function start() {
  log.reset();
  sets = [{kg:30, reps:10}];
  meals = [];
  render();
}
byId('restart').onclick = start;
start();
