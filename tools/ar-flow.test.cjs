'use strict';
// Exercise the inline handlers against simple HTML sinks, without a browser.
const {test}=require('node:test'),assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path');
const read=f=>fs.readFileSync(path.resolve(__dirname,f),'utf8');
const scripts=[...read('../preview/AybRead.html').matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi)];
const course=scripts.find(m=>m[1].includes('id="course"'))[2];
const source=scripts.at(-1)[2];
test('The preview includes the tested engine and iOS course',()=>{
 assert.ok(source.trim().replace(/\r\n/g,'\n').startsWith(read('ar-core.js').trim().replace(/\r\n/g,'\n')));
 assert.deepEqual(JSON.parse(course),JSON.parse(read('../Sources/course.json')));
});
const create=new Function('document','window','localStorage','setTimeout','clearTimeout',source+
 '\nreturn {get s(){return s},get tray(){return tray},letters,words,E,bank,e,cardN,run(code){return eval(code)}}');
function app(store={}){
 const nodes={},listeners={addEventListener(){},removeEventListener(){}};
 function node(){
  return {...listeners,style:{},innerHTML:'',textContent:'',open:false,
   showModal(){this.open=true},close(){this.open=false},scrollIntoView(){},
   append(){},replaceChildren(){},remove(){},setAttribute(){}};
 }
 const getElementById=id=>nodes[id]??=node();
 getElementById('course').textContent=course;
 const storage={getItem(k){return store[k]},setItem(k,v){store[k]=v}};
 const ui=create({...listeners,getElementById,createElement:node},{...listeners,scrollTo(){},clearTimeout(){},clearInterval(){}},storage,()=>0,()=>{});
 ui.nodes=nodes;
 ui.html=()=>nodes.root.innerHTML;
 ui.q=()=>ui.s.round.questions[ui.s.round.index];
 ui.click=code=>{
  const body=nodes.modal.open?nodes.modal.innerHTML:[nodes.top,nodes.root,nodes.bottom].map(n=>n.innerHTML).join('');
  assert.ok(body.includes('onclick="'+code+'"'),'Missing control '+code);
  ui.run(code);
 };
 ui.correct=()=>{ui.click('answer('+ui.q().correct+')');ui.click('advance()')};
 return ui;
}

test('Day one requires the scene, restores failed result, then retries only the scene',()=>{
 const store={};let u=app(store);
 u.click('goDay(1)');u.click("startRound('lesson',1)");
 assert.equal(u.s.round.questions.length,5);
 for(let i=0;i<4;i++)u.correct();
 assert.equal(u.q().kind,'scene');
 const local=u.bank.days[0].local;
 assert.ok(u.html().includes(u.e(local.question)));
 assert.ok(!u.html().includes(u.e(local.why)));
 u.click('answer('+((u.q().correct+1)%3)+')');
 assert.ok(u.html().includes(u.e(local.why)));
 u.click('advance()');
 assert.deepEqual(u.s.completed,[]);
 u=app(store);u.click('retry()');
 assert.equal(u.s.round.questions.length,1);
 assert.equal(u.q().kind,'scene');u.correct();
 assert.deepEqual(u.s.completed,[1]);
 assert.match(u.html(),/Dersi tamamladın/);
 u.click('goDay(2)');assert.equal(u.s.round,null);
 assert.deepEqual(app(store).s.completed,[1]);
});

test('Locked feedback survives reload and leaving preserves a missed card for review',()=>{
 const store={};let u=app(store);
 u.click('goDay(1)');u.click("startRound('lesson',1)");
 const q=u.q(),wrong=(q.correct+1)%3;
 u.click('answer('+wrong+')');
 u=app(store);assert.equal(u.s.round.selected,wrong);
 assert.match(u.html(),/answer wrong/);
 u.run('answer('+q.correct+')');assert.equal(u.s.round.selected,wrong);
 u.click('leave()');u.click('dismiss()');assert.equal(u.s.round.index,0);
 u.click('leave()');u.click('finish()');u.click("navigate('review')");
 u.click("startRound('review')");assert.equal(u.q().id,q.id);
 u.correct();assert.equal(u.s.traces[q.id].miss,false);
 assert.deepEqual(u.s.completed,[]);
});

