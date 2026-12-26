/* Shared, revisioned shopping state. Account data never overwrites the guest cache. */
(function(root){
'use strict';
const kinds=['favorites','cart','points'];
const clone=v=>JSON.parse(JSON.stringify(v));
const canonical=v=>Array.isArray(v)?v.map(canonical):v&&typeof v==='object'?Object.fromEntries(Object.keys(v).sort().map(k=>[k,canonical(v[k])])):v;
const equal=(a,b)=>JSON.stringify(canonical(a))===JSON.stringify(canonical(b));
const empty=k=>k==='cart'?{cart:{},samples:{},slots:[null,null,null],choices:{},gift:null}:[];
function mapChanges(base,local,remote){
 const result=Object.assign(Object.create(null),remote);
 for(const k of new Set([...Object.keys(base||{}),...Object.keys(local||{})])){
  if(equal(base?.[k],local?.[k]))continue;
  if(Object.prototype.hasOwnProperty.call(local,k))result[k]=local[k];else delete result[k];
 }
 return result;
}
function rebase(kind,b,l,r){
 if(kind==='favorites'){
  const before=new Set(b),after=new Set(l),out=new Set(r);
  for(const id of before)if(!after.has(id))out.delete(id);
  for(const id of after)if(!before.has(id))out.add(id);
  if(out.size>500)throw Error('Слишком много избранных ароматов');
  return [...out];
 }
 if(kind==='cart'){
  return {cart:mapChanges(b.cart,l.cart,r.cart),samples:mapChanges(b.samples,l.samples,r.samples),
   slots:[0,1,2].map(i=>equal(b.slots[i],l.slots[i])?r.slots[i]:l.slots[i]),
   choices:mapChanges(b.choices,l.choices,r.choices),gift:equal(b.gift,l.gift)?r.gift:l.gift};
 }
 const index=a=>Object.fromEntries(a.map(p=>[p.id,p]));
 const merged=mapChanges(index(b),index(l),index(r));
 const order=equal(b.map(p=>p.id),l.map(p=>p.id))?r:l;
 const ids=[...new Set([...order.map(p=>p.id),...r.map(p=>p.id)])];
 const out=ids.filter(id=>merged[id]).map(id=>merged[id]);
 if(out.length>5)throw Error('В другом приложении добавлены ПВЗ. Освободите место перед повтором.');
 return out;
}
function initial(kind,local,remote){
 if(kind==='favorites')return [...new Set([...remote,...local])].slice(0,500);
 if(kind==='points'){
  const out=clone(remote);
  for(const p of local)if(out.length<5&&!out.some(x=>x.id===p.id||x.city===p.city&&x.address===p.address))out.push(p);
  return out;
 }
 const quantities=(a,b)=>{const out=Object.assign(Object.create(null),a);for(const [id,q] of Object.entries(b))out[id]=Math.max(out[id]||0,q);return out};
 return {cart:quantities(remote.cart,local.cart),samples:quantities(remote.samples,local.samples),
  slots:remote.slots.map((p,i)=>p||local.slots[i]),choices:{...local.choices,...remote.choices},gift:remote.gift||local.gift||null};
}
// The link is a one-use challenge, not a session or identity. Only read it
// from Telegram initData; the CRM validates the signed identity and same phone.
function linkCode(initData){
 try{return /^sync_([A-Za-z0-9_-]{43})$/.exec(new URLSearchParams(initData||'').get('start_param')||'')?.[1]||null}catch{return null}
}
function telegramURL(bot,code){
 if(!/^[A-Za-z0-9_]{5,32}$/.test(bot||'')||!(/^[A-Za-z0-9_-]{43}$/.test(code||'')))throw Error('Не удалось подготовить вход через Telegram');
 return 'https://t.me/'+bot+'?startapp=sync_'+code;
}
function create(options){
 let owner=null,active=false,applying=false,guest=null,base={},pending={},running=null,writing=false,timer=null,generation=0,linked=false,notice='',importUntil=0,view=null,viewChannel=null;
 const scope=()=>options.scope()||null;
 let offer=null,offerBusy=false,promptShown=false,dismissed=false;
 const incoming=/^[A-Za-z0-9_-]{43}$/.test(options.linkCode||'')?options.linkCode:null;
 const hasIncoming=()=>viewChannel==='tg'&&!dismissed&&!!incoming;
 function show(){
  if(!view)return;
  const isPwa=viewChannel==='pwa',needsConfirmation=hasIncoming(),usable=offer&&offer.until>Date.now();
  view.hidden=!options.available()||(!isPwa&&!linked&&!needsConfirmation);
  view.querySelector('[data-sync-status]').textContent=notice||(linked?'Покупки и избранное обновляются автоматически.':isPwa?(offerBusy?'Подготавливаем вход через Telegram…':'Уже пользуетесь магазином в Telegram? Продолжите, чтобы сохранить общий кабинет.'):'Подтвердите объединение ваших покупок, заказов, избранного и ПВЗ с кабинетом приложения.');
  const link=view.querySelector('[data-sync-link]');
  link.hidden=linked||(isPwa?!usable:!needsConfirmation);
  if(isPwa){if(usable)link.href=offer.url;else link.removeAttribute('href')}
  view.querySelector('[data-sync-unlink]').hidden=!linked;
  view.querySelector('[data-sync-refresh]').hidden=linked||!isPwa||!!usable||offerBusy;
  view.querySelector('[data-sync-later]').hidden=linked||isPwa||!needsConfirmation;
 }
 function apply(k,v){applying=true;try{options.apply(k,clone(v));}finally{applying=false}}
 function reset(){
  generation++;clearTimeout(timer);timer=null;
  if(active&&guest){for(const k of kinds)apply(k,guest[k]);options.clearAccount?.()}
  active=false;guest=null;base={};pending={};linked=false;importUntil=0;
  offer=null;offerBusy=false;notice='';
  show();
 }
 function check(){const now=scope();if(now!==owner){reset();owner=now}return now}
 function request(action,extra={}){return options.request(action,extra)}
 function schedule(){if(!active||timer)return;timer=setTimeout(()=>{timer=null;flush()},250)}
 function changed(k,value){
  if(!active||applying||!kinds.includes(k)||scope()!==owner)return;
  const v=clone(value===undefined?options.snapshot(k):value);
  if(equal(v,base[k]?.value)&&!pending[k])return;
  pending[k]=v;schedule();
 }
 async function flush(){
  if(writing||running||!active||!check()||!options.canRefresh())return;
  writing=true;const g=generation;
  try{
   for(const k of kinds){
    if(!pending[k])continue;
    let attempts=0;
    while(pending[k]&&attempts++<3){
     const wanted=clone(pending[k]),prior=base[k];
     const result=await request('customer_sync_write_v1',{resource:k,revision:prior.revision,value:wanted});
     if(g!==generation||scope()!==owner)return;
     const remote=clone(result.value??empty(k));
     if(!Number.isSafeInteger(result.revision))throw Error('Некорректный ответ синхронизации');
     if(result.conflict){
      pending[k]=rebase(k,prior.value,pending[k],remote);base[k]={revision:result.revision,value:remote};
      continue;
     }
     base[k]={revision:result.revision,value:remote};
     if(equal(pending[k],wanted)){delete pending[k];apply(k,remote)}
     else pending[k]=rebase(k,wanted,pending[k],remote);
    }
    if(pending[k])throw Error('Не удалось согласовать изменения. Повторите синхронизацию.');
   }
   notice='';show();
  }catch(e){if(g===generation){notice=e.message||'Синхронизация ожидает подключения';show()}}
  finally{writing=false;if(g!==generation&&active&&Object.keys(pending).length)schedule()}
 }
 function allowImport(){
  importUntil=Date.now()+600000;
  try{sessionStorage.setItem('perfume-sync-import:'+owner,String(importUntil))}catch{}
 }
 async function prepareOffer(g){
  if(viewChannel!=='pwa'||!options.canOfferLink?.()||offerBusy||offer?.until>Date.now())return;
  offerBusy=true;show();
  try{
   const r=await request('customer_sync_issue_v1');
   if(g!==generation||scope()!==owner)return;
   if(r.linked){linked=true;offer=null;notice='';return}
   const seconds=Math.min(600,Number(r.expiresIn)||600);
   if(seconds<=0)throw Error('Ссылка истекла. Повторите вход.');
   offer={url:telegramURL(options.botUsername,r.code),until:Date.now()+seconds*1000-5000};
   notice='';
  }catch(e){if(g===generation&&scope()===owner)notice=e.message||'Не удалось подготовить вход через Telegram'}
  finally{if(g===generation){offerBusy=false;show()}}
 }
 async function refresh(){
  if(!check()||!options.available()||!options.canRefresh())return;
  if(running)return running;
  if(writing)return;
  const g=generation;
  running=(async()=>{
   try{
    const st=await request('customer_sync_status_v1');
    if(g!==generation||scope()!==owner)return;
    if(!st.linked){
     if(active){reset();return}
     linked=false;
     if(hasIncoming()&&!promptShown){promptShown=true;options.onLinkReady?.()}
     await prepareOffer(g);
     if(g!==generation||scope()!==owner)return;
     show();if(!linked)return;
    }
    linked=true;offer=null;dismissed=true;
    const data=await request('customer_sync_read_v1');
    if(g!==generation||scope()!==owner||!data.linked||!options.canRefresh())return;
    if(!active){
     guest=Object.fromEntries(kinds.map(k=>[k,clone(options.snapshot(k))]));
     let approved=importUntil>Date.now();
     try{approved=approved||Number(sessionStorage.getItem('perfume-sync-import:'+owner))>Date.now();sessionStorage.removeItem('perfume-sync-import:'+owner)}catch{}
     active=true;
     for(const k of kinds){
      const row=data.state?.[k],value=clone(row?.value??empty(k));
      base[k]={revision:row?.revision??0,value};
      const next=approved?initial(k,guest[k],value):value;
      apply(k,next);
      if(!equal(next,value))pending[k]=next;
     }
     if(Object.keys(pending).length)schedule();
    }else{
     for(const k of kinds){
      if(pending[k])continue;
      const row=data.state?.[k],value=clone(row?.value??empty(k));
      if(!equal(base[k]?.value,value)){base[k]={revision:row?.revision??0,value};apply(k,value)}
      else base[k]={revision:row?.revision??0,value};
     }
    }
    notice='';show();if(Object.keys(pending).length)schedule();
   }catch(e){if(g===generation){notice=e.message||'Синхронизация временно недоступна';show()}}
  })().finally(()=>{running=null;if(active&&Object.keys(pending).length)schedule()});
  return running;
 }
 function mount(parent,channel){
  if(!parent)return;
  if(!view){
   viewChannel=channel;
   view=document.createElement('section');view.className='customer-sync-card';
   const label=document.createElement('strong');label.textContent='Единый личный кабинет';
   const st=document.createElement('p');st.dataset.syncStatus='';st.setAttribute('role','status');
   const button=(label,attr,fn)=>{const b=document.createElement('button');b.type='button';b.textContent=label;b.setAttribute('data-sync-'+attr,'');b.className=channel==='tg'?'pc-action':'pwa-secondary';b.onclick=async()=>{b.disabled=true;try{await fn()}catch(e){notice=e.message||'Не удалось выполнить действие';show()}finally{b.disabled=false}};return b};
   let link;
   if(channel==='tg'){
    link=button('Подтвердить','link',async()=>{
     if(!check()||!hasIncoming())throw Error('Откройте свежую ссылку из приложения');
     const g=generation;
     await request('customer_sync_accept_v1',{code:incoming});
     if(g!==generation||scope()!==owner)return;
     allowImport();dismissed=true;notice='';await refresh();options.onLinked?.();
    });
   }else{
    link=document.createElement('a');link.textContent='Продолжить в Telegram';link.dataset.syncLink='';link.className='pwa-secondary';link.target='_blank';link.rel='noopener noreferrer';
    link.addEventListener('click',e=>{
     if(!check()||linked||!offer||offer.until<=Date.now()){e.preventDefault();offer=null;refresh();show();return}
     allowImport();
    });
   }
   const update=button('Повторить подключение','refresh',refresh);
   const later=button('Не сейчас','later',async()=>{dismissed=true;notice='';show()});
   const unlink=button('Разъединить кабинеты','unlink',async()=>{
    if(!confirm('Разъединить кабинеты? Уже сохранённые данные останутся в приложении.'))return;
    if(!check())return;const g=generation;
    await request('customer_sync_unlink_v1');
    if(g!==generation||scope()!==owner)return;
    dismissed=true;reset();owner=scope();
   });
   view.append(label,st,link,update,later,unlink);
  }
  if(view.parentNode!==parent)parent.append(view);show();
 }
 if(typeof document!=='undefined'){
  document.addEventListener('visibilitychange',()=>{if(!document.hidden){refresh();flush()}});
  root.addEventListener?.('pageshow',refresh);
  setInterval(()=>{if(!document.hidden){refresh();flush()}},15000);
 }
 return {active:()=>active,refresh,changed,mount,reset,flush,applying:()=>applying};
}

/* Editable Russian phone mask: formatting marks must never trap Backspace.
   Keep the native caret/selection and support replacing or pasting the whole number. */
function bindPhoneField(field,{optional=false}={}){
 if(!field||field.dataset.phoneMaskV2)return;
 field.dataset.phoneMaskV2='1';
 const digits=v=>String(v||'').replace(/\D/g,'');
 function local(v){
  const raw=String(v||'').trim();let d=digits(raw);
  if(/^\+\s*7/.test(raw))d=d.slice(1);
  else if(d.length>=11&&/^[78]/.test(d)||/^[78]$/.test(d))d=d.slice(1);
  if(d.length===11&&/^[78]/.test(d))d=d.slice(1);
  return d.slice(0,10);
 }
 function format(d){return '+7'+(d?' ('+d.slice(0,3):'')+(d.length>=3?')':'')+(d.length>3?' '+d.slice(3,6):'')+(d.length>6?'-'+d.slice(6,8):'')+(d.length>8?'-'+d.slice(8,10):'')}
 let previous=field.value,before=null,trunkUsed=false;
 function remember(){previous=field.value;before=null}
 field.addEventListener('focus',()=>{remember();trunkUsed=false});
 field.addEventListener('beforeinput',e=>{before={value:field.value,start:field.selectionStart,end:field.selectionEnd,type:e.inputType}});
 field.addEventListener('input',e=>{
  if(e.isComposing)return;
  const raw=field.value,pos=field.selectionStart??raw.length,old=before?.value??previous,type=e.inputType||before?.type||'';
  const removedMark=type.startsWith('delete')&&digits(raw)===digits(old)&&raw.length<old.length&&(!before||before.start===before.end);
  let d=local(raw),remaining=digits(raw.slice(pos)).length;
  if(removedMark&&d.length){
   const index=Math.max(0,d.length-Math.min(d.length,remaining));
   if(type.includes('Backward')&&index>0)d=d.slice(0,index-1)+d.slice(index);
   else if(type.includes('Forward')&&index<d.length){d=d.slice(0,index)+d.slice(index+1);remaining=Math.max(0,remaining-1)}
  }else if(type==='insertText'&&!trunkUsed&&old==='+7'&&/^\+7[78]$/.test(raw)){
   d='';trunkUsed=true;
  }
  if(!d&&type.startsWith('delete'))trunkUsed=false;
  const formatted=optional&&!digits(raw)?'':format(d);
  if(field.value!==formatted){
   field.value=formatted;
   let cursor=formatted.length,n=0;
   while(cursor>2&&n<remaining){cursor--;if(/\d/.test(formatted[cursor]))n++}
   try{field.setSelectionRange(cursor,cursor)}catch{}
  }
  field.setCustomValidity('');remember();
 });
 field.addEventListener('blur',()=>{if(field.value)field.value=format(local(field.value));remember()});
}
root.bindPerfumePhoneField=bindPhoneField;

root.createPerfumeCustomerSync=create;
root.perfumeSyncLinkCode=linkCode;
if(typeof module!=='undefined'&&module.exports)module.exports={rebase,initial,empty,equal,create};
})(typeof window!=='undefined'?window:globalThis);
