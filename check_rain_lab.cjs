// Use Node.js 22 after reviewing rain-lab.html. Only built-in Node modules.
'use strict';
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { createHash } = require('node:crypto');
const vm = require('node:vm');
const read = file => readFileSync(join(__dirname,file),'utf8').replaceAll('\r\n','\n');
const html = read('rain-lab.html');
const yaml = read('rain_laundry.yaml');
assert.equal(createHash('sha256').update(yaml).digest('hex'),
  '203edfcf61e53c92bbe900c007120afb3bc1d76fcb57cc5166375ef31c467cca',
  'Check the model against the changed blueprint before updating this fingerprint.');
assert.match(html, /default-src 'none'/);
assert.doesNotMatch(html, /https?:|SPT_|\b(?:src|href|action)\s*=|\b(?:fetch|WebSocket|XMLHttpRequest|sendBeacon|localStorage|sessionStorage|cookie|innerHTML|import|require)\b/i);
assert.match(html, /WxPusher 团队.*AI 辅助/);

// Small DOM stub. This checks interaction and text, not browser layout.
class Element {
  constructor(tag) {
    this.tag = tag;
    this.children = [];
    this.style = {};
    this.events = {};
    this.attrs = {};
    this.selectedIndex = -1;
  }
  append(...items) { this.children.push(...items); }
  replaceChildren() { this.children = []; }
  setAttribute(k,v) { this.attrs[k]=v; }
  addEventListener(event,func) { this.events[event]=func; }
}
const ids = new Map();
for (const [,tag,id] of html.matchAll(/<([a-z]+)\b[^>]*\bid="([^"]+)"/g)) {
  assert.ok(!ids.has(id));
  ids.set(id,new Element(tag));
}
const get = id => ids.get(id);
const document = {getElementById:get,createElement:tag=>new Element(tag)};
const script = [...html.matchAll(/<script id="(?:model|controls)">([\s\S]*?)<\/script>/g)];
assert.equal(script.length,2);
const {replay} = vm.runInNewContext(script.map(m=>m[1]).join('\n') +
  '\n;({replay})', {document}, {timeout:1000});
const buttons = get('examples').children;
const fields = ['clothes','first','second'].map(get);
const checks = () => get('chart').children[2].children[1].children.filter(n=>n.tag==='b');
const expectedText = times => times.length === 0 ? '0 次 · 没有提醒' :
    times.length+' 次 · 第 '+times.join('、')+' 秒';
assert.equal(get('answer').textContent,expectedText([]));
assert.equal(buttons.length,8);
assert.deepEqual(fields.map(n=>n.children.length),[5,5,3]);
assert.equal(get('base').children[2].children[1].children[1].textContent,'✓ 11');
[[],[],[],[17],[11,25],[11],[],[11]].forEach((times,i)=>{
  buttons[i].events.click();
  assert.equal(get('answer').textContent,expectedText(times));
  assert.equal(buttons[i].attrs['aria-pressed'],'true');
  assert.equal(buttons.filter(b=>b.attrs['aria-pressed']==='true').length,1);
});
buttons[4].events.click();
fields[0].selectedIndex = 3;
fields[0].events.change();
assert.deepEqual(checks().map(n=>n.textContent),['✓ 11','× 25']);
assert.match(get('answer').textContent,/1 次 · 第 11 秒/);

// Independent timetable of deadlines for the five early and three late patterns.
const firstDue = [11,15,null,17,null];
const wearing = [
  t=>t>=2,
  t=>t>=8,
  t=>t>=2 && t!==8,
  t=>t>=2 && t<16,
  ()=>false
];
let count = 0;
for (let a=0;a<5;a++) for (let b=0;b<5;b++) for (let c=0;c<3;c++) {
  const pattern = [a,b,c];
  const due = [firstDue[b],c===1?25:null].filter(t=>t!==null);
  const hit = due.filter(t=>Array.from({length:6},(_,offset)=>wearing[a](t-offset)).every(Boolean));
  const result = replay(...pattern);
  assert.deepEqual(Array.from(result.hits),hit,String(pattern));
  assert.deepEqual(Array.from(result.notes.filter(evt=>evt.hit),evt=>evt.t),hit);
  const timestamps = Array.from(result.notes,n=>n.t);
  assert.deepEqual(timestamps,timestamps.slice().sort((x,y)=>x-y));
  for (const segments of Object.values(result.bars)) {
    let previous = 0;
    for (const [start,end] of segments) {
      assert.ok(start>=previous && end>start && end<=28);
      previous=end;
    }
  }
  for (let t=0;t<28;t++) {
    const at = row=>row.find(([start,end])=>start<=t && end>t)?.[2];
    assert.equal(at(result.bars.clothes)==='out',wearing[a](t));
    let rain = t<6 ? undefined : 'wet';
    if (t>=8 && t<10) rain=['wet',undefined,'lost','lost','wet'][b];
    if (b===3 && t>=10 && t<12) rain=undefined;
    if (t>=18 && t<20) rain=['wet',undefined,'lost'][c];
    assert.equal(at(result.bars.rain),rain);
  }
  fields.forEach((el,i)=>el.selectedIndex=pattern[i]);
  fields[count%3].events.change();
  assert.equal(get('answer').textContent,expectedText(hit));
  assert.deepEqual(checks().map(n=>n.textContent),due.map(t=>(hit.includes(t)?'✓ ':'× ')+t));
  assert.equal(get('notes').children.length,result.notes.length);
  assert.ok(get('tip').textContent.length>0);
  count++;
}
console.log('PASS: 8 presets,',count,'combinations, simulated controls and offline checks.');