test('Guide and gloss persist, practice uses the requested guide and meaning',()=>{
 const store={};let u=app(store);
 u.click('settings()');u.click("setGuide('west')");u.click("setGloss('fr')");u.click('dismiss()');
 u=app(store);assert.match(u.nodes.top.innerHTML,/Batı · Français/);
 u.click("navigate('practice')");u.click("startRound('sound')");
 assert.equal(u.s.round.questions.length,10);
 assert.equal(u.q().options[u.q().correct],u.E.cards.get(u.q().id).west);
 u.click('leave()');u.click('finish()');u.click("workGuide('east')");
 u.click("startRound('mix')");assert.equal(u.s.round.questions.length,12);
 assert.equal(u.q().options[u.q().correct],u.E.cards.get(u.q().id).fr);
});

test('Dictionary renders all forms and words, filters, opens details and studies bookmarks',()=>{
 const store={};let u=app(store);
 u.click("navigate('lib')");
 assert.equal((u.html().match(/class="glyph"/g)||[]).length,u.letters.length);
 u.click('detail(0)');assert.match(u.nodes.modal.innerHTML,/Kelime içinde/);u.click('dismiss()');
 u.click('switchLibrary(1)');
 assert.equal((u.html().match(/class="item"/g)||[]).length,u.words.length);
 const c=u.words[0],i=u.cardN(c);
 u.run('searchWords('+JSON.stringify(c.face)+')');
 assert.ok(u.nodes.matches.innerHTML.includes(c.face));
 u.run('searchWords("zzzzz")');assert.match(u.nodes.matches.innerHTML,/sonuç yok/);
 u.click('switchLibrary(1)');u.click('detail('+i+')');
 for(const lang of ['tr','en','fr','ru'])assert.ok(u.nodes.modal.innerHTML.includes(u.e(c[lang])));
 u.click('dismiss()');u.click('toggleSave('+i+')');
 u=app(store);u.click("navigate('lib')");u.click('switchLibrary(2)');
 assert.deepEqual(u.s.saved,[c.id]);u.click("startRound('review',0,s.saved)");
 assert.equal(u.q().id,c.id);u.correct();u.click('finish()');
 u.click('toggleSave('+i+')');assert.deepEqual(app(store).s.saved,[]);
});

test('Builder never reuses a tile and restores the submitted order',()=>{
 const store={};let u=app(store);
 u.click("navigate('practice')");u.click("startRound('build')");
 u.click('moveTile(0)');u.run('moveTile(0)');assert.deepEqual(u.tray,[0]);
 u.click('removeTile(0)');assert.deepEqual(u.tray,[]);
 u.click('moveTile(1)');u.click('resetTray()');
 for(let j=0;j<8;j++){
  const q=u.q(),left=q.options.map((v,i)=>i);
  const indexes=u.E.cards.get(q.id).tiles.map(t=>left.splice(left.findIndex(i=>q.options[i]===t),1)[0]);
  for(const i of indexes)u.click('moveTile('+i+')');
  u.click('answerTile()');
  if(!j)u=app(store);
  assert.deepEqual(u.s.round.selected,indexes);
  assert.match(u.html(),/outcome stack snug yes/);u.click('advance()');
 }
 assert.match(u.html(),/8 \/ 8 doğru/);
});

test('Malformed storage is preserved until explicit reset',()=>{
 const key='aybread.practice.2',store={[key]:'{broken'},u=app(store);
 assert.match(u.nodes.alert.textContent,/oturumda/);
 u.click('settings()');u.click('resetPrompt()');assert.equal(store[key],'{broken');
 u.click('clearBook()');assert.deepEqual(JSON.parse(store[key]).completed,[]);
 assert.equal(u.nodes.alert.textContent,'');
});

test('Blocked writes allow in-memory study with a visible warning',()=>{
 const u=app(new Proxy({},{set(){throw Error('quota')}}));
 u.click('goDay(1)');u.click("startRound('lesson',1)");u.correct();
 assert.equal(u.s.round.index,1);assert.match(u.nodes.alert.textContent,/oturumda/);
});

test('All 30 lessons reach completion through visible actions',()=>{
 const u=app();
 for(let n=1;n<=30;n++){
  u.click('goDay('+n+')');u.click("startRound('lesson',"+n+")");
  for(const q of u.s.round.questions)u.correct();
  assert.equal(u.s.completed.length,n);
 }
 u.click('finish()');assert.match(u.html(),/30 gün tamamlandı/);
});
