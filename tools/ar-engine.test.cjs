'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const path=require('node:path'),fs=require('node:fs');
const local=x=>path.join(__dirname,x);
const file=local('../Sources/course.json');
const bank=JSON.parse(fs.readFileSync(file,'utf8'));
const source=fs.readFileSync(local('ar-core.js'),'utf8');
const aybEngine=new Function(source+';return aybEngine')();
let seed=101;
const E=aybEngine(bank,()=>((seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296));
const clock=(d=0,h=12)=>new Date(2026,2,7+d,h).getTime(),t0=clock();
const restore=s=>E.load(JSON.stringify(s));
const q=s=>s.round.questions[s.round.index];
const tileAnswer=task=>{
 const available=task.options.map((_,i)=>i);
 return E.cards.get(task.id).tiles.map(t=>available.splice(available.findIndex(i=>task.options[i]===t),1)[0]);
};
const key=task=>task.kind==='build'?tileAnswer(task):task.correct;
const once=(s,id,ms,ok=true)=>{
 assert(E.start(s,'review',0,[id]));
 assert(E.answer(s,ok?q(s).correct:(q(s).correct+1)%3,ms));
 assert(E.next(s));assert(s.round.done);
};
test('Actual corpus, stable IDs and atomic Armenian tiles',()=>{
 assert.equal(E.cards.size,143);
 assert.equal(bank.days.length,30);
 assert.equal([...E.cards.values()].filter(c=>c.small).length,40);
 assert.deepEqual(E.cards.get('read.ՄՈՒՏՔ').tiles,['Մ','ՈՒ','Տ','Ք']);
 assert.deepEqual(E.cards.get('read.թութ').tiles,['թ','ու','թ']);
 for(const [id,c] of E.cards){assert.equal(c.id,id);assert.equal(c.tiles.join(''),c.face);assert(c.day>0&&c.day<=30)}
});
test('Every lesson is solvable with three distinct choices in all four gloss languages',()=>{
 for(const lang of ['tr','en','fr','ru']){
  const s=E.fresh();s.lang=lang;
  for(const d of bank.days){
   assert(E.start(s,'lesson',d.id));
   assert.equal(s.round.questions.length,d.forms.length+d.words.length+1);
   while(!s.round.done){
    const t=q(s);assert.equal(t.options.length,3);assert.equal(new Set(t.options).size,3);
    if(t.kind==='scene'){
     assert.deepEqual(t.options,d.local.options);assert.equal(t.correct,d.scene.answer);
     assert.equal(t.id,'scene.'+d.id);
    }else{
     const c=E.cards.get(t.id);assert.equal(c.day,d.id);
     assert.equal(t.options[t.correct],c.small||c[lang]);
    }
    assert(E.answer(s,t.correct,t0));assert(!s.completed.includes(d.id));assert(E.next(s));
   }
  }
  assert.equal(s.completed.length,30);assert.equal(E.daily(s,t0),143);assert.equal(E.due(s,clock(1)).length,143);
 }
});
test('Scene is mandatory and can be retried without repeating correct cards',()=>{
 let s=E.fresh();E.start(s,'lesson',15);
 while(q(s).kind==='card'){E.answer(s,key(q(s)),t0);E.next(s)}
 E.answer(s,(q(s).correct+1)%3,t0);E.next(s);
 assert(!s.completed.length);assert.equal(s.round.misses.length,1);assert.equal(E.daily(s,t0),4);
 s=restore(s);assert(E.retry(s));assert.equal(q(s).kind,'scene');assert.equal(s.round.questions.length,1);
 E.answer(s,q(s).correct,t0);assert.equal(s.completed.length,0);E.next(s);
 assert.deepEqual(s.completed,[15]);assert(!E.retry(s));assert(!E.next(s));assert.deepEqual(restore(s),s);
});
test('A previously passed scene counts when only individual cards need retry',()=>{
 let s=E.fresh();E.start(s,'lesson',1);const id=q(s).id;
 E.answer(s,(q(s).correct+2)%3,t0);E.next(s);
 while(!s.round.done){E.answer(s,q(s).correct,t0);E.next(s)}
 assert.deepEqual(E.missed(s),[id]);assert.deepEqual(s.completed,[]);assert(E.retry(s));
 assert.equal(q(s).id,id);assert.equal(s.round.questions.length,1);
 E.answer(s,(q(s).correct+1)%3,t0);E.next(s);assert(E.retry(s));
 E.answer(s,q(s).correct,t0);E.next(s);
 assert.deepEqual(s.completed,[1]);assert.equal(E.daily(s,t0),4);
 once(s,id,t0,false);assert.deepEqual(s.completed,[1]);
});
test('Unfinished lessons, invalid picks, duplicate submits and restored locked answers',()=>{
 let s=E.fresh();assert(!E.start(s,'lesson',31));assert(!E.start(s,'lesson',0));
 assert(E.start(s,'lesson',1));assert(!E.next(s));assert(!E.start(s,'mix'));assert(!E.retry(s));
 for(const a of [-1,null,3,0.1,[0],'1',NaN])assert(!E.answer(s,a,t0));
 const id=q(s).id;assert(E.answer(s,(q(s).correct+1)%3,t0));assert(!E.answer(s,q(s).correct,t0));
 const restored=restore(s);assert.deepEqual(restored,s);
 assert(!E.answer(restored,0,t0));restored.round=null;assert.deepEqual(E.missed(restored),[id]);
 assert.equal(restored.completed.length,0);assert.equal(E.daily(restored,t0),1);
});
test('Local-day scheduling 1/3/7/14/30/30 with early practice, midnight, errors and reset',()=>{
 const s=E.fresh(),id='read.ԵԼՔ';let d=0;
 for(const [i,gap] of [1,3,7,14,30,30].entries()){
  once(s,id,clock(d,23));assert.equal(s.traces[id].level,Math.min(i+1,5));
  assert.equal(s.traces[id].due,E.day(clock(d+gap,0)));assert.deepEqual(E.due(s,clock(d+gap-1,23)),[]);
  once(s,id,clock(d,23));assert.equal(s.traces[id].due,E.day(clock(d+gap)));
  assert.equal(E.daily(s,clock(d)),1);assert.equal(E.daily(s,clock(d+1,0)),0);
  d+=gap;assert.deepEqual(E.due(s,clock(d,0)),[id]);
 }
 once(s,id,clock(d),false);assert.deepEqual(E.due(s,clock(d+30)),[]);assert.equal(s.traces[id].level,0);
 once(s,id,clock(d));assert.equal(s.traces[id].due,E.day(clock(d+1)));
});
test('Default review prioritises mistakes, then the oldest due cards and caps at 12',()=>{
 const s=E.fresh(),ids=[...E.cards.keys()].slice(0,16);
 ids.forEach((id,i)=>once(s,id,clock(i-50),i!==14));
 assert.deepEqual(E.due(s,t0),ids.filter((_,i)=>i!==14));assert(E.start(s,'review'));
 assert.deepEqual(s.round.questions.map(t=>t.id),[ids[14],...ids.slice(0,11)]);
});
test('Sound contrasts use the locked guide, include its alternative and never repeat the target',()=>{
 for(const accent of ['east','west']){
  const s=E.fresh();s.accent=accent;assert(E.start(s,'sound'));assert.equal(s.round.questions.length,10);
  s.accent=accent==='east'?'west':'east';
  for(const t of s.round.questions){
   const c=E.cards.get(t.id);assert(!c.small);assert.notEqual(c.east,c.west);
   assert.equal(t.options[t.correct],c[accent]);assert(t.options.includes(c[s.accent]));
   assert.equal(new Set(t.options).size,3);
  }
  assert.deepEqual(restore(s),s);
 }
});
test('Spelling accepts swapped identical tiles but rejects missing, repeated, or invalid indices',()=>{
 let s=E.fresh(),runs=0;
 do{assert(E.start(s,'build'));assert.equal(s.round.questions.length,8);
  for(const t of s.round.questions){
   const c=E.cards.get(t.id);assert(!/\s/.test(c.face));assert(t.options.length>=2&&t.options.length<=9);
   if(new Set(c.tiles).size>1)assert.notEqual(t.options.join(''),c.face);
  }
  if(new Set(q(s).options).size<q(s).options.length)break;
  s.round=null;
 }while(++runs<120);
 assert(s.round);
 const t=q(s),a=key(t),f=E.cards.get(t.id).tiles;
 const i=f.findIndex(x=>f.lastIndexOf(x)!==f.indexOf(x)),j=f.lastIndexOf(f[i]);[a[i],a[j]]=[a[j],a[i]];
 for(const v of [null,[],0,a.slice(1),a.map(()=>0),[...a.slice(1),a.length]])assert(!E.answer(s,v,t0));
 assert(E.answer(s,a,t0));assert.equal(s.round.misses.length,0);a.length=0;assert.equal(s.round.selected.length,t.options.length);
 assert.deepEqual(restore(s),s);
});
test('Spelling errors retry, do not award lessons and cannot erase reading errors',()=>{
 const s=E.fresh();E.start(s,'build');const id=q(s).id;
 const bad=q(s).options.map((_,i)=>i);assert(E.answer(s,bad,t0));E.next(s);
 while(!s.round.done){E.answer(s,key(q(s)),t0);E.next(s)}
 assert.deepEqual(E.missed(s),[id]);assert(E.retry(s));E.answer(s,key(q(s)),t0);E.next(s);
 assert.deepEqual(E.missed(s),[]);assert.deepEqual(s.completed,[]);
 const s2=E.fresh();E.start(s2,'build');const id2=q(s2).id;
 const trace=E.fresh();once(trace,id2,t0,false);s2.traces=trace.traces;
 E.answer(s2,key(q(s2)),t0);assert.deepEqual(E.missed(s2),[id2]);
});
test('Custom study pools and saved data filter duplicates and stale IDs',()=>{
 const s=E.fresh(),ids=[...E.cards.keys()];assert(!E.start(s,'review',0,['unknown']));
 assert(!E.start(s,'mix',0,[ids[0]]));assert(E.start(s,'mix',0,[ids[0],ids[40],ids[40]]));
 assert.equal(s.round.questions.length,1);s.saved=[ids[0],ids[0],ids[41],'lost'];
 s.completed=[0,1,1,12,31];s.traces.lost={miss:true,due:3,level:0};s.round.questions[0].correct=12;
 const b=restore(s);assert.deepEqual(b.saved,[ids[0],ids[41]]);assert.deepEqual(b.completed,[1,12]);
 assert.deepEqual(b.traces,{});assert.equal(b.round,null);
 for(const v of ['{','null','[]','{}'])assert.throws(()=>E.load(v));
});
