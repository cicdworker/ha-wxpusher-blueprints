// Run with node check_washer_lab.cjs. No dependencies or network.
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const html = fs.readFileSync(path.join(__dirname, 'washer-lab.html'), 'utf8');
assert.ok(html.includes("default-src 'none'"));
assert.doesNotMatch(html, /https?:|\b(?:src|href|action)\s*=|\b(?:fetch|WebSocket|XMLHttpRequest|sendBeacon|localStorage|sessionStorage)\b/i);
const script = html.match(/<script id="model">([\s\S]*?)<\/script>/)[1];
const {simulate,examples} = vm.runInNewContext(script + '\n;({simulate,examples})');
let count = 0;
function check(name, rows, expected, config) {
  const result = simulate(rows,config);
  assert.deepEqual(Array.from(result.notices),expected,name);
  assert.equal(result.total,rows.reduce((sum,row)=>sum+row[1],0));
  assert.equal(result.events.filter(e=>e.title==='满足提醒条件').length,expected.length);
  count++;
  return result;
}
const times = [[46],[],[],[60],[28,60],[],[28,70]];
assert.equal(examples.length,times.length);
examples.forEach(([name,rows],i)=>check(name,rows,times[i]));
const run = [[0,1],[30,12]];
check('standby',[[0,20],[1,20]],[]);
check('threshold equality',[[0,1],[10,20],[1,20]],[]);
check('exact seconds',[[0,1],[11,10],[0,15]],[26]);
check('rising again',[[25,20],[10,1],[20,15],[1,20]],[51]);
check('fluctuations',[[0,1],[12,6],[18,6],[0,8],[2,20]],[28]);
check('interrupted start',[[0,1],[12,6],[10,2],[20,6],[1,20]],[]);
check('middle band',[...run,[0,10],[5,5],[1,17]],[43]);
check('idle equality',[...run,[3,20],[1,18]],[48]);
check('timeout',[...run,[5,43201],[1,30]],[]);
check('timeout beats low timer',[...run,[5,43183],[1,15]],[]);
check('one second left',[...run,[5,43182],[1,15]],[43210]);
check('repeated high cannot extend',[...run,[5,43000],[30,190],[1,25]],[]);
check('new run after timeout',[...run,[5,43201],[30,12],[1,20]],[43241]);
check('wrong thresholds',[...run,[1,25]],[],{idleW:10});
check('decimal watts',[[0,1],[10.6,11],[2.49,15]],[27],{runW:10.5,idleW:2.5});
check('shorter pause setting',examples[0][1],[18,36],{idleS:5});
check('longer pause setting',examples[4][1],[70],{idleS:25});
check('long wash',[[0,1],[30,65],[1,240],[20,80],[1,365]],[746],{runS:60,idleS:360});
for (const bad of ['?','kW','unknown','unavailable','NaN',Infinity,'bad',null,-0.5,'','1 kW']) {
  const result = check('invalid '+bad,[...run,[1,9],[bad,1],[1,25]],[]);
  assert.ok(result.events.some(e=>e.at===22 && e.title.includes('取消本轮')));
  check('recover '+bad,[...run,[bad,3],[30,12],[0,20]],[43]);
}
console.log('PASS: '+count+' timing scenarios and offline HTML checks');
