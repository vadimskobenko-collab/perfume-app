/* Isolated preview. No phone call, live session or order transport. */
window.createPerfumePwaCustomer=function(options){
 'use strict';
 const {shop,base,telegram,onFavorites,onProfile,onRepeat}=options;
 const $=id=>document.getElementById(id),dialog=$('pwaCustomerDialog');
 const standalone=()=>window.matchMedia('(display-mode: standalone)').matches||navigator.standalone===true;
 const external=()=>!telegram?.initData;
 const key='ios-test-session:'+shop,pendingKey=key+':pending-order',storageKey='ios-test-orders:'+shop;
 let config=null,session=null,identity=null,busy=false,epoch=0,afterReady=null,restoreTask=null,pendingOrder=null;
 let profile=null,orders=[],seq=0;
 const verifiedPhone='+70000000000';
 try{
  const saved=JSON.parse(localStorage.getItem(storageKey)||'{}');
  orders=Array.isArray(saved.orders)?saved.orders:[];seq=saved.seq||0;
  if(sessionStorage.getItem(key)==='demo'){session='demo';if(sessionStorage.getItem(key+':profile'))profile={firstName:'Тест',lastName:'Покупатель',patronymic:'',birthDate:'1990-01-01'}}
 }catch{}
 const enabled=()=>external()&&config?.shop===shop&&config.demo===true;
 function persist(next){
  try{localStorage.setItem(storageKey,JSON.stringify({orders:next,seq}))}catch{throw Error('Нет доступа к памяти устройства. Проверьте настройки браузера.')}
  orders=next;
 }
 const ready=()=>enabled()&&!!identity?.profile&&!!session;
 const status=msg=>{$('pwaCustomerStatus').textContent=msg||''};
 const show=id=>{for(const panel of ['Phone','Call','Profile','Account'])$('pwaCustomer'+panel+'Panel').hidden='pwaCustomer'+panel+'Panel'!==id};
 function lock(value){busy=value;for(const id of ['Start','Poll','ProfileSave','Refresh','Logout','Edit','Delete'])$('pwaCustomer'+id).disabled=value;}
 function clearSession(){
  epoch++;session=null;identity=null;profile=null;pendingOrder=null;lock(false);
  try{sessionStorage.removeItem(key);sessionStorage.removeItem(key+':profile');sessionStorage.removeItem(pendingKey)}catch{}
  $('pwaCustomerHistory').replaceChildren();onProfile?.(null);
 }
 async function request(action,extra={},auth=false){
  if(!enabled()||session!=='demo')throw Error('Откройте демо-кабинет');
  if(action==='pwa_identity_v1')return {verifiedPhone,profile};
  if(action==='pwa_profile_v1'){
   const date=extra.profile.birthDate,d=new Date(date);
   if(!Number.isFinite(+d)||d.toISOString().slice(0,10)!==date||d>new Date()||d.getUTCFullYear()<1900)throw Error('Проверьте дату рождения');
   profile=extra.profile;try{sessionStorage.setItem(key+':profile','1')}catch{}
   return {verifiedPhone,profile};
  }
  if(action==='pwa_history_v1')return {orders};
  if(action==='pwa_order_v1'){
   if(!profile||!extra.items?.length||!(extra.amount>0)||(shop==='minina'&&extra.method!=='ozon'))throw Error('Проверьте заказ');
   const prev=orders.find(o=>o.id===extra.id);if(prev)return prev;
   const {id,items,method,amount,set,box,bottle,sampleGiftV3}=extra;
   const detail=items.map(it=>it.name+' · '+it.qty+' мл').join(', ')+' · '+(method==='pickup'?'Самовывоз':'ПВЗ Ozon');
   const order={id,items,method,amount,set,box,bottle,sampleGiftV3,detail,orderNo:String(++seq).padStart(6,'0'),state:'new'};
   persist([order,...orders].slice(0,50));return order;
  }
  if(action==='pwa_cancel_v1'){persist(orders.map(o=>o.id===extra.id?{...o,state:'cancelled'}:o));return {}}
  if(action==='pwa_delete_v1'){seq=0;persist([]);return {}}
  if(action==='pwa_logout_v1')return {};
  throw Error('Доступно только в полной версии');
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
 function configure(value){config=value;if(enabled())restore()}
 function drawProfile(){
  $('pwaCustomerVerifiedPhone').textContent=identity?.verifiedPhone||'';
  const p=identity?.profile||{firstName:'Тест',lastName:'Покупатель',birthDate:'1990-01-01'};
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
  if(!enabled()){show('pwaCustomerPhonePanel');$('pwaCustomerStart').disabled=true;status('Обновите страницу для тестового входа.');return}
  $('pwaCustomerStart').disabled=false;
  await restore();
  if(!dialog.open)return;
  if(ready()){finishReady();return}
  if(identity&&session){drawProfile();return}
  show('pwaCustomerPhonePanel');
 }
 function start(){
  if(!enabled()||busy)return;
  session='demo';try{sessionStorage.setItem(key,session)}catch{}
  setIdentity({verifiedPhone,profile});status('');
  if(ready())finishReady();else drawProfile();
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
 const states={new:'Пробный',confirmed:'Подтверждён',assembling:'Собирается',ready:'Готов к выдаче',sent:'В пути',done:'Выполнен',cancelled:'Отменён'};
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
    card.append(node('strong','Тестовый заказ № '+order.orderNo),node('p',(states[order.state]||'В обработке')+' · '+Number(order.amount).toLocaleString('ru-RU')+' ₽','pwa-sub'),node('p',order.detail||''));
    if(onRepeat){
     const repeat=node('button','Повторить заказ','pwa-secondary');repeat.type='button';repeat.onclick=()=>{dialog.close();onRepeat(order)};card.append(repeat);
    }
    if(['new','confirmed','assembling','ready'].includes(order.state)){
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
  if(remove&&!window.confirm('Удалить все тестовые заказы этого магазина с устройства?'))return;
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
 $('pwaCustomerStart').onclick=start;
 $('pwaCustomerProfileForm').onsubmit=e=>{e.preventDefault();saveProfile()};
 $('pwaCustomerEdit').onclick=drawProfile;$('pwaCustomerRefresh').onclick=refreshHistory;
 $('pwaCustomerLogout').onclick=()=>logout(false);$('pwaCustomerDelete').onclick=()=>logout(true);
 $('pwaCustomerFavorites').onclick=()=>{dialog.close();onFavorites?.()};
 $('pwaCustomerBirth').oninput=e=>{e.target.value=e.target.value.replace(/\D/g,'').slice(0,8)};
 dialog.addEventListener('close',()=>{afterReady=null;});
 return {enabled,ready,standalone:()=>external()&&standalone(),configure,open,submitOrder,phone:()=>identity?.verifiedPhone||'',invalidate:()=>{clearSession();}};
};
