import assert from 'node:assert/strict';
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {resolve,extname,sep} from 'node:path';
import {chromium} from 'playwright-core';
const root=process.cwd(),index=await readFile('ios-test/index.html','utf8');
const shop=index.match(/const crmShop='(gagarin|minina)'/)?.[1];
assert.ok(shop);assert.ok(index.includes('./assets/pwa-customer-v2.js'));
assert.ok(!/demo\.invalid|Войти без звонка|TEST100|Тестовый ПВЗ/.test(index));
const phone='+79991234567',accountId='12345678-1234-4234-8234-123456789012';
let profile=null,orders=[],requests=[],lostResponse=false;
const config={shop,policy:'https://perfume-crm.duckdns.org/policy/'+(shop==='minina'?'by_minina':'gagarin'),pwaServerV1:true,pwaStorageV1:true,pwaLoginPilotV1:true,pwaPilotPolicyVersion:'pwa-phone-v1-20261225',pwaPilotCheckoutV2:true,pwaPilotAccountIdV1:true,pwaCallV1:false,pwaAccountV1:false,pwaCheckoutV1:false,orders:true,samplesV1:true,sampleGiftV3:true,orderPhoneRequired:true};
const products=[{id:'one',name:'Test Aroma',name_ru:'Тест Арома',search_aliases:'',category:'Унисекс',description:'Тестовый аромат\n<!--PERFUME_FILTER_META_V1:'+encodeURIComponent(JSON.stringify({brand:'Clive Christian',gender:'Унисекс',family:'Древесные',notes:['Ваниль','Кедр']}))+'-->',price_per_ml:150,is_active:true,week_slot:null,sort_order:1,product_images:[]}];
const stub='window.supabase={createClient:()=>({from:(t)=>{const q={};for(const k of ["select","eq","order","range","not","limit","in","ilike"])q[k]=()=>q;q.then=(a,b)=>Promise.resolve({data:t==="products"?'+JSON.stringify(products)+':[],error:null}).then(a,b);return q;},rpc:async()=>({data:null,error:null}),storage:{from:()=>({getPublicUrl:()=>({data:{publicUrl:""}})})}})};';
const types={'.html':'text/html; charset=utf-8','.js':'application/javascript; charset=utf-8','.css':'text/css','.json':'application/json','.webmanifest':'application/manifest+json','.png':'image/png','.webp':'image/webp','.jpg':'image/jpeg','.svg':'image/svg+xml'};
const server=createServer(async(req,res)=>{
 try{
  let path=decodeURIComponent(new URL(req.url,'http://127.0.0.1').pathname);if(path.endsWith('/'))path+='index.html';
  const file=resolve(root,'.'+path);if(!file.startsWith(root+sep)){res.writeHead(403);return res.end();}
  const content=await readFile(file);res.writeHead(200,{'Content-Type':types[extname(file)]||'application/octet-stream','Cache-Control':'no-store'});res.end(content);
 }catch{res.writeHead(404);res.end();}
});
await new Promise(r=>server.listen(0,'127.0.0.1',r));
const origin='http://127.0.0.1:'+server.address().port;
const publicConfig={...config,pwaCallV1:true,pwaAccountV1:true,pwaCheckoutV1:true,pwaPolicyVersion:'pwa-phone-v1-20261225',customerSyncV1:true,contacts:true,history:true,accountConsent:true,accountProfile:true,policyVersion:'fixture'};
profile={firstName:'Тест',lastName:'Покупатель',patronymic:'',birthDate:'2000-02-29'};
let linked=false,state={},code='c'.repeat(43),issued=0;
const browser=await chromium.launch({channel:'chrome',headless:true,args:['--no-sandbox']});
const errors=[];
async function setup(isTg,incoming=null){
 const context=await browser.newContext({viewport:{width:390,height:844},isMobile:true,hasTouch:true,serviceWorkers:'block'});
 await context.addInitScript(({isTg,shop,incoming})=>{
  if(isTg){window.Telegram={WebApp:{initData:'fixture-signed'+(incoming?'&start_param=sync_'+incoming:''),initDataUnsafe:{user:{id:123}},ready(){},expand(){},onEvent(){},offEvent(){},isVersionAtLeast(){return false},HapticFeedback:{impactOccurred(){},notificationOccurred(){},selectionChanged(){}}}}}
  else {try{localStorage.setItem('perfume-pwa-pilot-v1:'+shop,'s'.repeat(43))}catch{}}
  if(isTg&&incoming)localStorage.setItem(shop+'.catalog.favorites.v1',JSON.stringify(['one']));
 },{isTg,shop,incoming});
 const page=await context.newPage();page.on('pageerror',e=>errors.push((isTg?'TG: ':'PWA: ')+e.message));page.on('dialog',d=>d.accept());
 await page.route('**/*',async route=>{
  const u=new URL(route.request().url());
  if(u.origin===origin)return route.continue();
  if(u.href.includes('cdn.jsdelivr.net/npm/@supabase/supabase-js'))return route.fulfill({contentType:'application/javascript',body:stub});
  if(u.href.includes('telegram-web-app.js'))return route.fulfill({contentType:'application/javascript',body:''});
  if(u.origin==='https://perfume-crm.duckdns.org'&&u.pathname==='/api'){
   const headers={'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Allow-Headers':'Content-Type, Authorization'};
   if(route.request().method()==='OPTIONS')return route.fulfill({status:204,headers});
   const d=route.request().postDataJSON();assert.equal(d.shop,shop);
   const send=(data,status=200)=>route.fulfill({status,contentType:'application/json',headers,body:JSON.stringify({shop,...data})});
   if(d.action==='config')return send(publicConfig);
   if(d.action==='identity'||d.action==='history')return send({ok:true,active:true,profile:{...profile,phone:'79991234567'},sub:false,orders:[]});
   if(d.action==='inbox'||d.action==='inbox_read')return send({items:[],ok:true});
   if(d.action==='pwa_identity_v1')return send({verifiedPhone:phone,profile,accountId});
   if(d.action==='pwa_history_v1')return send({orders:[]});
   if(d.action==='pwa_logout_v1')return send({ok:true});
   if(d.action.startsWith('customer_sync_')){
    if(isTg)assert.equal(d.init,'fixture-signed'+(incoming?'&start_param=sync_'+incoming:''));
    else assert.equal(route.request().headers().authorization,'Bearer '+'s'.repeat(43));
    if(d.action==='customer_sync_status_v1')return send({linked});
    if(d.action==='customer_sync_issue_v1'){assert.equal(isTg,false);issued++;return send({linked,code,expiresIn:600})}
    if(d.action==='customer_sync_accept_v1'){assert.equal(d.code,code);linked=true;return send({linked:true})}
    if(d.action==='customer_sync_read_v1')return send({linked,state});
    if(d.action==='customer_sync_write_v1'){
      const old=state[d.resource]||{revision:0,value:null};
      if(d.revision!==old.revision)return send({conflict:true,...old});
      state[d.resource]={revision:old.revision+1,value:d.value};return send({conflict:false,...state[d.resource]});
    }
    if(d.action==='customer_sync_unlink_v1'){linked=false;return send({linked:false})}
   }
   return send({ok:true});
  }
  return route.abort();
 });
 await page.goto(origin+(isTg?'/':'/ios-test/'),{waitUntil:'domcontentloaded'});
 return page;
}
const wait=async(fn,label)=>{for(let i=0;i<80;i++){if(fn())return;await new Promise(r=>setTimeout(r,150))}throw Error('Timeout: '+label)};
try{
 const pwa=await setup(false);
 await pwa.locator('#v2Nav [data-v2-tab="profile"]').click();
 await pwa.locator('#pwaCustomerAccountPanel').waitFor({state:'visible'});
 const link=pwa.locator('#pwaSyncMount [data-sync-link]');
 await link.waitFor({state:'visible'});
 const target=new URL(await link.getAttribute('href'));
 assert.equal(target.hostname,'t.me');
 assert.equal(target.pathname,shop==='gagarin'?'/Gagarin_Parfum_bot':'/by_Minina_bot');
 assert.equal(target.searchParams.get('startapp'),'sync_'+code);
 assert.equal(issued,1);
 assert.equal(await pwa.locator('#pwaSyncMount input').count(),0);
 await link.evaluate(a=>a.addEventListener('click',e=>e.preventDefault(),{once:true}));
 await link.click();
 const tg=await setup(true,target.searchParams.get('startapp').slice(5));
 await tg.locator('#tgSyncMount [data-sync-link]').waitFor({state:'visible'});
 assert.equal(await tg.locator('#tgSyncMount input').count(),0);
 assert.equal(linked,false);
 await tg.locator('#tgSyncMount [data-sync-link]').click();
 await wait(()=>state.favorites?.value?.includes('one'),'Telegram favorite imported');
 await pwa.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
 await pwa.locator('#pwaSyncMount [data-sync-unlink]').waitFor({state:'visible'});
 await pwa.locator('#pwaCustomerClose').click();
 await pwa.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await pwa.locator('#catalog .favorite-toggle[aria-pressed="true"]').waitFor({state:'visible'});
 await pwa.locator('#catalog .add-btn').click();
 await wait(()=>state.cart?.value?.cart?.one===10,'iOS cart saved');
 await tg.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
 await tg.locator('#pcClose').click().catch(()=>{});
 await tg.locator('#v2NavCartCount').waitFor({state:'visible'});
 await pwa.locator('#v2Nav [data-v2-tab="profile"]').click();
 await pwa.locator('#pwaCustomerPoints').click();await pwa.locator('#pwaCustomerPointAdd').click();
 await pwa.locator('#pwaCustomerPointCity').fill('Москва');await pwa.locator('#pwaCustomerPointAddress').fill('Тестовый адрес');
 await pwa.locator('#pwaCustomerPointForm button[type=submit]').click();
 await wait(()=>state.points?.value?.some(p=>p.address==='Тестовый адрес'),'iOS point saved');
 await pwa.locator('#pwaCustomerPointsBack').click();
 await pwa.locator('#pwaCustomerLogout').click();
 await pwa.locator('#pwaCustomerPhonePanel').waitFor({state:'visible'});
 await pwa.locator('#pwaCustomerClose').click();
 await pwa.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await pwa.locator('#catalog .favorite-toggle[aria-pressed="false"]').waitFor({state:'visible'});
 assert.equal(issued,1,'linked account must not request another challenge');
 assert.deepEqual(errors,[]);
 console.log(shop+': linked actual storefront UIs, synced favorite/cart/PVZ and isolated guest state (mock CRM)');
}finally{await browser.close();await new Promise(r=>server.close(r))}
