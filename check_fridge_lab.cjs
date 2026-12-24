"use strict"
// Node.js 22. Run this only after reviewing the accompanying offline HTML.
const assert = require("node:assert/strict")
const { readFileSync } = require("node:fs")
const { join } = require("node:path")
const { createHash } = require("node:crypto")
const vm = require("node:vm")
const html = readFileSync(join(__dirname,"fridge-lab.html"),"utf8")
const blueprint = readFileSync(join(__dirname,"fridge_door.yaml"),"utf8")
assert.equal(createHash("sha256").update(blueprint.replaceAll("\r\n","\n")).digest("hex"),
  "e92596b356633b491f6cf0ca091dbd73827ed7757a2f6227a07f84028d0600a9",
  "Check the model against the changed blueprint before updating its fingerprint")
assert.doesNotMatch(html, /https?:|SPT_|\b(?:src|href|action)=["']|fetch\(|XMLHttpRequest|WebSocket|sendBeacon|localStorage|sessionStorage|document\.cookie/i)
assert.match(html,/default-src 'none'/)
const script = id => html.split('<script id="'+id+'">')[1].split("</script>")[0]
const { model, cases } = vm.runInNewContext(script("clock")+"\n;({ model, cases })",{}, {timeout:500})
new vm.Script(script("controls"))
const run = (i,limit=10) => model(cases[i][1],cases[i][2],limit)
const expect = (r,hits,races=[]) => {
  assert.deepEqual(Array.from(r.hits),hits)
  assert.deepEqual(Array.from(r.races),races)
}
expect(run(0),[])
expect(run(1),[18])
expect(run(2),[])
expect(run(3),[11])
expect(run(4),[])
expect(run(5),[26])
expect(run(6),[],[11])
expect(run(0,6),[])
expect(run(1,6),[14])
expect(run(0,5),[],[6])
expect(run(1,5),[13],[6])
expect(model("off",[...cases[4][2],[1,"off"],[1,"on"],[11,"tick"]],10),[35])
expect(model("off",[[1,"on"],[1,"unknown"],[1,"on"],[12,"tick"]],10),[])
expect(model("off",[[1,"on"],[9,"off"]],10),[])
expect(model("off",[[1,"on"],[11,"off"]],10),[11])
expect(model("off",[[1,"on"],[120,"tick"],[1,"off"],[1,"on"],[121,"tick"]],120),[121,243])
expect(model("off",[[1,"on"],[3600,"tick"]],3600),[3601])
assert.equal(model("off",[[3,"on"],[9,"tick"]],10).due,13)
for (const n of [0,4,10.1,3601,NaN]) assert.throws(()=>model("off",[],n))
for (const n of [0,0.5,-1,7201,NaN]) assert.throws(()=>model("off",[[n,"on"]],10))
assert.throws(()=>model("off",[[1,"unrecognized"]],10))
// Independent reference: inspect the next two samples after each real opening.
// Events are 2 seconds apart, hold is 5 seconds, so no ties are possible.
const alphabet = ["off","on","unknown","unavailable","reload","tick"]
let tested=0
for (let n=0; n<alphabet.length**6; n++) {
  const trace=Array.from({length:6},(_,i)=>alphabet[Math.floor(n/alphabet.length**i)%alphabet.length])
  const events=trace.map(s=>[2,s])
  let state="off"
  const hits=[]
  trace.forEach((s,i)=>{
    if (state==="off" && s==="on" && trace.slice(i+1,i+3).every(x=>x==="on" || x==="tick"))
      hits.push(2*(i+1)+5)
    if (s!=="reload" && s!=="tick") state=s
  })
  expect(model("off",[...events,[6,"tick"]],5),hits)
  tested++
}
console.log("Passed presets, limits and",tested,"synthetic traces.")
