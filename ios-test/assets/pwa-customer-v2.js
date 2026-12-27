/* Real iOS/PWA phone account. No demo profile or local order transport. */
window.createPerfumePwaCustomer=function(options){
 'use strict';
 const {shop,base,onFavorites,onProfile,onRepeat}=options;
 let syncedPoints=null;
 const $=id=>document.getElementById(id),dialog=$('pwaCustomerDialog');
 const key='perfume-pwa-pilot-v1:'+shop;
 let config=null,session=null,identity=null,challenge=null,expires=0,nextPoll=0,timer=0,busy=false,epoch=0,restoreTask=null,configTask=null,configAt=0,afterReady=null,historyBusy=false,historyFingerprint='';
 const standalone=()=>window.matchMedia('(display-mode: standalone)').matches||navigator.standalone===true;
 try{const t=sessionStorage.getItem(key)||localStorage.getItem(key);if(/^[A-Za-z0-9_-]{43}$/.test(t||''))session=t}catch{}
function birthMask(raw){
 const d=String(raw).replace(/\D/g,'').slice(0,8);
 return [d.slice(0,2),d.slice(2,4),d.slice(4)].filter(Boolean).join('.');
}
function phoneMask(raw){
 let d=String(raw).replace(/\D/g,'');
 const prefixed=/^\s*\+\s*7/.test(raw);
 if(prefixed){d=d.slice(1);if(d.length===11&&/^[78]/.test(d))d=d.slice(1);}
 else if(d.length===11&&/^[78]/.test(d))d=d.slice(1);
 else if(d==='7'||d==='8')d='';
 d=d.slice(0,11);
 // Keep one extra digit while typing a trunk prefix after the fixed +7.
 if(d.length===11&&/^[78]/.test(d))d=d.slice(1);
 d=d.slice(0,10);
 return '+7'+(d?' ('+d.slice(0,3):'')+(d.length>3?') '+d.slice(3,6):'')+(d.length>6?'-'+d.slice(6,8):'')+(d.length>8?'-'+d.slice(8):'');
}
function validBirth(digits){
 if(!/^\d{8}$/.test(digits))return false;
 const day=Number(digits.slice(0,2)),month=Number(digits.slice(2,4)),year=Number(digits.slice(4));
 if(year<1900||month<1||month>12||day<1||day>31)return false;
 const date=new Date(Date.UTC(year,month-1,day));
 return date.getUTCFullYear()===year&&date.getUTCMonth()===month-1&&date.getUTCDate()===day&&date<=new Date();
}
function applyInputMask(field,format,minCaret=0){
 const raw=field.value,pos=field.selectionStart??raw.length,atEnd=pos===raw.length;
 const remaining=raw.slice(pos).replace(/\D/g,'').length,formatted=format(raw);
 if(raw===formatted)return;
 field.value=formatted;
 let cursor=formatted.length;
 if(!atEnd&&remaining){let n=0;while(cursor>minCaret&&n<remaining){cursor--;if(/\d/.test(formatted[cursor]))n++;}}
 try{field.setSelectionRange(Math.max(minCaret,cursor),Math.max(minCaret,cursor))}catch{}
}
 const policyVersion='pwa-phone-v1-20261225';
 const policyURL=new URL('/policy/'+(shop==='minina'?'by_minina':'gagarin'),base).href;
 const publicMode=()=>config?.pwaPolicyVersion===policyVersion&&['pwaCallV1','pwaAccountV1','pwaCheckoutV1'].every(k=>config[k]===true);
 const pilotMode=()=>config?.pwaPilotPolicyVersion===policyVersion&&config.pwaLoginPilotV1===true;
 const enabled=()=>config?.shop===shop&&config.policy===policyURL&&config.pwaServerV1===true&&config.pwaStorageV1===true&&(publicMode()||pilotMode());
 const checkoutEnabled=()=>enabled()&&(publicMode()||(config.pwaPilotCheckoutV2===true&&config.pwaPilotAccountIdV1===true));
 const syncRoutes=new Set(['customer_sync_status_v1','customer_sync_issue_v1','customer_sync_unlink_v1','customer_sync_read_v1','customer_sync_write_v1']);
 const publicRoutes={pwa_pilot_start_v1:'pwa_call_start_v1',pwa_pilot_status_v1:'pwa_call_status_v1',pwa_pilot_identity_v1:'pwa_identity_v1',pwa_pilot_profile_v1:'pwa_profile_v1',pwa_pilot_logout_v1:'pwa_logout_v1',pwa_pilot_delete_v1:'pwa_delete_v1',pwa_pilot_order_v1:'pwa_order_v1',pwa_pilot_history_v1:'pwa_history_v1',pwa_pilot_cancel_v1:'pwa_cancel_v1'};
 const remember=$('pwaCustomerRemember');remember.checked=standalone();
 const consent=$('pwaCustomerAccept').closest('label');
 const policyLink=$('pwaCustomerPolicy');
 const notice=document.createElement('details');
 notice.id='pwaPrivacy';notice.className='pwa-sub';
 const summary=document.createElement('summary');summary.textContent='Как магазин использует данные';
 notice.append(summary);
 for(const line of [
  'Для входа в '+(shop==='minina'?'Perfume by MININA':'GAGARIN')+' ваш номер передаётся в SMS.RU. Звонок подтверждает, что номер принадлежит вам. Магазин сохраняет сведения о проверке, дату и версию согласия.',
  'В профиле хранятся телефон, имя, фамилия, отчество при наличии и дата рождения. В заказе сохраняются состав, сумма, статус, способ получения, контактный телефон, адрес ПВЗ и комментарий, если вы их указали.',
  'При входе с подтверждённым номером в Telegram этого магазина используется тот же кабинет. Отдельная привязка не нужна. Второй магазин всегда отделён. Согласие на вход не включает рекламную рассылку.',
  'Выйти или удалить кабинет можно в профиле. Удаление разрывает связь с заказами. Данные оформленных заказов остаются в учёте магазина.',
  'Версия от 25 декабря 2026 г.'
 ]){
  const p=document.createElement('p');p.textContent=line;notice.append(p);
 }
 policyLink.textContent='Контакты оператора и условия для Telegram';
 policyLink.hidden=true;notice.append(policyLink);
 consent.before(notice);
 const callKey=key+':call';
 function forgetCall(){
  challenge=null;expires=0;nextPoll=0;clearTimeout(timer);
  try{sessionStorage.removeItem(callKey)}catch{}
 }
 // Resume only the status check after a reload. Never restore dial links from storage.
 function resumeCall(){
  if(session||challenge||!enabled())return;
  try{
   const state=JSON.parse(sessionStorage.getItem(callKey));
   const now=Date.now();
   if(state?.version!==policyVersion||typeof state.challenge!=='string'||!/^[A-Za-z0-9_-]{43}$/.test(state.challenge)||
      !Number.isSafeInteger(state.expires)||state.expires<=now||state.expires>now+300000){forgetCall();return}
   challenge=state.challenge;expires=state.expires;nextPoll=0;
   $('pwaCustomerCallHelp').hidden=true;
   for(const name of ['Dial','Backup']){
    const el=$('pwaCustomer'+name);el.hidden=true;el.removeAttribute('href');el.textContent='';
   }
  }catch{forgetCall()}
 }
 const ready=()=>enabled()&&!!identity?.profile&&!!session;
 const status=msg=>{$('pwaCustomerStatus').textContent=msg||''};
 const show=id=>{for(const panel of ['Phone','Call','Profile','Account','History','Points'])$('pwaCustomer'+panel+'Panel').hidden='pwaCustomer'+panel+'Panel'!==id};
 function lock(value){busy=value;for(const id of ['Start','ProfileSave','Logout','Edit','Delete'])$('pwaCustomer'+id).disabled=value;}
 function clearSession(){
  syncedPoints=null;
  epoch++;session=null;identity=null;forgetCall();lock(false);
  $('pwaCustomerAccept').checked=false;notice.open=false;
  for(const name of ['First','Last','Middle','Birth'])$('pwaCustomer'+name).value='';
  $('pwaCustomerPhone').value='+7';
  for(const name of ['VerifiedPhone','AccountName','AccountPhone'])$('pwaCustomer'+name).textContent='';
  try{sessionStorage.removeItem(key);localStorage.removeItem(key)}catch{}
  $('pwaCustomerHistory').replaceChildren();$('pwaCustomerPointsList').replaceChildren();historyFingerprint='';
  onProfile?.(null);
 }
 async function request(action,extra={},auth=false){
  if(!enabled())throw Error('Вход по телефону пока недоступен');
  const headers={'Content-Type':'application/json'};
  if(auth){if(!session)throw Object.assign(Error('Войдите по телефону'),{status:401});headers.Authorization='Bearer '+session}
  const controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),15000);
  try{
   const response=await fetch(base+'/api',{method:'POST',headers,body:JSON.stringify({action:publicMode()?(publicRoutes[action]||action):action,shop,...extra}),keepalive:action==='customer_sync_write_v1',cache:'no-store',credentials:'omit',referrerPolicy:'no-referrer',signal:controller.signal});
   let data;try{data=await response.json()}catch{throw Error('CRM временно недоступна')}
   if(!response.ok){const error=Error(typeof data?.error==='string'?data.error:'Не удалось выполнить запрос');error.status=response.status;throw error}
   if(data?.shop!==shop)throw Error('Ответ другого магазина отклонён');
   return data;
  }catch(error){if(error?.name==='AbortError')throw Error('Сервер не ответил. Проверьте соединение и повторите.');throw error}
  finally{clearTimeout(timeout)}
 }
 function setIdentity(data){
  if(!/^\+7\d{10}$/.test(data?.verifiedPhone||''))throw Error('Не удалось подтвердить номер');
  if(data.profile!==null&&(!data.profile||typeof data.profile.firstName!=='string'||typeof data.profile.lastName!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(data.profile.birthDate||'')))throw Error('Некорректный профиль');
  identity=data;onProfile?.(identity);if(dialog.open&&!$('pwaCustomerAccountPanel').hidden&&!busy)drawAccount();
 }
 async function restore(){
  if(!enabled()||!session)return;
  if(restoreTask)return restoreTask;
  const g=epoch;
  restoreTask=(async()=>{
   let authFailures=0;
   for(let i=0;i<2;i++){
    try{const data=await request('pwa_pilot_identity_v1',{},true);if(g===epoch)setIdentity(data);return}
    catch(error){
     if(g!==epoch)return;
     if(error.status===401||error.status===403)authFailures++;
     if(i===1){if(authFailures===2)clearSession();else throw error;return}
     await new Promise(resolve=>setTimeout(resolve,900));
    }
   }
  })().finally(()=>{restoreTask=null});
  return restoreTask;
 }
 function configure(value){
  config=value;configAt=Date.now();
  policyLink.hidden=config?.policy!==policyURL;
  if(policyLink.hidden)policyLink.removeAttribute('href');else policyLink.href=policyURL;
  $('pwaCustomerStart').disabled=busy||!enabled();
  if(!enabled())return;
  resumeCall();
  if(dialog.open&&challenge){show('pwaCustomerCallPanel');schedule();return}
  if(enabled()){restore().catch(()=>{});if(dialog.open&&!busy){$('pwaCustomerStart').disabled=false;if(!challenge&&!identity)status('Введите номер телефона.');}}
 }
 async function ensureConfig(){
  if(config&&Date.now()-configAt<30000&&enabled())return;
  if(configTask)return configTask;
  configTask=(async()=>{
   const controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),15000);
   try{
    const r=await fetch(base+'/api',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({action:'config',shop}),cache:'no-store',credentials:'omit',referrerPolicy:'no-referrer',signal:controller.signal});
    if(!r.ok)throw Error('Не удалось подключиться к магазину.');
    configure(await r.json());
   }finally{clearTimeout(timeout)}
  })().finally(()=>{configTask=null});
  return configTask;
 }
 function drawProfile(){
  $('pwaCustomerVerifiedPhone').textContent=phoneMask(identity?.verifiedPhone||'');
  const p=identity?.profile||{};
  $('pwaCustomerFirst').value=p.firstName||'';$('pwaCustomerLast').value=p.lastName||'';$('pwaCustomerMiddle').value=p.patronymic||'';
  $('pwaCustomerBirth').value=p.birthDate?p.birthDate.split('-').reverse().join('.'):'';
  $('pwaCustomerProfileBack').hidden=!identity?.profile;
  show('pwaCustomerProfilePanel');
 }
 const push=window.createPerfumePush?.({shop,ready,standalone,getAuth:()=>session});
 function drawAccount(){
  const p=identity?.profile||{};
  $('pwaCustomerAccountName').textContent=[p.firstName,p.lastName].filter(Boolean).join(' ')||'Личный кабинет';
  $('pwaCustomerAvatar').textContent=(p.firstName||'П').slice(0,1).toLocaleUpperCase('ru');
  $('pwaCustomerAccountPhone').textContent=phoneMask(identity?.verifiedPhone||'');
  show('pwaCustomerAccountPanel');push?.refresh();options.onAccount?.();
 }
 function finishReady(){
  if(!ready())return;
  const callback=afterReady;afterReady=null;
  if(callback){dialog.close();callback();return}
  drawAccount();
 }
 async function open(callback=null){
  afterReady=typeof callback==='function'?callback:null;
  if(!dialog.open)dialog.showModal();
  status('');
  if(!enabled()){show('pwaCustomerPhonePanel');$('pwaCustomerStart').disabled=true;status('Подключаемся к магазину…');}
  try{await ensureConfig()}catch{status('Не удалось подключиться к магазину. Проверьте соединение и откройте профиль снова.');return}
  if(!dialog.open)return;
  if(!enabled()){show('pwaCustomerPhonePanel');$('pwaCustomerStart').disabled=true;status('Вход пока недоступен.');return}
  $('pwaCustomerStart').disabled=busy;
  try{await restore()}catch{if(ready()&&dialog.open)finishReady();else status('Не удалось проверить сохранённый вход. Повторите при восстановлении связи.');return}
  if(!dialog.open)return;
  if(ready()){finishReady();return}
  if(identity&&session){drawProfile();return}
  if(challenge&&Date.now()<expires){
   show('pwaCustomerCallPanel');
   if($('pwaCustomerDial').hidden)poll();else schedule();
   return;
  }
  if(challenge)forgetCall();
  show('pwaCustomerPhonePanel');
 }
 function schedule(){
  clearTimeout(timer);
  if(!challenge||!dialog.open)return;
  timer=setTimeout(()=>poll(),6000);
 }
 async function start(){
  if(busy||!enabled())return;
  const phone='+'+$('pwaCustomerPhone').value.replace(/\D/g,'');
  if(!$('pwaCustomerAccept').checked){status('Подтвердите согласие на обработку данных.');return}
  if(!/^\+7\d{10}$/.test(phone)){status('Введите номер телефона +7 и 10 цифр.');return}
  const g=++epoch;
  forgetCall();lock(true);status('Получаем номер для звонка…');
  try{
   const result=await request('pwa_pilot_start_v1',{phone,accept:true,version:policyVersion});
   if(g!==epoch)return;
   if(result.status!=='pending'||!/^[A-Za-z0-9_-]{43}$/.test(result.challenge||'')||!/^\+[1-9]\d{6,14}$/.test(result.dial||'')||!Number.isInteger(result.expires_in)||result.expires_in<1||result.expires_in>300)throw Error('Не удалось получить номер для звонка');
   challenge=result.challenge;expires=Date.now()+result.expires_in*1000;nextPoll=Date.now()+5000;
   try{sessionStorage.setItem(callKey,JSON.stringify({challenge,expires,version:policyVersion}))}catch{}
   const link=$('pwaCustomerDial');link.hidden=false;link.href='tel:'+result.dial;link.textContent='Позвонить для подтверждения';
   const backup=$('pwaCustomerBackup');backup.hidden=!/^\+[1-9]\d{6,14}$/.test(result.backup_dial||'');
   $('pwaCustomerCallHelp').hidden=backup.hidden;$('pwaCustomerCallHelp').open=false;
   if(!backup.hidden){backup.href='tel:'+result.backup_dial;backup.textContent='Позвонить на запасной номер'}else backup.removeAttribute('href');
   show('pwaCustomerCallPanel');status('Позвоните с указанного телефона. После звонка вернитесь в приложение.');schedule();
  }catch(error){if(g===epoch)status(error.message||'Не удалось начать проверку')}
  finally{if(g===epoch)lock(false)}
 }
 async function poll(){
  if(!challenge||!dialog.open)return;
  if(busy||document.hidden){schedule();return}
  if(Date.now()>=expires){forgetCall();show('pwaCustomerPhonePanel');status('Время проверки истекло. Запросите новый звонок.');return}
  if(Date.now()<nextPoll){schedule();return}
  const g=epoch;lock(true);nextPoll=Date.now()+5000;status('Проверяем звонок…');
  try{
   const data=await request('pwa_pilot_status_v1',{challenge});
   if(g!==epoch)return;
   if(data.status==='verified'){
    if(!/^[A-Za-z0-9_-]{43}$/.test(data.session_token||''))throw Error('Не удалось получить защищённую сессию');
    session=data.session_token;forgetCall();
    try{sessionStorage.setItem(key,session);if(remember.checked)localStorage.setItem(key,session);else localStorage.removeItem(key)}catch{}
    const result=await request('pwa_pilot_identity_v1',{},true);
    if(g!==epoch)return;
    setIdentity(result);if(ready())options.onVerified?.();status('Телефон подтверждён.');
    if(dialog.open){if(ready())finishReady();else drawProfile()}
   }else if(data.status==='expired'){forgetCall();show('pwaCustomerPhonePanel');status('Время проверки истекло. Начните заново.')}
   else if(data.status==='pending'){status('Ожидаем звонок.');schedule()}
   else throw Error('Некорректный статус проверки');
  }catch(error){if(g===epoch){
   if(error.status===401||error.status===403){forgetCall();show('pwaCustomerPhonePanel');status('Проверка недоступна. Начните заново.');return}
   status(error.message||'Не удалось проверить звонок');if(challenge)schedule();else if(session){await restore();if(identity&&dialog.open){if(ready())finishReady();else drawProfile()}}}}
  finally{if(g===epoch)lock(false)}
 }
 async function saveProfile(){
  if(busy||!session)return;
  const digits=$('pwaCustomerBirth').value.replace(/\D/g,'');
  if(!validBirth(digits)){status('Введите корректную дату рождения в формате ДД.ММ.ГГГГ.');return}
  const birthDate=digits.slice(4)+'-'+digits.slice(2,4)+'-'+digits.slice(0,2);
  const profile={firstName:$('pwaCustomerFirst').value.trim(),lastName:$('pwaCustomerLast').value.trim(),patronymic:$('pwaCustomerMiddle').value.trim(),birthDate};
  if(!profile.firstName||!profile.lastName){status('Укажите имя и фамилию.');return}
  const g=epoch;lock(true);status('Сохраняем профиль…');
  try{const result=await request('pwa_pilot_profile_v1',{profile},true);if(g!==epoch)return;setIdentity(result);if(ready())options.onVerified?.();status('Профиль сохранён.');if(dialog.open)finishReady()}
  catch(error){if(error.status===401){clearSession();show('pwaCustomerPhonePanel')}status(error.message)}
  finally{lock(false)}
 }
 async function logout(remove=false){
  if(busy||!session)return;
  if(remove&&!window.confirm('Удалить ваш личный кабинет этого магазина?'))return;
  const pk=pointKey(),ok=orderKey();
  lock(true);
  try{await request(remove?'pwa_pilot_delete_v1':'pwa_pilot_logout_v1',remove?{confirm:true}:{},true);if(remove){try{if(pk)localStorage.removeItem(pk);if(ok)localStorage.removeItem(ok)}catch{}}clearSession();show('pwaCustomerPhonePanel');status(remove?'Личный кабинет удалён.':'Вы вышли из аккаунта.')}
  catch(error){if(error.status===401){clearSession();show('pwaCustomerPhonePanel')}status(error.message)}
  finally{lock(false)}
 }

 const states={new:'Новый',confirmed:'Подтверждён',assembling:'Собирается',ready:'Готов к выдаче',sent:'Отправлен',done:'Выполнен',cancelled:'Отменён'};
 const node=(tag,value,cls)=>{const el=document.createElement(tag);if(value!=null)el.textContent=String(value);if(cls)el.className=cls;return el};
 function actionButton(label,fn,cls='pwa-secondary'){const b=node('button',label,cls);b.type='button';b.onclick=fn;return b;}
 function accountKey(suffix){
  const id=identity?.accountId;
  return typeof id==='string'&&/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(id)?key+':'+id+':'+suffix:null;
 }
 const pointKey=()=>accountKey('points'),orderKey=()=>accountKey('pending');
 function points(){
  if(syncedPoints!==null)return JSON.parse(JSON.stringify(syncedPoints));
  const k=pointKey();if(!k)return [];
  try{
   const a=JSON.parse(localStorage.getItem(k)||'[]');
   return Array.isArray(a)?a.filter(p=>p&&typeof p.id==='string'&&typeof p.city==='string'&&typeof p.address==='string'&&p.city.length<=100&&p.address.length<=250).slice(0,5):[];
  }catch{return []}
 }
 function writePoints(a){
  const k=pointKey();if(!ready()||!k)return false;
  if(syncedPoints!==null){syncedPoints=JSON.parse(JSON.stringify(a));options.onSyncChange?.('points',syncedPoints);return true}
  try{localStorage.setItem(k,JSON.stringify(a));return true}catch{return false}
 }
 function savePoint(city,address,id=null){
  city=String(city||'').trim();address=String(address||'').trim();
  if(!city||!address||city.length>100||address.length>250)return false;
  let a=points();const old=a.find(x=>x.id===id)||a.find(x=>x.city===city&&x.address===address);
  if(!old&&a.length>=5)return false;
  const p={id:old?.id||crypto.randomUUID(),city,address,phone:old?.phone||''};
  a=old?a.map(x=>x.id===old.id?p:x):[p,...a];return writePoints(a);
 }
 function drawPoints(){
  status('');show('pwaCustomerPointsPanel');
  const list=$('pwaCustomerPointsList'),form=$('pwaCustomerPointForm'),add=$('pwaCustomerPointAdd');
  list.replaceChildren();form.hidden=true;add.hidden=false;
  let editing=null;
  const data=points();
  if(!pointKey()){list.append(node('p','Сохранение ПВЗ пока недоступно.','pwa-sub'));add.hidden=true;return}
  function edit(p=null){
   editing=p?.id||null;$('pwaCustomerPointCity').value=p?.city||'';$('pwaCustomerPointAddress').value=p?.address||'';
   form.hidden=false;add.hidden=true;status('');$('pwaCustomerPointCity').focus();
  }
  add.onclick=()=>{if(data.length>=5){status('Можно сохранить до пяти пунктов выдачи.');return}edit()};
  $('pwaCustomerPointCancel').onclick=()=>{form.hidden=true;add.hidden=false;status('')};
  form.onsubmit=e=>{e.preventDefault();if(!savePoint($('pwaCustomerPointCity').value,$('pwaCustomerPointAddress').value,editing)){status('Не удалось сохранить ПВЗ. Проверьте адрес и доступ к памяти устройства.');return}drawPoints();status('ПВЗ сохранён.');};
  if(!data.length)list.append(node('p','Пока нет сохранённых пунктов выдачи.','pwa-sub'));
  data.forEach((p,i)=>{
   const card=node('article',null,'pwa-order-card');
   card.append(node('strong',p.city+(i===0?' · Основной':'')),node('p',p.address));
   if(i>0)card.append(actionButton('Сделать основным',()=>{if(writePoints([p,...data.filter(x=>x.id!==p.id)]))drawPoints();else status('Не удалось сохранить ПВЗ.')}));
   card.append(actionButton('Изменить',()=>edit(p)),actionButton('Удалить',()=>{if(window.confirm('Удалить сохранённый ПВЗ?')){if(writePoints(data.filter(x=>x.id!==p.id)))drawPoints();else status('Не удалось удалить ПВЗ.')}}));
   list.append(card);
  });
 }
 function drawHistory(){
  status('');show('pwaCustomerHistoryPanel');historyFingerprint='';refreshHistory(true);
 }
 async function refreshHistory(force=false){
  if(!ready()||!dialog.open||$('pwaCustomerHistoryPanel').hidden||historyBusy)return;
  const list=$('pwaCustomerHistory'),g=epoch;
  if(!checkoutEnabled()){list.replaceChildren(node('p','История заказов станет доступна после подключения CRM.','pwa-sub'));return}
  if(!force&&list.querySelector('form:not([hidden])'))return;
  historyBusy=true;if(force&&!list.children.length)list.replaceChildren(node('p','Загружаем заказы…','pwa-sub'));
  try{
   const result=await request('pwa_pilot_history_v1',{},true);
   if(g!==epoch||!ready()||$('pwaCustomerHistoryPanel').hidden)return;
   if(!Array.isArray(result.orders))throw Error('История временно недоступна');
   const fingerprint=JSON.stringify(result.orders);
   if(!force&&fingerprint===historyFingerprint)return;
   historyFingerprint=fingerprint;list.replaceChildren();
   if(!result.orders.length)list.append(node('p','У вас пока нет заказов.','pwa-sub'),actionButton('Перейти в каталог',()=>{dialog.close()}));
   for(const order of result.orders){
    const card=node('article',null,'pwa-order-card'),badge=node('span',states[order.state]||'Статус уточняется','pilot-order-status');
    badge.dataset.state=order.state||'';
    const head=node('div',null,'pilot-order-head');head.append(node('strong','Заказ № '+order.orderNo),badge);card.append(head);
    if(Number.isFinite(order.at))card.append(node('p',new Date(order.at).toLocaleString('ru-RU')+' · '+(order.method==='ozon'?'Доставка в ПВЗ Ozon':'Самовывоз'),'pwa-sub'));
    card.append(node('p',order.detail||''),node('strong',Number(order.amount).toLocaleString('ru-RU')+' ₽'));
    if(order.state==='cancelled'&&order.cancelReason)card.append(node('p','Причина отмены: '+order.cancelReason,'pwa-sub'));
    if(onRepeat&&Array.isArray(order.items))card.append(actionButton('Повторить заказ',()=>{dialog.close();onRepeat(order)}));
    if(['new','confirmed','assembling'].includes(order.state)){
     const form=node('form',null,'pilot-cancel-form');form.hidden=true;
     const label=node('label','Причина отмены'),reason=document.createElement('textarea');reason.required=true;reason.maxLength=250;reason.rows=3;reason.placeholder='Укажите причину';label.append(reason);
     const submit=node('button','Подтвердить отмену','pwa-primary');submit.type='submit';
     form.append(label,submit,actionButton('Оставить заказ',()=>{form.hidden=true;reason.value=''}));
     form.onsubmit=async e=>{
      e.preventDefault();if(busy||!reason.value.trim())return;
      lock(true);submit.disabled=true;
      try{await request('pwa_pilot_cancel_v1',{id:order.id,reason:reason.value.trim()},true);status('Заказ отменён.');await refreshHistory(true)}
      catch(error){status(error.message||'Не удалось отменить заказ.');if(error.status===409){form.hidden=true;await refreshHistory(true)}if(error.status===401){clearSession();show('pwaCustomerPhonePanel')}}
      finally{lock(false);submit.disabled=false}
     };
     card.append(actionButton('Отменить заказ',()=>{form.hidden=false;reason.focus()},'pwa-delete'),form);
    }
    list.append(card);
   }
   if(result.truncated===true)list.append(node('p','Показаны последние 100 заказов.','pwa-sub'));
  }catch(error){
   if(g!==epoch)return;
   if(error.status===401){clearSession();show('pwaCustomerPhonePanel');status('Срок входа истёк. Подтвердите телефон.')}
   else{historyFingerprint='';list.replaceChildren(node('p',error.message||'Не удалось загрузить заказы. Повторим автоматически.','pwa-sub'),actionButton('Повторить',()=>refreshHistory(true)))}
  }finally{historyBusy=false}
 }
 async function submitOrder(data){
  if(!checkoutEnabled())throw Error('Оформление заказов пока недоступно.');
  if(!ready())throw Object.assign(Error('Войдите и заполните профиль'),{status:401});
  const signature=JSON.stringify(data),hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(signature)))).map(x=>x.toString(16).padStart(2,'0')).join('');
  const k=orderKey()||key+':pending';
  let pending={};try{pending=JSON.parse(localStorage.getItem(k)||'{}')||{}}catch{}
  const prev=pending[hash],id=typeof prev==='string'&&/^[0-9a-f-]{36}$/i.test(prev)?prev:crypto.randomUUID();
  pending[hash]=id;try{localStorage.setItem(k,JSON.stringify(Object.fromEntries(Object.entries(pending).slice(-12))))}catch{}
  const result=await request('pwa_pilot_order_v1',{...data,id},true);
  if(result.id!==id||typeof result.orderNo!=='string'||!/^\d{6,}$/.test(result.orderNo))throw Error('Заказ не подтверждён. Проверьте историю или повторите отправку.');
  delete pending[hash];try{localStorage.setItem(k,JSON.stringify(pending))}catch{}
  return result.orderNo;
 }
 async function openHistory(){await open();if(dialog.open&&ready())drawHistory();}

 $('pwaCustomerClose').onclick=()=>dialog.close();
 $('pwaCustomerStart').onclick=start;
 $('pwaCustomerProfileForm').onsubmit=e=>{e.preventDefault();saveProfile()};
 $('pwaCustomerEdit').onclick=drawProfile;
 $('pwaCustomerOrders').onclick=drawHistory;$('pwaCustomerPoints').onclick=drawPoints;
 $('pwaCustomerHistoryBack').onclick=$('pwaCustomerPointsBack').onclick=()=>{status('');drawAccount()};
 $('pwaCustomerFavorites').onclick=()=>{dialog.close();onFavorites?.()};
 $('pwaCustomerProfileBack').onclick=()=>{if(ready()){status('');drawAccount();}};
 $('pwaCustomerLogout').onclick=()=>logout(false);$('pwaCustomerDelete').onclick=()=>logout(true);

 $('pwaCustomerBirth').oninput=e=>applyInputMask(e.target,birthMask);
 const phoneField=$('pwaCustomerPhone');
 phoneField.value=phoneMask(phoneField.value);
 window.bindPerfumePhoneField?.(phoneField);
 dialog.addEventListener('close',()=>{clearTimeout(timer);afterReady=null;});
 const resumeForeground=()=>{if(!document.hidden&&dialog.open){if(challenge)poll();else{refreshHistory();if(session&&!busy)restore().then(()=>{if(dialog.open&&ready()&&!$('pwaCustomerCallPanel').hidden)finishReady()}).catch(()=>{})}}};
 document.addEventListener('visibilitychange',resumeForeground);
 window.addEventListener('focus',resumeForeground);window.addEventListener('pageshow',resumeForeground);
 setInterval(()=>{if(!document.hidden)refreshHistory()},30000);
 const syncScope=()=>ready()&&config?.customerSyncV1===true&&publicMode()&&identity?.accountId?'pwa:'+shop+':'+identity.accountId:null;
 async function syncRequest(action,extra={}){if(!syncScope()||!syncRoutes.has(action))throw Error('Синхронизация недоступна');if(action==='customer_sync_read_v1'&&typeof window.perfumeSyncRead==='function')return window.perfumeSyncRead(base,shop,action,extra,session);return request(action,extra,true)}
 function setSyncPoints(v){if(!syncScope())return;syncedPoints=JSON.parse(JSON.stringify(v));if(dialog.open&&!$('pwaCustomerPointsPanel').hidden&&$('pwaCustomerPointForm').hidden)drawPoints()}
 function clearSyncPoints(){syncedPoints=null}
 return {enabled,ready,standalone,configure,open,openHistory,checkoutEnabled,isPublic:()=>enabled()&&publicMode(),submitOrder,points,savePoint,syncScope,syncRequest,setSyncPoints,clearSyncPoints,phone:()=>identity?.verifiedPhone||'',invalidate:()=>clearSession()};
};
