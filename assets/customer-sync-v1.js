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
// A read-only synchronization request uses XHR rather than a keepalive fetch.
function syncRead(base,shop,action,extra={},bearer=''){
 return new Promise((resolve,reject)=>{
  const xhr=new XMLHttpRequest();
  xhr.open('POST',base+'/api',true);xhr.timeout=12000;
  xhr.setRequestHeader('Content-Type','application/json');
  if(bearer)xhr.setRequestHeader('Authorization','Bearer '+bearer);
  xhr.onload=()=>{
   let data;try{data=JSON.parse(xhr.responseText)}catch{}
   if(xhr.status<200||xhr.status>=300){reject(Object.assign(Error('Ошибка синхронизации HTTP '+xhr.status),{status:xhr.status}));return}
   if(!data||data.shop!==shop){reject(Error('Некорректный ответ синхронизации'));return}
   resolve(data);
  };
  xhr.onerror=()=>reject(Object.assign(Error('Нет связи с сервером'),{name:'NetworkError'}));
  xhr.ontimeout=()=>reject(Object.assign(Error('Сервер не ответил'),{name:'AbortError'}));
  xhr.onabort=xhr.ontimeout;
  xhr.send(JSON.stringify({shop,action,...extra}));
 });
}
root.perfumeSyncRead=syncRead;
function create(options){
 let owner=null,active=false,applying=false,guest=null,base={},pending={},running=null,writing=false,writeTask=null,timer=null,generation=0,linked=false,notice='',importUntil=0,view=null,viewChannel=null;
 const scope=()=>options.scope()||null;
 let lastError='';
 function show(){} // Background sync never asks the customer to configure it.
 function apply(k,v){applying=true;try{options.apply(k,clone(v));}finally{applying=false}}
 function reset(){
  generation++;clearTimeout(timer);timer=null;
  if(active&&guest){for(const k of kinds)apply(k,guest[k]);options.clearAccount?.()}
  active=false;guest=null;base={};pending={};linked=false;importUntil=0;
  notice='';lastError='';
  show();
 }
 function check(){const now=scope();if(now!==owner){reset();owner=now}return now}
 function request(action,extra={}){return options.request(action,extra)}
 // A mutation belongs to the authenticated account, never the guest cache.
 // Persist only unacknowledged changes, without any authentication credentials.
 const journalKey=()=>owner?'perfume-sync-outbox-v2:'+owner:null;
 function saveJournal(){
  const key=journalKey();if(!key)return;
  try{
   const entries=Object.fromEntries(kinds.filter(k=>pending[k]&&base[k]).map(k=>[k,{base:base[k].value,value:pending[k]}]));
   if(Object.keys(entries).length)localStorage.setItem(key,JSON.stringify(entries));
   else localStorage.removeItem(key);
  }catch{}
 }
 function readJournal(){
  try{return JSON.parse(localStorage.getItem(journalKey())||'{}')||{}}catch{return {}}
 }
 function schedule(delay=0){
  if(!active||timer)return;
  timer=setTimeout(()=>{timer=null;flush()},delay);
 }
 function changed(k,value){
  if(!active||applying||!kinds.includes(k)||scope()!==owner)return;
  const v=clone(value===undefined?options.snapshot(k):value);
  if(equal(v,base[k]?.value)&&!pending[k])return;
  pending[k]=v;saveJournal();schedule();
 }
 function flush(){
  if(writing)return writeTask;
  if(running||!active||!check()||!(options.canWrite||options.canRefresh)())return;
  writing=true;const g=generation;
  writeTask=(async()=>{try{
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
      pending[k]=rebase(k,prior.value,pending[k],remote);base[k]={revision:result.revision,value:remote};saveJournal();
      continue;
     }
     base[k]={revision:result.revision,value:remote};
     if(equal(pending[k],wanted)){delete pending[k];if(!equal(options.snapshot(k),remote))apply(k,remote)}
     else pending[k]=rebase(k,wanted,pending[k],remote);
     saveJournal();
    }
    if(pending[k])throw Error('Не удалось согласовать изменения. Повторите синхронизацию.');
   }
   notice='';show();
  }catch(e){if(g===generation){notice=e.message||'Синхронизация ожидает подключения';show()}}
  finally{writing=false;writeTask=null;if(active&&Object.keys(pending).length)schedule(g===generation?1500:0)}})();
  return writeTask;
 }
 function allowImport(){
  if(!check()||active)return;
  importUntil=Date.now()+600000;
  try{sessionStorage.setItem('perfume-sync-import:'+owner,String(importUntil))}catch{}
 }
 async function refresh(){
  if(!check()||!options.available()||!options.canRefresh())return;
  if(running)return running;
  if(writing){await writeTask;return refresh()}
  const g=generation;
  const before=active?null:Object.fromEntries(kinds.map(k=>[k,clone(options.snapshot(k))]));
  running=(async()=>{
   try{
    // One authenticated read is authoritative for both link and shopping state.
    let data;
    for(let attempt=0;attempt<2;attempt++){
     try{data=await request('customer_sync_read_v1');break}
     catch(e){
      if(attempt||g!==generation||scope()!==owner||(![502,503,504].includes(e?.status)&&!(e instanceof TypeError)&&!['NetworkError','AbortError'].includes(e?.name)))throw e;
      await new Promise(resolve=>setTimeout(resolve,900));
     }
    }
    if(g!==generation||scope()!==owner||!options.canRefresh())return false;
    if(!data||typeof data.linked!=='boolean'||!data.state||typeof data.state!=='object'||Array.isArray(data.state))throw Error('Некорректный ответ синхронизации');
    if(!data.linked&&!options.phoneAccount){if(active)reset();lastError='Кабинет Telegram ещё не связан с подтверждённым номером';return false}
    linked=data.linked;
    if(!active){
     guest=Object.fromEntries(kinds.map(k=>[k,clone(options.snapshot(k))]));
     let approved=importUntil>Date.now();
     try{approved=approved||Number(sessionStorage.getItem('perfume-sync-import:'+owner))>Date.now();sessionStorage.removeItem('perfume-sync-import:'+owner)}catch{}
     const journal=readJournal();
     active=true;
     for(const k of kinds){
      const row=data.state?.[k],value=clone(row?.value??empty(k));
      base[k]={revision:row?.revision??0,value};
      const mayImport=(approved&&k!=='points')||(options.phoneAccount&&k==='points'&&!row);
      let next=mayImport?initial(k,guest[k],value):value;
      if(!mayImport&&before&&!equal(before[k],guest[k]))next=rebase(k,before[k],guest[k],next);
      if(journal[k]?.base&&journal[k]?.value){try{next=rebase(k,journal[k].base,journal[k].value,next)}catch{}}
      apply(k,next);
      if(!equal(next,value))pending[k]=next;
     }
     saveJournal();if(Object.keys(pending).length)schedule();
    }else{
     for(const k of kinds){
      if(pending[k])continue;
      const row=data.state?.[k],value=clone(row?.value??empty(k));
      if(!equal(base[k]?.value,value)){base[k]={revision:row?.revision??0,value};apply(k,value)}
      else base[k]={revision:row?.revision??0,value};
     }
    }
    notice='';lastError='';show();if(Object.keys(pending).length)schedule();return true;
   }catch(e){if(g===generation){if([401,403,409].includes(e?.status)&&active)reset();lastError=e?.status===409?'Кабинеты не связаны (409)':e?.status===401||e?.status===403?'Не удалось подтвердить сессию ('+e.status+')':e?.status?'Сервер: HTTP '+e.status:'Нет ответа от сервера';notice=lastError;show()}return false}
  })().finally(()=>{running=null;if(active&&Object.keys(pending).length)schedule()});
  return running;
 }
 function mount(parent){if(parent){parent.replaceChildren();parent.hidden=true}}
 if(typeof document!=='undefined'){
  const foreground=()=>{refresh();flush()};
  document.addEventListener('visibilitychange',()=>{if(document.hidden){saveJournal();flush()}else foreground()});
  root.addEventListener?.('pagehide',()=>{saveJournal();flush()});
  root.addEventListener?.('pageshow',foreground);
  root.addEventListener?.('focus',foreground);
  try{root.Telegram?.WebApp?.onEvent?.('activated',foreground);root.Telegram?.WebApp?.onEvent?.('deactivated',()=>{saveJournal();flush()})}catch{}
  setInterval(()=>{if(!document.hidden)foreground()},5000);
 }
 return {active:()=>active,isLinked:()=>linked,authorizeImport:allowImport,refresh,changed,mount,reset,flush,applying:()=>applying,available:()=>!!(scope()&&options.available()),lastError:()=>lastError};
}

