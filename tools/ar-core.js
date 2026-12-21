'use strict';
// All persisted keys match the stable card IDs used by the Swift reader.
function aybEngine(bank,rand=Math.random){
 const cards=new Map(), lessons=new Map(), words=[], forms=[];
 const accents=['east','west'], languages=['tr','en','fr','ru'], intervals=[1,3,7,14,30];
 const modes=['lesson','review','sound','build','mix'];
 const unique=a=>[...new Set(a)];
 function shuffle(source){
  const a=source.slice();
  for(let i=a.length-1;i>0;i--){
   const j=Math.floor(rand()*(i+1)); [a[i],a[j]]=[a[j],a[i]];
  }
  return a;
 }
 function split(face){
  const a=Array.from(face),parts=[];
  for(let i=0;i<a.length;i++){
   if(i+1<a.length&&(a[i]+a[i+1]).toLowerCase()==='ու')parts.push(a[i]+a[++i]);
   else parts.push(a[i]);
  }
  return parts;
 }
 function register(c,n){
  const id=c.small?'form.'+c.small:'read.'+c.face;
  if(cards.has(id))throw Error('Duplicate card '+id);
  cards.set(id,{...c,id,day:n,tiles:split(c.face)});
  (c.small?forms:words).push(id);
  return id;
 }
 for(const c of bank.alphabet)register(c,bank.days.find(d=>d.forms.includes(c.small)).id);
 for(const d of bank.days){
  const ids=d.forms.map(f=>'form.'+f).concat(d.words.map(c=>register(c,d.id)));
  lessons.set(d.id,{ids,scene:d.scene,local:d.local});
 }
 const known=id=>cards.has(id);
 const sounds=words.filter(id=>cards.get(id).east!==cards.get(id).west);
 const buildable=words.filter(id=>{
  const c=cards.get(id);
  return !/\s/.test(c.face)&&c.tiles.length>=2&&c.tiles.length<=9;
 });
 const fresh=()=>({accent:'east',lang:'tr',traces:{},completed:[],saved:[],day:null,today:[],round:null});
 // Day numbers follow the local calendar, including 23- and 25-hour days.
 function day(ms=Date.now()){
  const d=new Date(ms);
  return Date.UTC(d.getFullYear(),d.getMonth(),d.getDate())/86400000;
 }
 const missed=s=>[...cards.keys()].filter(id=>s.traces[id]?.miss);
 function due(s,ms=Date.now()){
  const today=day(ms);
  return [...cards.keys()].filter(id=>{
   const t=s.traces[id];return t&&!t.miss&&t.due<=today;
  }).sort((a,b)=>s.traces[a].due-s.traces[b].due||(a<b?-1:a>b?1:0));
 }
 const daily=(s,ms=Date.now())=>s.day===day(ms)?s.today.length:0;
 function log(s,r,id,ok,today){
  if(s.day!==today){s.day=today;s.today=[]}
  if(!s.today.includes(id))s.today.push(id);
  const previous=s.traces[id],skill=r.mode==='build'?'build':r.mode==='sound'?r.accent:null;
  // A pronunciation or spelling drill cannot clear another skill's mistake
  // or advance an existing reading interval, even on its review date.
  if(skill&&previous){
   if(previous.miss&&(previous.skill!==skill||!ok))return;
   if(!previous.miss&&ok)return;
  }
  if(!ok){
   s.traces[id]={due:today,level:0,miss:true};
   if(skill)s.traces[id].skill=skill;
   return;
  }
  if(previous&&!previous.miss&&previous.due>today)return;
  const level=Math.min((previous?.level??0)+1,intervals.length);
  s.traces[id]={due:today+intervals[level-1],level,miss:false};
 }
 function question(r,id){
  if(id==='scene.'+r.n){
   const d=lessons.get(r.n);
   return {kind:'scene',id,options:d.local.options.slice(),correct:d.scene.answer};
  }
  const c=cards.get(id);
  if(r.mode==='build'){
   const options=shuffle(c.tiles);
   if(options.join('')===c.face){
    const i=options.findIndex(x=>x!==options[0]);
    if(i>0)[options[0],options[i]]=[options[i],options[0]];
   }
   return {kind:'build',id,options,correct:-1};
  }
  const sound=r.mode==='sound',value=x=>sound?x[r.accent]:x.small||x[r.lang];
  const target=value(c),list=new Set([target]);
  if(sound)list.add(c[r.accent==='east'?'west':'east']);
  const peers=lessons.get(c.day).ids.filter(k=>!!cards.get(k).small===!!c.small);
  for(const candidate of [...shuffle(peers),...shuffle(c.small?forms:words)]){
   list.add(value(cards.get(candidate)));if(list.size===3)break;
  }
  const options=shuffle([...list]);
  return {kind:sound?'sound':'card',id,options,correct:options.indexOf(target)};
 }
 function start(s,mode,n=0,ids=null){
  if(!modes.includes(mode)||s.round&&!s.round.done||ids!==null&&!Array.isArray(ids))return false;
  let pool;
  if(mode==='lesson'){
   if(!lessons.has(n))return false;
   pool=lessons.get(n).ids.concat('scene.'+n);
  }else if(mode==='review')pool=unique(ids??missed(s).concat(due(s))).filter(known).slice(0,12);
  else if(mode==='mix')pool=shuffle(unique(ids??words).filter(id=>known(id)&&!cards.get(id).small)).slice(0,12);
  else if(mode==='sound')pool=shuffle(sounds).slice(0,10);
  else pool=shuffle(buildable).slice(0,8);
  if(!pool.length)return false;
  const r={mode,n,questions:[],index:0,selected:null,misses:[],done:false,accent:s.accent,lang:s.lang};
  r.questions=pool.map(id=>question(r,id));s.round=r;
  return true;
 }
 const validChoice=(q,a)=>q.kind==='build'?
  Array.isArray(a)&&a.length===q.options.length&&new Set(a).size===a.length&&a.every(i=>Number.isInteger(i)&&i>=0&&i<a.length):
  Number.isInteger(a)&&a>=0&&a<q.options.length;
 const matches=(q,a)=>q.kind==='build'?a.map(i=>q.options[i]).join('')===cards.get(q.id).face:a===q.correct;
 function answer(s,a,ms=Date.now()){
  const r=s.round;if(!r||r.done||r.selected!==null)return false;
  const q=r.questions[r.index],today=day(ms);
  if(!q||!validChoice(q,a)||!Number.isInteger(today))return false;
  const ok=matches(q,a);
  r.selected=Array.isArray(a)?a.slice():a;
  if(!ok)r.misses.push(q);
  if(q.kind!=='scene')log(s,r,q.id,ok,today);
  return true;
 }
 function next(s){
  const r=s.round;if(!r||r.done||r.selected===null)return false;
  r.selected=null;
  if(r.index+1<r.questions.length){r.index++;return true}
  r.done=true;
  if(r.mode==='lesson'&&!r.misses.length&&!s.completed.includes(r.n)&&
    lessons.get(r.n).ids.every(id=>s.traces[id]?.miss===false))s.completed.push(r.n);
  return true;
 }
 function retry(s){
  const r=s.round;if(!r?.done||!r.misses.length)return false;
  r.questions=r.misses.map(q=>question(r,q.id));
  r.index=0;r.selected=null;r.misses=[];r.done=false;return true;
 }
 function validQuestion(q,r){
  if(!q||!Array.isArray(q.options)||!Number.isInteger(q.correct))return false;
  const a=q.options;
  if(q.kind==='scene'){
   const d=lessons.get(r.n);
   return r.mode==='lesson'&&d&&q.id==='scene.'+r.n&&q.correct===d.scene.answer&&
    a.length===3&&a.every((v,i)=>v===d.local.options[i]);
  }
  const c=cards.get(q.id);
  if(!c||r.mode==='lesson'&&c.day!==r.n||r.mode==='mix'&&c.small)return false;
  if(r.mode==='build')return q.kind==='build'&&buildable.includes(q.id)&&q.correct===-1&&
   a.length===c.tiles.length&&a.every(x=>typeof x==='string')&&
   JSON.stringify(a.slice().sort())===JSON.stringify(c.tiles.slice().sort());
  if(a.length!==3||new Set(a).size!==3||!a.every(v=>typeof v==='string'&&v.length>0))return false;
  if(r.mode==='sound')return q.kind==='sound'&&sounds.includes(q.id)&&a[q.correct]===c[r.accent]&&
   a.every(v=>v===c.east||v===c.west||words.some(id=>cards.get(id)[r.accent]===v));
  return q.kind==='card'&&a[q.correct]===(c.small||c[r.lang])&&
   a.every(v=>(c.small?forms:words).some(id=>(cards.get(id).small||cards.get(id)[r.lang])===v));
 }
 function restore(r){
  if(!r||!modes.includes(r.mode)||!languages.includes(r.lang)||!accents.includes(r.accent)
   ||!Number.isInteger(r.n)||r.mode==='lesson'&&!lessons.has(r.n)||typeof r.done!=='boolean'
   ||!Array.isArray(r.questions)||!r.questions.length||r.questions.length>(r.mode==='build'?8:r.mode==='sound'?10:12)
   ||!r.questions.every(q=>validQuestion(q,r))||!Number.isInteger(r.index)||r.index<0||r.index>=r.questions.length
   ||!Array.isArray(r.misses))return null;
  const keys=r.questions.map(q=>q.id);
  if(unique(keys).length!==keys.length||r.done&&(r.index!==keys.length-1||r.selected!==null)
   ||r.selected!==null&&!validChoice(r.questions[r.index],r.selected))return null;
  const errors=r.misses.map(q=>keys.indexOf(q?.id));
  if(errors.some((v,i)=>v<0||v>r.index||i>0&&errors[i-1]>=v))return null;
  if(!r.done&&errors.includes(r.index)!==(r.selected!==null&&!matches(r.questions[r.index],r.selected)))return null;
  r.misses=errors.map(i=>r.questions[i]);return r;
 }
 function load(json){
  const saved=JSON.parse(json);
  const record=x=>!!x&&typeof x==='object'&&!Array.isArray(x);
  if(!record(saved)||!record(saved.traces)||!Array.isArray(saved.completed))throw Error('Invalid AybRead progress');
  const s=fresh();
  if(accents.includes(saved.accent))s.accent=saved.accent;
  if(languages.includes(saved.lang))s.lang=saved.lang;
  if(Number.isSafeInteger(saved.day))s.day=saved.day;
  for(const key of ['today','saved'])if(Array.isArray(saved[key]))s[key]=unique(saved[key].filter(known));
  s.completed=unique(saved.completed.filter(n=>lessons.has(n)));
  for(const [id,t] of Object.entries(saved.traces)){
   if(!known(id)||!record(t)||!Number.isSafeInteger(t.due)||!Number.isInteger(t.level)||typeof t.miss!=='boolean'
    ||t.level<0||t.level>5||t.miss!==(t.level===0))continue;
   const item={due:t.due,level:t.level,miss:t.miss};
   if(t.miss&&['east','west','build'].includes(t.skill))item.skill=t.skill;
   s.traces[id]=item;
  }
  s.round=restore(saved.round);
  return s;
 }
 return {cards,fresh,load,day,missed,due,daily,start,answer,next,retry};
}
