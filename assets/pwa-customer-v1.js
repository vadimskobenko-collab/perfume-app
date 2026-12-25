/* Independent phone login and checkout; disabled unless the CRM enables both capabilities. */
window.createPerfumePwaCustomer=function(options){
 'use strict';
 const {shop,base,telegram,onFavorites,onProfile,onRepeat}=options;
 const $=id=>document.getElementById(id),dialog=$('pwaCustomerDialog');
 const standalone=()=>window.matchMedia('(display-mode: standalone)').matches||navigator.standalone===true;
 const external=()=>!telegram?.initData;
 const key='perfume-pwa-session-v1:'+shop,pendingKey=key+':pending-order';
 let config=null,session=null,identity=null,challenge=null,expires=0,nextPoll=0,timer=0,busy=false,epoch=0,afterReady=null,restoreTask=null,pendingOrder=null;
 try{const t=sessionStorage.getItem(key);if(/^[A-Za-z0-9_-]{43}$/.test(t||''))session=t}catch{}
 const enabled=()=>external()&&config?.shop===shop&&config.pwaCallV1===true&&config.pwaAccountV1===true&&config.pwaCheckoutV1===true&&typeof config.pwaPolicyVersion==='string';
 const ready=()=>enabled()&&!!identity?.profile&&!!session;
 const status=msg=>{$('pwaCustomerStatus').textContent=msg||''};
 const show=id=>{for(const panel of ['Phone','Call','Profile','Account'])$('pwaCustomer'+panel+'Panel').hidden='pwaCustomer'+panel+'Panel'!==id};
 function lock(value){busy=value;for(const id of ['Start','Poll','ProfileSave','Refresh','Logout','Edit','Delete'])$('pwaCustomer'+id).disabled=value;}
 function clearSession(){
  epoch++;session=null;identity=null;challenge=null;expires=0;nextPoll=0;pendingOrder=null;clearTimeout(timer);
  try{sessionStorage.removeItem(key);sessionStorage.removeItem(pendingKey)}catch{}
  $('pwaCustomerHistory').replaceChildren();onProfile?.(null);
 }
 async function request(action,extra={},auth=false){
  if(!enabled())throw Error('Вход по телефону пока недоступен');
  const headers={'Content-Type':'application/json'};
  if(auth){if(!session)throw Object.assign(Error('Войдите по телефону'),{status:401});headers.Authorization='Bearer '+session}
  const controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),15000);
  try{
   const response=await fetch(base+'/api',{method:'POST',headers,body:JSON.stringify({action,shop,...extra}),cache:'no-store',credentials:'omit',referrerPolicy:'no-referrer',signal:controller.signal});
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
  identity=data;onProfile?.(identity);
 }
 async function restore(){
  if(!enabled()||!session)return;
  if(restoreTask)return restoreTask;
  const g=epoch;
  restoreTask=(async()=>{try{const data=await request('pwa_identity_v1',{},true);if(g===epoch)setIdentity(data)}
   catch(error){if(g===epoch&&error.status===401)clearSession()}
  })().finally(()=>{restoreTask=null});
  return restoreTask;
 }
 function configure(value){
  config=value;
  try{const link=new URL(config?.policy);if(link.protocol==='https:'&&link.origin===new URL(base).origin)$('pwaCustomerPolicy').href=link.href;}catch{}
  if(enabled()){restore();if(dialog.open&&!busy){$('pwaCustomerStart').disabled=false;if(!challenge&&!identity)status('Введите номер телефона.');}}
 }
 function drawProfile(){
  $('pwaCustomerVerifiedPhone').textContent=identity?.verifiedPhone||'';
  const p=identity?.profile||{};
  $('pwaCustomerFirst').value=p.firstName||'';$('pwaCustomerLast').value=p.lastName||'';$('pwaCustomerMiddle').value=p.patronymic||'';
  $('pwaCustomerBirth').value=p.birthDate?p.birthDate.split('-').reverse().join(''):'';
  show('pwaCustomerProfilePanel');
 }
 function drawAccount(){
  $('pwaCustomerAccountName').textContent=identity?.profile?.firstName||'Личный кабинет';
  $('pwaCustomerAccountPhone').textContent=identity?.verifiedPhone||'';
  show('pwaCustomerAccountPanel');refreshHistory();
 }
 function finishReady(){
  if(!ready())return;
  const callback=afterReady;afterReady=null;
  if(callback){dialog.close();callback();return}
  drawAccount();
 }
 async function open(callback=null){
  if(!external())return;
  afterReady=typeof callback==='function'?callback:null;
  if(!dialog.open)dialog.showModal();
  status('');
  if(!enabled()){show('pwaCustomerPhonePanel');$('pwaCustomerStart').disabled=true;status('Самостоятельный вход готовится к запуску. Пока заказы доступны в Telegram-магазине.');return}
  $('pwaCustomerStart').disabled=false;
  await restore();
  if(!dialog.open)return;
  if(ready()){finishReady();return}
  if(identity&&session){drawProfile();return}
  if(challenge&&Date.now()<expires){show('pwaCustomerCallPanel');schedule();return}
  show('pwaCustomerPhonePanel');
 }
 function schedule(){
  clearTimeout(timer);
  if(!challenge||!dialog.open)return;
  timer=setTimeout(()=>poll(),6000);
 }
 async function start(){
  if(busy||!enabled())return;
  const phone=$('pwaCustomerPhone').value.trim();
  if(!$('pwaCustomerAccept').checked){status('Подтвердите согласие на обработку данных.');return}
  if(!/^[+0-9 ()-]{10,22}$/.test(phone)){status('Введите номер телефона +7 и 10 цифр.');return}
  const g=++epoch;
  challenge=null;clearTimeout(timer);lock(true);status('Получаем номер для звонка…');
  try{
   const result=await request('pwa_call_start_v1',{phone,accept:true,version:config.pwaPolicyVersion});
   if(g!==epoch)return;
   if(result.status!=='pending'||!/^[A-Za-z0-9_-]{43}$/.test(result.challenge||'')||!/^\+[1-9]\d{6,14}$/.test(result.dial||'')||!Number.isInteger(result.expires_in)||result.expires_in<1||result.expires_in>300)throw Error('Не удалось получить номер для звонка');
   challenge=result.challenge;expires=Date.now()+result.expires_in*1000;nextPoll=Date.now()+5000;
   const link=$('pwaCustomerDial');link.href='tel:'+result.dial;link.textContent='Позвонить '+result.dial;
   const backup=$('pwaCustomerBackup');backup.hidden=!/^\+[1-9]\d{6,14}$/.test(result.backup_dial||'');
   if(!backup.hidden){backup.href='tel:'+result.backup_dial;backup.textContent='Запасной номер '+result.backup_dial}else backup.removeAttribute('href');
   show('pwaCustomerCallPanel');status('Позвоните с указанного телефона. После звонка вернитесь в приложение.');schedule();
  }catch(error){if(g===epoch)status(error.message||'Не удалось начать проверку')}
  finally{if(g===epoch)lock(false)}
 }
 async function poll(){
  if(!challenge||!dialog.open||busy)return;
  if(Date.now()>=expires){challenge=null;clearTimeout(timer);show('pwaCustomerPhonePanel');status('Время проверки истекло. Запросите новый звонок.');return}
  if(Date.now()<nextPoll){schedule();return}
  const g=epoch;lock(true);nextPoll=Date.now()+5000;status('Проверяем звонок…');
  try{
   const data=await request('pwa_call_status_v1',{challenge});
   if(g!==epoch)return;
   if(data.status==='verified'){
    if(!/^[A-Za-z0-9_-]{43}$/.test(data.session_token||''))throw Error('Не удалось получить защищённую сессию');
    session=data.session_token;challenge=null;clearTimeout(timer);
    try{sessionStorage.setItem(key,session)}catch{}
    const result=await request('pwa_identity_v1',{},true);
    if(g!==epoch)return;
    setIdentity(result);status('Телефон подтверждён.');
    if(dialog.open){if(ready())finishReady();else drawProfile()}
   }else if(data.status==='expired'){challenge=null;show('pwaCustomerPhonePanel');status('Время проверки истекло. Начните заново.')}
   else if(data.status==='pending'){status('Ожидаем звонок.');schedule()}
   else throw Error('Некорректный статус проверки');
  }catch(error){if(g===epoch){status(error.message||'Не удалось проверить звонок');if(challenge)schedule();else if(session){await restore();if(identity&&dialog.open){if(ready())finishReady();else drawProfile()}}}}
  finally{if(g===epoch)lock(false)}
 }
 async function saveProfile(){
  if(busy||!session)return;
  const digits=$('pwaCustomerBirth').value.replace(/\D/g,'');
  if(digits.length!==8){status('Введите дату рождения в формате ДДММГГГГ.');return}
  const birthDate=digits.slice(4)+'-'+digits.slice(2,4)+'-'+digits.slice(0,2);
  const profile={firstName:$('pwaCustomerFirst').value.trim(),lastName:$('pwaCustomerLast').value.trim(),patronymic:$('pwaCustomerMiddle').value.trim(),birthDate};
  if(!profile.firstName||!profile.lastName){status('Укажите имя и фамилию.');return}
  const g=epoch;lock(true);status('Сохраняем профиль…');
  try{const result=await request('pwa_profile_v1',{profile},true);if(g!==epoch)return;setIdentity(result);status('Профиль сохранён.');if(dialog.open)finishReady()}
  catch(error){if(error.status===401){clearSession();show('pwaCustomerPhonePanel')}status(error.message)}
  finally{lock(false)}
 }
 const states={new:'Новый',confirmed:'Подтверждён',assembling:'Собирается',ready:'Готов к выдаче',sent:'В пути',done:'Выполнен',cancelled:'Отменён'};
 const node=(tag,value,cls)=>{const el=document.createElement(tag);if(value!=null)el.textContent=String(value);if(cls)el.className=cls;return el};
 async function refreshHistory(){
  if(!ready())return;
  const list=$('pwaCustomerHistory'),g=epoch;
  list.replaceChildren(node('p','Загружаем заказы…','pwa-sub'));
  try{
   const result=await request('pwa_history_v1',{},true);
   if(g!==epoch||!ready())return;
   const rows=Array.isArray(result.orders)?result.orders:[];
   list.replaceChildren();
   if(!rows.length)list.append(node('p','Пока нет заказов','pwa-sub'));
   for(const order of rows){
    const card=node('article',null,'pwa-order-card');
    card.append(node('strong','Заказ № '+order.orderNo),node('p',(states[order.state]||'В обработке')+' · '+Number(order.amount).toLocaleString('ru-RU')+' ₽','pwa-sub'),node('p',order.detail||''));
    if(onRepeat){
     const repeat=node('button','Повторить заказ','pwa-secondary');repeat.type='button';repeat.onclick=()=>{dialog.close();onRepeat(order)};card.append(repeat);
    }
    if(['new','confirmed'].includes(order.state)){
     const cancel=node('button','Отменить заказ','pwa-secondary');cancel.type='button';cancel.onclick=async()=>{
      if(busy)return;
      const reason=window.prompt('Укажите причину отмены:');
      if(!reason?.trim())return;
      lock(true);try{await request('pwa_cancel_v1',{id:order.id,reason:reason.trim()},true);status('Заказ отменён.');await refreshHistory()}catch(e){status(e.message)}finally{lock(false)}
     };card.append(cancel);
    }
    list.append(card);
   }
  }catch(error){if(g!==epoch)return;if(error.status===401){clearSession();show('pwaCustomerPhonePanel');status('Войдите по телефону заново.')}else list.replaceChildren(node('p',error.message||'Не удалось загрузить заказы','pwa-sub'))}
 }
 async function logout(remove=false){
  if(busy||!session)return;
  if(remove&&!window.confirm('Удалить личный кабинет и историю из приложения? Данные уже оформленных заказов сохраняются в учёте магазина.'))return;
  lock(true);
  try{await request(remove?'pwa_delete_v1':'pwa_logout_v1',remove?{confirm:true}:{},true);clearSession();show('pwaCustomerPhonePanel');status(remove?'Личный кабинет удалён.':'Вы вышли из аккаунта.')}
  catch(error){if(error.status===401){clearSession();show('pwaCustomerPhonePanel')}status(error.message)}
  finally{lock(false)}
 }
 async function submitOrder(data){
  if(!ready())throw Object.assign(Error('Войдите и заполните профиль'),{status:401});
  const signature=JSON.stringify(data);
  const hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(signature)))).map(x=>x.toString(16).padStart(2,'0')).join('');
  let prev=pendingOrder;try{prev=prev||JSON.parse(sessionStorage.getItem(pendingKey)||'null')}catch{}
  const id=prev?.hash===hash&&/^[0-9a-f-]{36}$/i.test(prev?.id||'')?prev.id:crypto.randomUUID();
  pendingOrder={hash,id};try{sessionStorage.setItem(pendingKey,JSON.stringify(pendingOrder))}catch{}
  const result=await request('pwa_order_v1',{...data,id},true);
  if(result.id!==id||typeof result.orderNo!=='string'||!/^\d{6,}$/.test(result.orderNo))throw Error('Заказ не подтверждён. Повторите проверку.');
  pendingOrder=null;try{sessionStorage.removeItem(pendingKey)}catch{}
  return result.orderNo;
 }
 $('pwaCustomerClose').onclick=()=>dialog.close();
 $('pwaCustomerStart').onclick=start;$('pwaCustomerPoll').onclick=poll;
 $('pwaCustomerProfileForm').onsubmit=e=>{e.preventDefault();saveProfile()};
 $('pwaCustomerEdit').onclick=drawProfile;$('pwaCustomerRefresh').onclick=refreshHistory;
 $('pwaCustomerLogout').onclick=()=>logout(false);$('pwaCustomerDelete').onclick=()=>logout(true);
 $('pwaCustomerFavorites').onclick=()=>{dialog.close();onFavorites?.()};
 $('pwaCustomerBirth').oninput=e=>{e.target.value=e.target.value.replace(/\D/g,'').slice(0,8)};
 dialog.addEventListener('close',()=>{clearTimeout(timer);afterReady=null;});
 document.addEventListener('visibilitychange',()=>{if(!document.hidden&&dialog.open&&challenge)poll()});
 return {enabled,ready,standalone:()=>external()&&standalone(),configure,open,submitOrder,phone:()=>identity?.verifiedPhone||'',invalidate:()=>{clearSession();}};
};