/* Normal Telegram sign-in using the same verified-phone account as iOS.
   The short-lived bearer is kept only in memory. The internal one-use
   challenge and signed Telegram identity are never displayed or exported. */
function createPhoneLogin(options){
 const TOKEN=/^[A-Za-z0-9_-]{43}$/;
 const phoneNumber=v=>{let n=String(v||'').replace(/\D/g,'');if(n.length===11&&n[0]==='8')n='7'+n.slice(1);return /^7\d{10}$/.test(n)?n:''};
 const validProfile=p=>!!(p&&String(p.firstName||'').trim()&&String(p.lastName||'').trim()&&/^\d{4}-\d{2}-\d{2}$/.test(p.birthDate||''));
 const profileFields=p=>({firstName:String(p.firstName||'').trim(),lastName:String(p.lastName||'').trim(),patronymic:String(p.patronymic||'').trim(),birthDate:p.birthDate});
 const dialog=document.createElement('dialog');dialog.id='pcPhoneLogin';dialog.setAttribute('aria-labelledby','pcPhoneLoginTitle');
 dialog.innerHTML='<h2 id="pcPhoneLoginTitle">Вход в личный кабинет</h2><p id="pcPhoneLoginIntro">Подтвердите номер телефона, чтобы войти и сохранить текущие покупки.</p><form id="pcPhoneLoginForm"><label class="checkout-field">Номер телефона<input id="pcLoginNumber" type="tel" inputmode="tel" autocomplete="tel" maxlength="18" required placeholder="+7 (999) 123-45-67"></label><label class="pc-phone-consent"><input id="pcLoginConsent" type="checkbox" required> Согласен на обработку данных и использование единого кабинета магазина на моих устройствах.</label><a id="pcLoginPolicy" target="_blank" rel="noopener noreferrer">Условия обработки данных</a><p class="pc-small">Для подтверждения номера используется бесплатный звонок через SMS.RU.</p><button id="pcLoginStart" class="pc-action" type="submit">Продолжить</button></form><section id="pcLoginCall" hidden><p>Позвоните с указанного телефона. После звонка вернитесь в магазин — вход продолжится автоматически.</p><a id="pcLoginDial" class="pc-action" target="_blank" rel="noopener"></a><details id="pcLoginHelp" hidden><summary style="cursor:pointer;font-size:13px">Не получается позвонить?</summary><a id="pcLoginBackup" class="pc-action secondary" target="_blank" rel="noopener" hidden></a></details></section><form id="pcLoginProfile" hidden><label class="checkout-field">Имя<input id="pcLoginFirst" autocomplete="given-name" maxlength="100" required></label><label class="checkout-field">Фамилия<input id="pcLoginLast" autocomplete="family-name" maxlength="100" required></label><label class="checkout-field">Отчество (необязательно)<input id="pcLoginMiddle" autocomplete="additional-name" maxlength="100"></label><label class="checkout-field">Дата рождения<input id="pcLoginBirth" type="text" inputmode="numeric" autocomplete="bday" maxlength="10" placeholder="ДД.ММ.ГГГГ" required></label><button class="pc-action" type="submit">Войти</button></form><p id="pcLoginStatus" role="status" class="pc-small"></p><button type="button" class="pc-action secondary" id="pcLoginRetry" hidden>Повторить</button><button type="button" id="pcLoginClose" aria-label="Закрыть" style="position:absolute;right:12px;top:10px;width:32px;height:32px;border:0;border-radius:50%;background:transparent;color:inherit;font-size:24px;line-height:1;cursor:pointer">×</button>';
 dialog.style.position='fixed';
 document.body.append(dialog);
 const $=id=>dialog.querySelector('#'+id);
 let recoveryTimer=null,recoveryAttempts=0,verifiedUntil=0,verifiedExpiryTimer=null;
 let epoch=0,busy=false,timer=null,challenge=null,expires=0,nextPoll=0,session=null,verified='',saved=null,legacy=null,retry=null,config=null;
 const status=msg=>{$('pcLoginStatus').textContent=msg||''};
 const show=name=>{for(const id of ['pcPhoneLoginForm','pcLoginCall','pcLoginProfile'])$(id).hidden=id!==name};
 function lock(v){busy=v;for(const b of dialog.querySelectorAll('button:not(#pcLoginClose)'))b.disabled=v}
 function clear(){resetSteps();epoch++;clearTimeout(verifiedExpiryTimer);verifiedExpiryTimer=null;verifiedUntil=0;clearTimeout(recoveryTimer);recoveryTimer=null;recoveryAttempts=0;clearTimeout(timer);timer=null;challenge=null;session=null;verified='';saved=null;legacy=null;retry=null;config=null;nextPoll=0;expires=0;lock(false);$('pcLoginRetry').hidden=true}
 function live(g){return g===epoch&&dialog.open}
 function transient(e){return e?.name==='TypeError'||e?.name==='AbortError'||e?.name==='NetworkError'||[408,429,502,503,504].includes(e?.status)||/load failed|failed to fetch|network error|network request failed/i.test(e?.message||'')}
 function fail(e,fn){status(transient(e)&&!e?.status?'Не удалось восстановить связь. '+(e?.loginStage?'Этап: '+e.loginStage+'. ':'')+'Повторите попытку.':e?.message||'Не удалось войти. Повторите попытку.');retry=fn||null;$('pcLoginRetry').hidden=!retry}
 function recover(e,fn,g){
  if(!live(g))return;
  if(!transient(e)||recoveryAttempts>=3){fail(e,fn);return}
  recoveryAttempts++;status('Телефон подтверждён. Восстанавливаем соединение…'+(e?.loginStage?' ('+e.loginStage+')':''));$('pcLoginRetry').hidden=true;
  clearTimeout(recoveryTimer);
  const resume=async()=>{if(!live(g))return;if(busy||document.hidden){recoveryTimer=setTimeout(resume,1500);return}lock(true);try{await fn();recoveryAttempts=0}catch(err){recover(err,fn,g)}finally{if(live(g))lock(false)}};
  recoveryTimer=setTimeout(resume,1500*Math.pow(2,recoveryAttempts-1));
 }
 // Telegram's embedded WebKit can lose a fetch across a phone call. Use
 // the standard XHR transport here, retaining the same authenticated API.
 async function phoneRequest(action,extra={},auth=false,legacyTelegram=false){
  if(auth&&!TOKEN.test(session||''))throw Error('Подтвердите телефон');
  return new Promise((resolve,reject)=>{
   const xhr=new XMLHttpRequest();
   xhr.open('POST',options.base+'/api',true);
   xhr.timeout=30000;
   xhr.setRequestHeader('Content-Type','application/json');
   if(auth)xhr.setRequestHeader('Authorization','Bearer '+session);
   xhr.onload=()=>{
    let data;try{data=JSON.parse(xhr.responseText)}catch{}
    if(xhr.status<200||xhr.status>=300){
     const fallback=xhr.status===429?'Слишком много попыток. Дождитесь окончания предыдущей проверки.':'Сервис авторизации временно недоступен (HTTP '+xhr.status+').';
     reject(Object.assign(Error(typeof data?.error==='string'?data.error:fallback),{status:xhr.status}));return;
    }
    if(!data||typeof data!=='object'||(data.shop!==options.shop&&!(legacyTelegram&&data.shop===undefined))){reject(Error('Некорректный ответ магазина'));return}
    resolve(data);
   };
   xhr.onerror=()=>reject(Object.assign(Error('Не удалось подключиться к серверу авторизации'),{name:'NetworkError'}));
   xhr.ontimeout=()=>reject(Object.assign(Error('Сервер авторизации не ответил вовремя'),{name:'AbortError'}));
   xhr.onabort=xhr.ontimeout;
   xhr.send(JSON.stringify({action,shop:options.shop,...extra}));
  });
 }
 // Send the signed Telegram proof using the same transport as the phone proof.
 function telegramRequest(action,extra={}){
  const init=options.telegramInit?.();
  if(typeof init!=='string'||!init)throw Error('Откройте магазин через Telegram');
  return phoneRequest(action,{...extra,init},false,true);
 }
 // Retain only successful steps for this verified, in-memory session.
 const loginSteps=Object.create(null);
 function resetSteps(){for(const key of Object.keys(loginSteps))delete loginSteps[key]}
 async function step(g,key,label,fn){
  if(!live(g))throw Error('Вход закрыт');
  if(Object.prototype.hasOwnProperty.call(loginSteps,key))return loginSteps[key];
  status(label+'…');
  try{
   const value=await fn();
   if(!live(g))throw Error('Вход закрыт');
   loginSteps[key]=value;return value;
  }catch(e){if(live(g))e.loginStage=label;throw e}
 }
 async function finish(g,p){
  if(!live(g))return;
  const complete=identity=>{clear();dialog.close();options.onLogin(identity)};
  const verifyLinked=async()=>{
   const own=await step(g,'ownLink','Проверяем связь кабинетов',()=>telegramRequest('customer_sync_status_v1'));
   const identity=await step(g,'ownIdentity','Открываем личный кабинет',()=>telegramRequest('identity'));
   if(own.linked!==true||identity?.active!==true||phoneNumber(identity.profile?.phone)!==verified)throw Error('Этот номер уже используется в другом кабинете. Обратитесь в магазин.');
   complete(identity);
  };
  if(loginSteps.accepted===true){
   const current=await step(g,'finalIdentity','Открываем личный кабинет',()=>telegramRequest('identity'));
   if(current?.active!==true||phoneNumber(current.profile?.phone)!==verified)throw Error('Не удалось проверить кабинет');
   complete(current);return;
  }
  const linkState=await step(g,'linkStatus','Проверяем связь кабинетов',()=>phoneRequest('customer_sync_status_v1',{},true));
  if(linkState.linked){await verifyLinked();return}
  if(!validProfile(saved)){
   const result=await step(g,'profile','Сохраняем профиль',()=>phoneRequest('pwa_profile_v1',{profile:profileFields(p)},true));
   if(phoneNumber(result.verifiedPhone)!==verified||!validProfile(result.profile))throw Error('Не удалось сохранить профиль');
   saved=result.profile;
  }
  const profile={...profileFields(saved),phone:verified};
  const identity=await step(g,'enabled','Подключаем кабинет Telegram',()=>telegramRequest('account_enable',{accept:true,version:config.policyVersion,profile}));
  if(identity?.active!==true||phoneNumber(identity.profile?.phone)!==verified)throw Error('Не удалось открыть кабинет Telegram');
  const issue=await step(g,'issue','Подготавливаем синхронизацию',()=>phoneRequest('customer_sync_issue_v1',{},true));
  if(issue.linked){delete loginSteps.linkStatus;await verifyLinked();return}
  if(!TOKEN.test(issue.code||''))throw Error('Не удалось подготовить синхронизацию');
  let result;
  loginSteps.acceptPending=true;
  try{result=await step(g,'accept','Синхронизируем кабинеты',()=>telegramRequest('customer_sync_accept_v1',{code:issue.code}))}
  catch(e){
   // A response can be lost after the server committed the link. Recheck
   // link ownership before issuing another code or attempting another accept.
   if(live(g)){delete loginSteps.linkStatus;delete loginSteps.issue;delete loginSteps.ownLink;delete loginSteps.ownIdentity}
   throw e;
  }
  if(result.linked!==true)throw Error('Не удалось завершить вход');
  loginSteps.accepted=true;delete loginSteps.acceptPending;
  const current=await step(g,'finalIdentity','Открываем личный кабинет',()=>telegramRequest('identity'));
  if(current?.active!==true||phoneNumber(current.profile?.phone)!==verified)throw Error('Не удалось проверить кабинет');
  complete(current);
 }
 function profileForm(){
  show('pcLoginProfile');$('pcLoginFirst').value=legacy?.firstName||'';$('pcLoginLast').value=legacy?.lastName||'';$('pcLoginMiddle').value=legacy?.patronymic||'';
  $('pcLoginBirth').value=/^\d{4}-\d{2}-\d{2}$/.test(legacy?.birthDate||'')?legacy.birthDate.split('-').reverse().join('.'):'';
  status('Телефон подтверждён. Заполните данные один раз.');
 }
 async function afterPhone(g){
  const result=await step(g,'phoneIdentity','Загружаем подтверждённый профиль',()=>phoneRequest('pwa_identity_v1',{},true));
  if(!live(g))return;
  if(phoneNumber(result.verifiedPhone)!==verified)throw Error('Подтверждён другой номер телефона');
  if(!validProfile(saved))saved=result.profile;
  if(validProfile(saved))await finish(g,saved);
  else if(validProfile(legacy)&&phoneNumber(legacy.phone)===verified)await finish(g,legacy);
  else profileForm();
 }
 function schedule(){clearTimeout(timer);if(challenge&&dialog.open)timer=setTimeout(poll,document.hidden?1500:Math.max(500,nextPoll-Date.now()))}
 async function poll(){
  if(!challenge||!dialog.open)return;
  if(busy||document.hidden){clearTimeout(timer);timer=setTimeout(poll,1500);return}
  if(Date.now()>=expires){challenge=null;show('pcPhoneLoginForm');status('Время проверки истекло. Запросите новый звонок.');return}
  if(Date.now()<nextPoll){schedule();return}
  const g=epoch;lock(true);nextPoll=Date.now()+6000;
  try{
   const result=await phoneRequest('pwa_call_status_v1',{challenge});
   if(!live(g))return;
   if(result.status==='verified'){
    if(!TOKEN.test(result.session_token||''))throw Error('Не удалось подтвердить номер');
    session=result.session_token;verifiedUntil=Date.now()+300000;clearTimeout(verifiedExpiryTimer);verifiedExpiryTimer=setTimeout(()=>{if(!dialog.open)clear()},300000);challenge=null;clearTimeout(timer);show('');status('Телефон подтверждён.');await afterPhone(g);
   }else if(result.status==='pending'){status('Ожидаем звонок.');schedule()}
   else if(result.status==='expired'){challenge=null;show('pcPhoneLoginForm');status('Время проверки истекло. Запросите новый звонок.')}
   else throw Error('Некорректный статус проверки');
  }catch(e){if(live(g)){if(session)recover(e,()=>afterPhone(g),g);else if([401,403].includes(e?.status)){challenge=null;show('pcPhoneLoginForm');status('Проверка истекла. Запросите новый звонок.')}else{status(transient(e)?'Восстанавливаем соединение…':e.message||'Не удалось проверить звонок');schedule()}}}
  finally{if(live(g))lock(false)}
 }
 $('pcPhoneLoginForm').onsubmit=async e=>{
  e.preventDefault();if(busy)return;
  verified=phoneNumber($('pcLoginNumber').value);
  if(!verified||!$('pcLoginConsent').checked){status('Введите полный номер и подтвердите согласие.');return}
  const g=epoch;lock(true);status('Получаем номер для звонка…');
  try{
   const result=await phoneRequest('pwa_call_start_v1',{phone:'+'+verified,accept:true,version:config.pwaPolicyVersion});
   if(!live(g))return;
   if(result.status!=='pending'||!TOKEN.test(result.challenge||'')||!/^\+[1-9]\d{6,14}$/.test(result.dial||'')||!Number.isInteger(result.expires_in)||result.expires_in<1||result.expires_in>300)throw Error('Не удалось получить номер для звонка');
   challenge=result.challenge;expires=Date.now()+result.expires_in*1000;nextPoll=Date.now()+5000;
   const a=$('pcLoginDial');a.href='tel:'+result.dial;a.textContent='Позвонить для подтверждения';
   const backup=$('pcLoginBackup');backup.hidden=!/^\+[1-9]\d{6,14}$/.test(result.backup_dial||'');
   $('pcLoginHelp').hidden=backup.hidden;$('pcLoginHelp').open=false;
   if(!backup.hidden){backup.href='tel:'+result.backup_dial;backup.textContent='Позвонить на запасной номер'}else backup.removeAttribute('href');
   show('pcLoginCall');status('Ожидаем звонок.');schedule();
  }catch(e){if(live(g)){e.loginStage='Получение номера для звонка';fail(e)}}
  finally{if(live(g))lock(false)}
 };
 $('pcLoginProfile').onsubmit=async e=>{
  e.preventDefault();if(busy||!session)return;
  const g=epoch,b=$('pcLoginBirth').value.split('.');
  const profile={firstName:$('pcLoginFirst').value.trim(),lastName:$('pcLoginLast').value.trim(),patronymic:$('pcLoginMiddle').value.trim(),birthDate:b.length===3?b.reverse().join('-'):''};
  if(!validProfile(profile)){status('Проверьте имя, фамилию и дату рождения.');return}
  lock(true);try{await finish(g,profile)}catch(e){if(live(g))recover(e,()=>finish(g,profile),g)}finally{if(live(g))lock(false)}
 };
 bindPhoneField($('pcLoginNumber'));
 $('pcLoginBirth').oninput=e=>{const d=e.target.value.replace(/\D/g,'').slice(0,8);e.target.value=[d.slice(0,2),d.slice(2,4),d.slice(4)].filter(Boolean).join('.')};
 const resumeCall=()=>{if(dialog.open&&challenge)poll()};
 window.addEventListener('focus',resumeCall);
 window.addEventListener('pageshow',resumeCall);
 try{root.Telegram?.WebApp?.onEvent?.('activated',resumeCall)}catch{}
 $('pcLoginRetry').onclick=async()=>{if(busy||!retry)return;const fn=retry,g=epoch;recoveryAttempts=0;lock(true);$('pcLoginRetry').hidden=true;try{await fn()}catch(e){if(live(g))fail(e,fn)}finally{if(live(g))lock(false)}};
 $('pcLoginClose').onclick=()=>dialog.close();
 dialog.addEventListener('close',()=>{if(dialog.open)return;if((session&&Date.now()<verifiedUntil)||(challenge&&Date.now()<expires)){epoch++;clearTimeout(timer);clearTimeout(recoveryTimer);timer=null;recoveryTimer=null;lock(false);return}clear()});
 document.addEventListener('visibilitychange',()=>{if(!document.hidden)resumeCall()});
 function open(info,profile){
  if(dialog.open)return;
  if(!info?.customerSyncV1||!info.pwaCallV1||!info.pwaAccountV1||!info.pwaPolicyVersion)throw Error('Вход по телефону временно недоступен');
  if(challenge&&Date.now()<expires){config=info;legacy=profile;show('pcLoginCall');status('Ожидаем звонок.');dialog.showModal();poll();return}
  if(session&&Date.now()<verifiedUntil){
   if(loginSteps.acceptPending&&!loginSteps.accepted){delete loginSteps.linkStatus;delete loginSteps.issue;delete loginSteps.accept;delete loginSteps.ownLink;delete loginSteps.ownIdentity}
   config=info;legacy=profile;recoveryAttempts=0;retry=null;$('pcLoginRetry').hidden=true;show('');status('Телефон подтверждён. Завершаем вход…');dialog.showModal();const g=++epoch;lock(true);
   void (async()=>{try{await afterPhone(g)}catch(e){if(live(g)){if(e?.status===401){clear();dialog.close();return}recover(e,()=>afterPhone(g),g)}}finally{if(live(g))lock(false)}})();return;
  }
  clear();config=info;legacy=profile;show('pcPhoneLoginForm');$('pcLoginNumber').value='+'+(phoneNumber(profile?.phone)||'7');$('pcLoginConsent').checked=false;
  $('pcLoginPolicy').href=info.policy;$('pcLoginDial').removeAttribute('href');$('pcLoginBackup').removeAttribute('href');status('');dialog.showModal();
 }
 return {open};
}
root.createPerfumePhoneLogin=createPhoneLogin;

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

if(typeof module!=='undefined'&&module.exports)module.exports={rebase,initial,empty,equal,create};
})(typeof window!=='undefined'?window:globalThis);
