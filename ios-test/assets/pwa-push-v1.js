/* Opt-in device notifications; no permission prompt until the user taps. */
window.createPerfumePush=function({shop,ready,standalone,getAuth}){
 const $=id=>document.getElementById(id),root=$('pwaPushSettings'),button=$('pwaPushToggle'),test=$('pwaPushTest'),status=$('pwaPushStatus');
 if(!root||!button||!test||!status)return {refresh(){}};
 const endpoint='https://lsfvqgbcgykyyrdbgdtn.supabase.co/functions/v1/perfume-web-push';
 const prefix='perfume-push-v1:'+shop;
 const ownerKey=prefix+':owner',savedKey=prefix+':subscribed';
 let busy=false,sub=null,registered=false;
 const support=()=>standalone()&&'Notification' in window&&'serviceWorker' in navigator&&'PushManager' in window&&window.isSecureContext;
 const storage={get:k=>{try{return localStorage.getItem(k)}catch{return null}},set:(k,v)=>{localStorage.setItem(k,v)},remove:k=>{try{localStorage.removeItem(k)}catch{}}};
 function owner(){let key=storage.get(ownerKey);if(!/^[a-f0-9]{64}$/.test(key||'')){key=Array.from(crypto.getRandomValues(new Uint8Array(32)),b=>b.toString(16).padStart(2,'0')).join('');storage.set(ownerKey,key)}return key}
 async function call(action,data={},auth=false){
  const headers={'Content-Type':'application/json'};
  if(auth){const token=getAuth();if(!token)throw Error('Войдите в личный кабинет');headers.Authorization='Bearer '+token}
  const r=await fetch(endpoint,{method:'POST',headers,body:JSON.stringify({action,shop,...data}),cache:'no-store',credentials:'omit',signal:AbortSignal.timeout(20000)});
  const d=await r.json();if(!r.ok||d.shop!==shop)throw Error(d.error||'Не удалось подключить уведомления');return d;
 }
 async function registration(){const scope=new URL('./',location.href);return await navigator.serviceWorker.register(new URL('sw.js',scope),{scope:scope.pathname,updateViaCache:'none'}).then(async r=>{if(r.active)return r;return Promise.race([navigator.serviceWorker.ready,new Promise((_,reject)=>setTimeout(()=>reject(Error('Откройте приложение заново и повторите')),12000))])})}
 function render(){
  root.hidden=!ready()||!standalone();
  if(root.hidden)return;
  button.disabled=busy||!support();test.disabled=busy;test.hidden=!registered;
  button.textContent=registered?'Отключить push-уведомления':'Включить push-уведомления';
  if(!support())status.textContent='Уведомления доступны в установленном приложении на iOS 16.4 и новее.';
  else if(Notification.permission==='denied')status.textContent='Разрешите уведомления в настройках iPhone.';
  else if(!busy)status.textContent=registered?'Уведомления включены.':'Новости, новинки и предложения магазина. Можно отключить в любое время.';
 }
 async function refresh(){
  render();if(root.hidden||!support()||busy)return;
  try{const r=await navigator.serviceWorker.getRegistration();sub=await r?.pushManager.getSubscription()||null;registered=!!sub&&Notification.permission==='granted'&&storage.get(savedKey)===sub.endpoint;render()}catch{}
 }
 function decodeKey(s){if(!/^[A-Za-z0-9_-]{87}$/.test(s))throw Error('Некорректный ключ уведомлений');return Uint8Array.from(atob(s.replace(/-/g,'+').replace(/_/g,'/')+'='),c=>c.charCodeAt(0))}
 button.onclick=async()=>{
  if(busy||!ready()||!support())return;
  busy=true;render();let error='';
  try{
   if(registered&&sub){
    await call('unsubscribe',{owner:owner(),subscription:sub.toJSON()});
    storage.remove(savedKey);registered=false;await sub.unsubscribe();sub=null;
   }else{
    // Must run in the actual user gesture, before network requests.
    const permission=await Notification.requestPermission();
    if(permission!=='granted')throw Error('Разрешение на уведомления не получено.');
    const r=await registration(),cfg=await call('config'),k=decodeKey(cfg.publicKey);
    sub=await r.pushManager.getSubscription();
    if(!sub)sub=await r.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:k});
    await call('subscribe',{owner:owner(),subscription:sub.toJSON()},true);
    storage.set(savedKey,sub.endpoint);registered=true;
   }
  }catch(e){error=e.message||'Не удалось изменить подписку'}
  finally{busy=false;render();if(error)status.textContent=error}
 };
 test.onclick=async()=>{if(busy||!registered||!sub||!ready())return;busy=true;render();let message='';try{await call('test',{owner:owner(),subscription:sub.toJSON()},true);message='Тест отправлен. Проверьте уведомления iPhone.'}catch(e){message=e.message||'Не удалось отправить тест'}finally{busy=false;render();status.textContent=message}};
 return {refresh};
};
