'use strict';
// A local sample week. Only the displayed Tuesday has readings in the app captures.
const de = document.documentElement.lang === 'de';
const t = (en, german) => de ? german : en;
const fmt = n => new Intl.NumberFormat(de ? 'de-DE' : 'en-US').format(n);
const phone = document.querySelector('.sandbox');
const display = phone.querySelector('.display');
const dock = phone.querySelector('.dock');
const sheet = phone.querySelector('.sheet');
const panel = phone.querySelector('.panel');
const tabs = [...document.querySelectorAll('.choices button')];
const screens = tabs.map(b => b.dataset.screen);
const days = t(['Mon','Tue','Wed','Thu','Fri','Sat','Sun'],['Mo','Di','Mi','Do','Fr','Sa','So']);
const moves = t(['Leg press','Bench press','Barbell row','Romanian deadlift','Barbell curl'],
  ['Beinpresse','Bankdrücken','Langhantelrudern','Rumänisches Kreuzheben','Langhantelcurl']);
const meals = t(['Breakfast','Lunch','Dinner','Snacks'],['Frühstück','Mittagessen','Abendessen','Snacks']);
// Example servings, never read from a user account.
const foods = [
  [t('Oats','Haferflocken'),50,185,7,30,4],['Skyr',170,110,18,8,1],
  [t('Nuts','Nüsse'),30,185,5,4,16],[t('Banana','Banane'),120,105,1,27,0],
  [t('Rice','Reis'),150,195,4,42,1],['Tofu',100,140,15,3,8],
];
const nutrients = [t('Protein','Eiweiß'),t('Carbs','Kohlenhydrate'),t('Fat','Fett')];
const sleep = t('Sleep','Schlaf'), health = t('Health','Gesundheit');
const recovery = t('Recovery','Erholung'), strain = t('Strain','Belastung');
const noData = t('No reading','Keine Messung');
const plan = t('Muscle growth plan','Muskelaufbauplan');
const labels = tabs.map(b=>b.textContent);
const paths = {
  today:'M2 11 12 2l10 9M5 10v11h5v-7h4v7h5V10',
  activity:'m3 13 8 8m-9-5 6 6M13 3l8 8m-5-9 6 6M7 17 17 7M6 11l-3 3m7 7 3-3M11 6l3-3m7 7-3 3',
  nutrition:'M3 3v6q0 3 3 3h2q3 0 3-3V3M7 3v18M20 3q-5 3-5 12h5m0-12v18',
  statistics:'M4 20v-6h3v6zM11 20V9h3v11zM18 20V4h3v16z',
  info:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M12 11v6M12 7v1',
  sleep:'M20 14A9 9 0 0 1 10 3a9 9 0 1 0 10 11Z',
  pulse:'M2 12h5l3-9 4 18 3-9h5',
  health:'M12 21 3 12C-2 5 7 0 12 6c5-6 14-1 9 6ZM3 12h5l2-3 4 6 2-3h5',
  bolt:'M13 2 3 14h8l-1 8 11-13h-9z',
  battery:'M7 5H3v14h4M16 5h4v14h-4M23 10v4M13 6l-4 7h5l-3 5',
  gear:'M9 2h6l1 3 3 1 3 5-2 2 1 4-5 4-3-1-3 2-6-4 1-4-3-3 3-5 3-1zM15 12a3 3 0 1 1-6 0 3 3 0 0 1 6 0',
  calendar:'M3 5h18v16H3zM7 3v4m10-4v4M3 10h18',
  flame:'M12 2c2 6 8 8 7 14a7 7 0 1 1-14-3l3-4c0 3 2 4 3 4 2-2 2-6 1-11z',
  plus:'M4 12h16M12 4v16', arrow:'M4 12h16m-7-7 7 7-7 7',
  history:'M3 5v6h6M3 11a9 9 0 1 1 2 7M12 7v5l3 2',
};
const icon = (name,color='currentColor') => `<svg aria-hidden="true" viewBox="0 0 24 24" style="color:${color}"><path d="${paths[name]}"/></svg>`;
const btn = (action,html,cls='',label='') => `<button type="button" class="${cls}" data-action="${action}"${label?` aria-label="${label}"`:''}>${html}</button>`;
const card = html => `<div class="tile">${html}</div>`;
const row = (action,left,right='') => btn(action,`<span>${left}</span><span>${right} <i>›</i></span>`,'line');
const date = i => de ? `${14+i}. Dez. 2026` : `${days[i]}, Dec ${14+i}`;
const total = (list,fn) => list.reduce((sum,item)=>sum+fn(item),0);
const volume = d => total(d.sets,s=>s.kg*s.reps);
const intake = (d,n) => total(d.food,f=>foods[f.id][n]);
let week, day, view, sub, target, panelName, previousFocus;
function reset(){
  week = days.map(()=>({sets:[],food:[]}));
  day=1;
  target=2200;
  closePanel();
  go(0);
}
function calendar(){
  return `<div class="calendar">${btn('week',date(day)+' ⌄')}${btn('day:1','↻','',t('Return to Tuesday','Zurück zum Dienstag'))}</div>
    <div class="dates">${days.map((name,i)=>btn('day:'+i,`${name}<b>${14+i}</b>`,day===i?'current':'')).join('')}</div>`;
}
function segments(names){
  return `<div class="segments">${names.map((name,i)=>btn('sub:'+i,name,sub===i?'selected':'')).join('')}</div>`;
}
function chips(last){
  return `<div class="chips">${btn('sleep',icon('sleep','#9ed2ff')+sleep)}
    ${btn('health',icon('health','#ff945f')+health)}${last}</div>`;
}
function rings(){
  const ring=(r,w,p,color,bg)=>`<circle cx="100" cy="100" r="${r}" stroke-width="${w}" stroke="${bg}"/>
    ${day===1?`<circle cx="100" cy="100" r="${r}" stroke-width="${w}" stroke="${color}" pathLength="100" stroke-dasharray="${p} 100"/>`:''}`;
  return btn('health',`<svg viewBox="0 0 200 200" aria-hidden="true">
    ${ring(90,18,0,'transparent','#2b2b2e')}${ring(68,17,72,'#45cf69','#14311e')}
    ${ring(46,17,100*9.4/21,'#ef9067','#392219')}</svg>`,'rings',health);
}
function today(){
  return chips(btn('go:2',icon('nutrition','#69e584')+t('Log food','Eintragen')))+rings()+
    row('sleep',icon('sleep')+sleep,noData)+
    row('recovery',icon('battery','#2be45b')+recovery,day===1?'<strong>72</strong>/100':'—')+
    row('strain',icon('bolt','#f89c6d')+strain,day===1?`<strong>${fmt(9.4)}</strong>/21`:'—')+
    row('sleep',icon('info')+sleep,t('No reason recorded','Kein Grund erfasst'))+
    card(row('go:1',icon('activity','#ff8854')+plan,icon('arrow'))+row('week',icon('calendar')+t('My week','Meine Woche')));
}
function exercise(i){
  return btn('lift:'+i,`<span class="pose pose${i}"></span>${moves[i]}<small>${t('3 sets','3 Sätze')}</small>`,'move');
}
function activity(d){
  const nav=segments([t('For you','Für dich'),t('Activities','Aktivitäten'),t('History','Verlauf')]);
  if(sub===1)return nav+card(moves.map((m,i)=>row('lift:'+i,icon('activity')+m)).join(''));
  if(sub===2)return nav+history(false);
  return nav+card(`<div class="cycle"><div><b>${t('Training cycle','Trainingszyklus')}</b><small>${t('Build muscle · Full body','Aufbau · Ganzkörper')}</small></div>${icon('calendar')}</div>`+
    row('week',icon('calendar')+t('Plan week','Woche planen')))+
    card(`<h3>${icon('activity','#ff8854')}${plan}</h3>
      <small>${d.sets.length} ${t('sets logged · 5 exercises','Sätze erfasst · 5 Übungen')}</small>
      <div class="moves">${[0,1,2].map(exercise).join('')}</div>`+
      btn('plan',icon('arrow')+t('Open session plan','Einheit ansehen'),'primary'))+
    card(row('sub:1',icon('plus')+t('Choose activity','Aktivität wählen'))+row('sub:2',icon('history')+t('Workout history','Trainingsverlauf')));
}
function history(food){
  return card(week.map((d,i)=>row('review:'+i,days[i]+' '+(14+i),food?
    (d.food.length?intake(d,2)+' kcal':'—'):(d.sets.length?fmt(volume(d))+' kg':'—'))).join(''));
}
function nutrition(d){
  const nav=segments([t('Today','Heute'),t('Week','Woche'),t('Goals','Ziele')]);
  if(sub===1)return nav+history(true);
  if(sub===2)return nav+card(row('goal',t('Calorie goal','Kalorienziel'),target+' kcal'));
  const logged=d.food.length>0;
  return nav+`<div class="caption">${t('Overview','Übersicht')}</div>`+
    card(`<div class="macros">${icon('flame','#45db54')}<strong>${logged?intake(d,2)+' kcal':'—'}</strong>
      <small>${logged?'/ '+target+' kcal':t('Nothing logged yet','Noch nichts eingetragen')}</small>
      <div class="three">${nutrients.map((n,i)=>`<div>${logged?intake(d,i+3)+' g':'—'}<small>${n}</small></div>`).join('')}</div></div>`+
    btn('goal',t('Review calorie targets','Kalorienziel anpassen'),'primary')+
    btn('meal:0',icon('plus')+t('Log food','Mahlzeit eintragen'),'add'))+
    `<div class="caption">${t('Occasions','Mahlzeiten')}</div>`+
    card(meals.map((name,i)=>{
      const entries=d.food.filter(f=>f.meal===i);
      return row('meal:'+i,icon('nutrition')+name,(entries.length?total(entries,f=>foods[f.id][2])+' kcal ':'')+icon('plus'));
    }).join(''));
}
function statistics(){
  const nav=segments([t('Training','Training'),labels[2],'Cardio'])+chips(btn('week',t('7 days','7 Tage')+' ⌄'));
  const series=[
    [[strain,week.map((_,i)=>i===1?9.4:null),'/21'],[t('Training volume','Trainingsvolumen'),week.map(d=>d.sets.length?volume(d):null),'kg'],[recovery,week.map((_,i)=>i===1?72:null),'/100']],
    [[t('Energy','Energie'),week.map(d=>d.food.length?intake(d,2):null),'kcal'],...nutrients.map((name,i)=>[name,week.map(d=>d.food.length?intake(d,i+3):null),'g'])],
    [[t('Heart rate','Herzfrequenz'),week.map(()=>null),'bpm']],
  ][sub];
  return nav+series.map(([name,values,unit])=>card(`<div class="chartTitle">${name} · ${t('7 days','7 Tage')}<small>${unit}</small></div>`+
    (values.every(v=>v===null)?`<div class="empty">${icon('statistics')}${t('No readings in this period','Keine Werte im Zeitraum')}</div>`:
    `<div class="bars">${values.map((v,i)=>btn('review:'+i,`${v===null?'—':fmt(v)}<span style="height:${v===null?0:Math.round(54*v/Math.max(...values))}px"></span>${days[i]}`)).join('')}</div>`))).join('');
}
function paint(){
  const titles=[t('Hello','Hallo'),...labels.slice(1)];
  const saved=week.filter(d=>d.sets.length).length;
  const badge=view===0 ? btn('week',icon('flame','#ff945f')+saved,'badge',t('Training days','Trainingstage')) :
    view===1 ? btn('plan',icon('pulse','#49dd62')+t('Active','Aktiv')+' ⌄','badge') : '';
  phone.dataset.view=screens[view];
  const y=display.scrollTop;
  display.innerHTML=`<div class="topline"><span>${titles[view]}</span>${badge}${btn('settings',icon('gear'),'',t('Settings','Einstellungen'))}</div>`+
    (view===3?'':calendar())+[today,activity,nutrition,statistics][view](week[day]);
  display.scrollTop=y;
  display.setAttribute('aria-label',labels[view]);
}
function go(i){
  const before=view;
  view=i;
  sub=0;
  tabs.forEach((b,j)=>b.setAttribute('aria-pressed',String(j===i)));
  dock.innerHTML=screens.map((name,j)=>btn('go:'+j,icon(name),j===i?'current':'',labels[j])).join('');
  dock.children[i].setAttribute('aria-current','page');
  phone.querySelector('.announce').textContent=labels[i];
  document.querySelectorAll('.wing').forEach((img,j)=>{
    const dest=(view+(j?1:3))%4;
    img.parentElement.setAttribute('aria-label',labels[dest]);
    img.parentElement.onclick=()=>{closePanel();go(dest);};
    img.src=img.src.replace(/-(today|activity|nutrition|statistics)\.png$/, '-'+screens[dest]+'.png');
  });
  paint();
  display.scrollTop=0;
  if(before!==undefined && before!==i && matchMedia('(prefers-reduced-motion:no-preference)').matches){
    display.animate([{opacity:.55,transform:'translateX('+(before<i?14:-14)+'px)'},{opacity:1,transform:'none'}],{duration:240,easing:'ease-out'});
  }
}
function closePanel(){
  sheet.hidden=true;
  display.inert=dock.inert=false;
  panel.replaceChildren();
  panelName='';
  if(previousFocus) {
    (previousFocus.isConnected ? previousFocus : display).focus({preventScroll:true});
    previousFocus=null;
  }
}
function show(title,contents){
  if(sheet.hidden)previousFocus=document.activeElement;
  sheet.hidden=false;
  dock.inert=display.inert=true;
  panel.innerHTML=`<div class="panelHead"><h3 id="panel-title">${title}</h3>${btn('close','×','',t('Close','Schließen'))}</div>${contents}`;
  panel.scrollTop=0;
  panel.querySelector('button').focus({preventScroll:true});
}
function summary(d){
  return row('plan',labels[1],d.sets.length?fmt(volume(d))+' kg':'—')+
    row('meal:0',labels[2],d.food.length?intake(d,2)+' kcal':'—')+
    row('recovery',recovery,day===1?'72 / 100':'—')+row('strain',strain,day===1?fmt(9.4)+' / 21':'—');
}
function listEntries(){
  const [kind,key]=panelName.split(':');
  const i=Number(key), d=week[day], lifting=kind==='lift';
  const entries=lifting?d.sets:d.food;
  const filtered=entries.filter(entry=>(lifting?entry.move:entry.meal)===i);
  const title=lifting?fmt(total(filtered,s=>s.kg*s.reps))+t(' kg volume',' kg Volumen'):
    total(filtered,f=>foods[f.id][2])+' kcal · '+total(filtered,f=>foods[f.id][3])+' g '+nutrients[0];
  panel.querySelector('output').textContent=title;
  panel.querySelector('ol').innerHTML=entries.map((entry,index)=>{
    if((lifting?entry.move:entry.meal)!==i)return '';
    const label=lifting?`${entry.reps} × ${fmt(entry.kg)} kg`:foods[entry.id][0]+' · '+foods[entry.id][1]+' g';
    return `<li>${label}${btn('remove:'+index,'×','',t('Remove ','Entfernen ')+label)}</li>`;
  }).join('');
}
function openPanel(action){
  panelName=action;
  const [kind,key]=action.split(':'), i=Number(key);
  if(kind==='lift'){
    show(moves[i],`<output id="volume" aria-live="polite"></output>
      <form id="log" autocomplete="off">
        <label>kg<input name="kg" type="number" step=".5" min=".5" max="500" required value="40"></label>
        <label>${t('Reps','Wdh.')}<input name="reps" type="number" min="1" max="100" required value="8"></label>
        <button class="primary">${t('Add set','Satz hinzufügen')} +</button>
      </form><ol id="sets"></ol>`+btn('plan',t('Session plan','Trainingsplan'),'add'));
    listEntries();
  } else if(kind==='meal'){
    show(meals[i],`<output id="protein" aria-live="polite"></output><ol id="meals"></ol>
      <div id="menu">${foods.map(([name,grams,kcal],id)=>row('add:'+id,name+' · '+grams+' g',kcal+' kcal +')).join('')}</div>`);
    listEntries();
  } else if(kind==='goal'){
    show(t('Calorie goal','Kalorienziel'),`<form id="goal"><label>kcal<input type="number" name="energy" min="1" max="9999" required value="${target}"></label>
      <button class="primary">${t('Save','Speichern')}</button></form>`);
  } else if(kind==='plan'){
    show(plan,moves.map((name,j)=>row('lift:'+j,name,week[day].sets.filter(s=>s.move===j).length+' / 3')).join(''));
  } else if(kind==='settings'){
    show('Pulshain Demo',`<p>${t('This sample week stays in this tab. Reloading clears all changes.','Die Beispielwoche bleibt in diesem Tab. Beim Neuladen werden deine Änderungen gelöscht.')}</p>`+
      btn('reset',t('Reset demo','Demo zurücksetzen'),'primary'));
  } else if(kind==='week'){
    show(t('My week','Meine Woche'),days.map((name,j)=>row('review:'+j,date(j),week[j].sets.length+' '+t('sets','Sätze'))).join(''));
  } else if(kind==='health'||kind==='review'){
    if(kind==='review'){day=i;paint();}
    show(date(day),summary(week[day]));
  } else if(kind==='sleep'){
    show(sleep,`<p>${t('No sleep was recorded for this sample night. Sleep stages are unavailable.','Für diese Beispielnacht liegt keine Schlafmessung vor. Es sind keine Schlafphasen verfügbar.')}</p>`);
  } else {
    const rest=kind==='recovery';
    show(rest?recovery:strain,`<strong>${day===1?(rest?'72 / 100':fmt(9.4)+' / 21'):noData}</strong>
      <p>${date(day)} · ${t('Sample data','Beispieldaten')}</p>`+btn('go:3',labels[3],'primary'));
  }
}
function changed(){
  listEntries();
  const list=panel.querySelector('ol');
  list.scrollTop=list.scrollHeight;
  paint();
  phone.querySelector('.announce').textContent=panel.querySelector('output').textContent;
}
phone.addEventListener('submit',event=>{
  event.preventDefault();
  const form=event.target;
  if(form.id==='goal'){
    target=form.elements.energy.valueAsNumber;
    closePanel();
    paint();
    return;
  }
  week[day].sets.push({move:Number(panelName.split(':')[1]),kg:form.elements.kg.valueAsNumber,reps:form.elements.reps.valueAsNumber});
  changed();
});
phone.addEventListener('click',event=>{
  if(event.target===sheet){closePanel();return;}
  const action=event.target.closest('button')?.dataset.action;
  if(!action)return;
  const [kind,key]=action.split(':'), i=Number(key);
  switch(kind){
    case 'go': closePanel();go(i);dock.children[i].focus({preventScroll:true});break;
    case 'day': day=i;paint();display.querySelector('.current').focus({preventScroll:true});break;
    case 'sub': sub=i;paint();display.scrollTop=0;display.querySelector('.selected').focus({preventScroll:true});break;
    case 'close': closePanel();break;
    case 'reset': reset();break;
    case 'add':
      week[day].food.push({id:i,meal:Number(panelName.split(':')[1])});
      changed();
      panel.scrollTop=0;
      break;
    case 'remove': {
      const entries=panelName.startsWith('lift:')?week[day].sets:week[day].food;
      entries.splice(i,1);changed();break;
    }
    default: openPanel(action);
  }
});
document.addEventListener('keydown',e=>{if(!sheet.hidden && e.key==='Escape')closePanel();});
tabs.forEach((b,i)=>b.onclick=()=>{closePanel();go(i);});
document.getElementById('restart').onclick=reset;
let start;
display.addEventListener('pointerdown',e=>{start=[e.clientX,e.clientY];});
display.addEventListener('pointercancel',()=>{start=null;});
display.addEventListener('pointerup',e=>{
  if(!start)return;
  const dx=e.clientX-start[0], dy=e.clientY-start[1];
  start=null;
  if(Math.abs(dx)>60 && Math.abs(dx)>2*Math.abs(dy)){
    go((view+(dx<0?1:3))%4);
  }
});
reset();
