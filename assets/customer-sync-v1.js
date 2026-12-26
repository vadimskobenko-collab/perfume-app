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
function create(options){
 let owner=null,active=false,applying=false,guest=null,base={},pending={},running=null,writing=false,timer=null,generation=0,linked=false,notice='',importUntil=0,view=null,viewChannel=null;
 const scope=()=>options.scope()||null;
 function show(){if(!view)return;view.hidden=!options.available();view.querySelector('[data-sync-status]').textContent=notice||(linked?'Telegram и приложение связаны':'Свяжите кабинеты для синхронизации покупок.');view.querySelector('[data-sync-link]').hidden=linked;view.querySelector('[data-sync-unlink]').hidden=!linked;view.querySelector('[data-sync-refresh]').hidden=linked;const code=view.querySelector('[data-sync-code]');code.hidden=linked||(viewChannel==='pwa'&&!code.value);view.querySelector('[data-sync-copy]').hidden=linked||viewChannel==='tg'||!code.value;}
 function apply(k,v){applying=true;try{options.apply(k,clone(v));}finally{applying=false}}
 function reset(){
  generation++;clearTimeout(timer);timer=null;
  if(active&&guest){for(const k of kinds)apply(k,guest[k]);options.clearAccount?.()}
  active=false;guest=null;base={};pending={};linked=false;importUntil=0;
  if(view){view.querySelector('[data-sync-code]').value='';view.querySelector('[data-sync-copy]').hidden=true}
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
 async function refresh(){
  if(!check()||!options.available()||!options.canRefresh())return;
  if(running)return running;
  if(writing)return;
  const g=generation;
  running=(async()=>{
   try{
    const st=await request('customer_sync_status_v1');
    if(g!==generation||scope()!==owner)return;
    if(!st.linked){if(active)reset();linked=false;notice='';show();return}
    linked=true;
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
   const label=document.createElement('strong');label.textContent='Синхронизация приложений';
   const st=document.createElement('p');st.dataset.syncStatus='';st.setAttribute('role','status');
   const code=document.createElement('input');code.type='text';code.autocomplete='off';code.spellcheck=false;code.dataset.syncCode='';code.placeholder=channel==='tg'?'Код из приложения':'Код для Telegram';code.readOnly=channel!=='tg';code.hidden=channel!=='tg';code.maxLength=43;
   const button=(label,attr,fn)=>{const b=document.createElement('button');b.type='button';b.textContent=label;b.setAttribute('data-sync-'+attr,'');b.className=channel==='tg'?'pc-action':'pwa-secondary';b.onclick=async()=>{b.disabled=true;try{await fn()}catch(e){notice=e.message||'Не удалось выполнить действие';show()}finally{b.disabled=false}};return b};
   const link=button(channel==='tg'?'Связать аккаунты':'Получить код для Telegram','link',async()=>{
    if(!check())throw Error('Сначала войдите в личный кабинет');
    if(channel==='tg'){
     if(!/^[A-Za-z0-9_-]{43}$/.test(code.value.trim()))throw Error('Вставьте код из приложения');
     if(!confirm('Связать аккаунты и объединить сохранённые на этом устройстве покупки, избранное и ПВЗ?'))return;
     await request('customer_sync_accept_v1',{code:code.value.trim()});allowImport();code.value='';await refresh();
    }else{
     if(!confirm('Создать одноразовый код и разрешить объединение данных этого устройства после привязки?'))return;
     const r=await request('customer_sync_issue_v1');allowImport();
     if(r.linked){await refresh();return}
     code.value=r.code;code.hidden=false;copy.hidden=false;notice='Скопируйте код в личный кабинет Telegram. Он действует 10 минут.';show();
    }
   });
   const copy=button('Скопировать код','copy',async()=>{try{await navigator.clipboard.writeText(code.value);notice='Код скопирован';show()}catch{code.focus();code.select();notice='Выделите и скопируйте код вручную';show()}});copy.hidden=true;
   const update=button('Проверить привязку','refresh',refresh);
   const unlink=button('Отключить синхронизацию','unlink',async()=>{if(!confirm('Отключить связь кабинетов? Уже сохранённые данные останутся в приложении.'))return;await request('customer_sync_unlink_v1');reset();owner=scope();});
   view.append(label,st,code,link,copy,update,unlink);
  }
  if(view.parentNode!==parent)parent.append(view);show();if(linked){view.querySelector('[data-sync-code]').hidden=true;view.querySelector('[data-sync-copy]').hidden=true}else if(channel==='tg')view.querySelector('[data-sync-code]').hidden=false;
 }
 if(typeof document!=='undefined'){
  document.addEventListener('visibilitychange',()=>{if(!document.hidden){refresh();flush()}});
  root.addEventListener?.('pageshow',refresh);
  setInterval(()=>{if(!document.hidden){refresh();flush()}},15000);
 }
 return {active:()=>active,refresh,changed,mount,reset,flush,applying:()=>applying};
}
root.createPerfumeCustomerSync=create;
if(typeof module!=='undefined'&&module.exports)module.exports={rebase,initial,empty,equal,create};
})(typeof window!=='undefined'?window:globalThis);
