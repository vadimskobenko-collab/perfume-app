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
let linked=false,state={},code='c'.repeat(43),issued=0,callStarted=0,callVerified=false,accepted=0,tgActive=true;
const browser=await chromium.launch({...(process.env.CHROME_BIN?{executablePath:process.env.CHROME_BIN}:{channel:'chrome'}),headless:true,args:['--no-sandbox']});
const errors=[];
let lostVerifiedIdentity=false;
let lostFinalIdentity=false,enabledCount=0;
let initialRateLimit=true,failNextIosRead=false,iosReadFailed=false;
const telegramOrderRequests=[],telegramOrders=new Map();let loseTelegramOrderResponse=true;
async function setup(isTg,extraCatalog=false){
 const context=await browser.newContext({viewport:{width:390,height:844},isMobile:true,hasTouch:true,serviceWorkers:'block'});
 await context.addInitScript(({isTg,shop})=>{
  if(isTg){window.__qaOrderLinks=[];window.Telegram={WebApp:{openTelegramLink(url){window.__qaOrderLinks.push(url)},initData:'fixture-signed',initDataUnsafe:{user:{id:123}},ready(){},expand(){},onEvent(){},offEvent(){},isVersionAtLeast(){return false},HapticFeedback:{impactOccurred(){},notificationOccurred(){},selectionChanged(){}}}}}
  else {try{localStorage.setItem('perfume-pwa-pilot-v1:'+shop,'s'.repeat(43))}catch{}}
 },{isTg,shop});
 const page=await context.newPage();page.on('pageerror',e=>errors.push((isTg?'TG: ':'PWA: ')+e.message));page.on('dialog',d=>d.accept());
 await page.route('**/*',async route=>{
  const u=new URL(route.request().url());
  if(u.origin===origin)return route.continue();
  if(u.href.includes('cdn.jsdelivr.net/npm/@supabase/supabase-js'))return route.fulfill({contentType:'application/javascript',body:extraCatalog?stub.replace(JSON.stringify(products),JSON.stringify([...products,{...products[0],id:'two',name:'Second Aroma',name_ru:'Второй аромат',sort_order:2}])):stub});
  if(u.href.includes('telegram-web-app.js'))return route.fulfill({contentType:'application/javascript',body:''});
  if(u.origin==='https://perfume-crm.duckdns.org'&&u.pathname==='/api'){
   const headers={'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Allow-Headers':'Content-Type, Authorization'};
   if(route.request().method()==='OPTIONS')return route.fulfill({status:204,headers});
   const d=route.request().postDataJSON();assert.equal(d.shop,shop);
   const send=(data,status=200)=>route.fulfill({status,contentType:'application/json',headers,body:JSON.stringify({shop,...data})});
   if(d.action==='config')return send(publicConfig);
   if(d.action==='promo_quote'){assert.equal(d.promo,'BLIZKIE100');return send({promo:d.promo,amount:d.set?3500:d.items.reduce((n,i)=>n+i.qty*100,0)})}
   if(d.action==='identity'||d.action==='history'){if(isTg&&linked&&d.action==='identity'&&!lostFinalIdentity){lostFinalIdentity=true;return route.abort('failed')}return send({ok:true,active:tgActive,profile:tgActive?{...profile,phone:'79991234567'}:null,sub:false,orders:[]})}
   if(d.action==='order'){
    assert.equal(isTg,true);assert.equal(d.init,'fixture-signed');assert.equal(d.phone,'79991234567');
    telegramOrderRequests.push(d);
    const previous=telegramOrders.get(d.id);if(previous)assert.deepEqual(previous,d);else telegramOrders.set(d.id,d);
    if(loseTelegramOrderResponse){loseTelegramOrderResponse=false;return route.abort('failed')}
    return send({id:d.id,orderNo:String(telegramOrders.size).padStart(6,'0')});
   }
   if(d.action==='account_enable'){enabledCount++;assert.equal(d.init,'fixture-signed');assert.equal(callVerified,true);assert.equal(d.profile.phone,'79991234567');tgActive=true;return send({ok:true,active:true,profile:{...profile,phone:'79991234567'},sub:false})}
   if(d.action==='pwa_call_start_v1'){assert.equal(isTg,true);assert.equal(d.phone,phone);assert.equal(d.accept,true);assert.equal(d.version,publicConfig.pwaPolicyVersion);if(initialRateLimit){initialRateLimit=false;return send({error:'Проверка уже запрошена. Повторите после её окончания'},429)}callStarted++;return send({status:'pending',challenge:'q'.repeat(43),dial:'+79990000000',expires_in:300})}
   if(d.action==='pwa_call_status_v1'){assert.equal(d.challenge,'q'.repeat(43));return send(callVerified?{status:'verified',session_token:'t'.repeat(43)}:{status:'pending'})}
   if(d.action==='inbox'||d.action==='inbox_read')return send({items:[],ok:true});
   if(d.action==='pwa_identity_v1'){assert.equal(route.request().headers().authorization,'Bearer '+(isTg?'t':'s').repeat(43));if(isTg&&!lostVerifiedIdentity){lostVerifiedIdentity=true;return route.abort('failed')}return send({verifiedPhone:phone,profile,accountId})}
   if(d.action==='pwa_history_v1')return send({orders:[]});
   if(d.action==='pwa_logout_v1')return send({ok:true});
   if(d.action.startsWith('customer_sync_')){
    if(d.init){assert.equal(isTg,true);assert.equal(d.init,'fixture-signed');assert.ok(tgActive)}
    else {assert.equal(route.request().headers().authorization,'Bearer '+(isTg?'t':'s').repeat(43));if(isTg)assert.equal(callVerified,true)}
    if(d.action==='customer_sync_status_v1')return send({linked});
    if(d.action==='customer_sync_issue_v1'){assert.equal(isTg,true);assert.equal(d.init,undefined);assert.equal(callVerified,true);issued++;return send({linked,code,expiresIn:600})}
    if(d.action==='customer_sync_accept_v1'){assert.equal(isTg,true);assert.equal(d.init,'fixture-signed');assert.equal(d.code,code);assert.equal(callVerified,true);assert.equal(issued,1);accepted++;linked=true;return send({linked:true})}
    if(d.action==='customer_sync_read_v1'){if(d.init&&!linked)return send({error:'Not linked'},409);if(!isTg&&failNextIosRead){failNextIosRead=false;iosReadFailed=true;return route.abort('failed')}return send({linked,state})}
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
async function checkEmptyCart(page){
 await page.locator('#v2Nav [data-v2-tab="cart"]').click();
 await page.locator('#checkoutOverlay.open.empty-cart').waitFor({state:'visible'});
 assert.equal(await page.locator('#emptyCartTitle').textContent(),'Ваша корзина пуста');
 assert.equal(await page.locator('#checkoutForm').isVisible(),false);
 await page.locator('#emptyCartCatalog').click();
 await page.locator('#checkoutOverlay').waitFor({state:'hidden'});
 assert.equal(await page.locator('#v2Nav [data-v2-tab="catalog"]').getAttribute('aria-current'),'page');
}
try{
 const pwa=await setup(false);
 await pwa.locator('#v2Nav [data-v2-tab="profile"]').click();
 await pwa.locator('#pwaCustomerAccountPanel').waitFor({state:'visible'});
 assert.equal(await pwa.locator('#pwaSyncMount [data-sync-link]').count(),0);
 assert.equal(issued,0);
 await pwa.locator('#pwaCustomerClose').click();
 await checkEmptyCart(pwa);
 await pwa.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await pwa.locator('#catalog .favorite-toggle[aria-pressed="false"]').waitFor({state:'visible'});
 await pwa.locator('#catalog .favorite-toggle').click();
 await wait(()=>state.favorites?.value?.includes('one'),'iOS favorite saved before Telegram login');
 assert.equal(linked,false);
 const tg=await setup(true);
 await checkEmptyCart(tg);
 await tg.locator('#v2Nav [data-v2-tab="profile"]').click();
 await tg.locator('#pcPhoneLogin').waitFor({state:'visible'});
 assert.equal((await tg.locator('#pcLoginNumber').inputValue()).replace(/\D/g,''),'79991234567');
 const tgPhone=tg.locator('#pcLoginNumber');
 await tgPhone.fill('+7 (179)');await tgPhone.press('End');await tgPhone.press('Backspace');
 assert.equal((await tgPhone.inputValue()).replace(/\D/g,''),'717');
 await tgPhone.press('Backspace');assert.equal((await tgPhone.inputValue()).replace(/\D/g,''),'71');
 await tgPhone.fill('89991234567');assert.equal((await tgPhone.inputValue()).replace(/\D/g,''),'79991234567');
 await tg.locator('#pcLoginConsent').check();
 await tg.locator('#pcLoginStart').click();
 await tg.locator('#pcLoginStatus').filter({hasText:'Проверка уже запрошена'}).waitFor({state:'visible'});
 assert.equal(callStarted,0);
 await tg.locator('#pcLoginStart').click();
 await tg.locator('#pcLoginDial').waitFor({state:'visible'});
 await tg.locator('#pcLoginClose').click();
 await tg.locator('#pcPhoneLogin').waitFor({state:'hidden'});
 await tg.locator('#v2Nav [data-v2-tab="profile"]').click();
 await tg.locator('#pcLoginDial').waitFor({state:'visible'});
 assert.equal(callStarted,1,'must reuse active call after reopening');
 assert.equal(issued,0);assert.equal(accepted,0);assert.equal(linked,false);
 callVerified=true;
 await tg.locator('#pcLoginStatus').filter({hasText:'Восстанавливаем соединение'}).waitFor({state:'visible',timeout:20000});
 await tg.locator('#pcLoginClose').click();
 await tg.locator('#pcPhoneLogin').waitFor({state:'hidden'});
 await tg.locator('#v2Nav [data-v2-tab="profile"]').click();
 await tg.locator('#pcDialog').waitFor({state:'visible',timeout:60000});
 await wait(()=>linked&&accepted===1,'Automatic link after phone verification');
 assert.equal(await tg.locator('#tgSyncMount [data-sync-link]').count(),0);
 assert.equal(await tg.locator('#pcLoginProfile').isVisible(),false);
 await tg.locator('#pcClose').click();
 await tg.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await tg.locator('#catalog .favorite-toggle[aria-pressed="true"]').waitFor({state:'visible'});
 await tg.locator('#v2Nav [data-v2-tab="profile"]').click();
 await tg.locator('#pcDialog').waitFor({state:'visible'});
 assert.equal(await tg.locator('#pcPhoneLogin').isVisible(),false);
 assert.equal(callStarted,1);
 await pwa.locator('#v2Nav [data-v2-tab="profile"]').click();
 await pwa.locator('#pwaCustomerAccountPanel').waitFor({state:'visible'});
 await pwa.locator('#pwaCustomerClose').click();
 await pwa.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await pwa.locator('#catalog .favorite-toggle[aria-pressed="true"]').waitFor({state:'visible'});
 await tg.locator('#pcClose').click().catch(()=>{});
 await tg.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await tg.locator('#catalog .add-btn').click();
 await wait(()=>state.cart?.value?.cart?.one===10,'Telegram cart saved');
 // Fresh iOS context restores the same confirmed phone account, with no local basket.
 failNextIosRead=true;
 const fresh=await setup(false);
 await fresh.locator('#v2Nav [data-v2-tab="profile"]').click();
 await fresh.locator('#pwaCustomerAccountPanel').waitFor({state:'visible'});
 await fresh.locator('#pwaCustomerClose').click();
 await fresh.locator('#v2Nav [data-v2-tab="cart"]').click();
 await fresh.locator('#checkoutOverlay.open').waitFor({state:'visible'});
 assert.equal((await fresh.locator('#checkoutFinalTotal').textContent()).replace(/\D/g,''),'1500');
 assert.equal(iosReadFailed,true,'simulate iOS network interruption');
 // The already-open cart must follow a remote quantity change without closing.
 await tg.locator('#v2Nav [data-v2-tab="cart"]').click();
 await tg.locator('#checkoutBasketRows [data-basket-action=plus]').click();
 await wait(()=>state.cart?.value?.cart?.one===20,'remote change while iOS checkout open');
 await fresh.waitForFunction(()=>document.getElementById('checkoutFinalTotal').textContent.replace(/\D/g,'')==='3000',{},{timeout:20000});
 await tg.locator('#checkoutBasketRows [data-basket-action=minus]').click();
 await wait(()=>state.cart?.value?.cart?.one===10,'restore remote quantity');
 await fresh.waitForFunction(()=>document.getElementById('checkoutFinalTotal').textContent.replace(/\D/g,'')==='1500',{},{timeout:20000});
 await tg.locator('#checkoutClose').click();
 await fresh.locator('#checkoutClose').click();
 await fresh.context().close();
 await pwa.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
 await pwa.locator('#v2NavCartCount').waitFor({state:'visible'});
 assert.equal((await pwa.locator('#cartVolume').textContent()).replace(/\D/g,''),'10');
 await pwa.locator('#catalog .counter button').last().click();
 await wait(()=>state.cart?.value?.cart?.one===20,'iOS cart update saved');
 await tg.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
 await tg.waitForFunction(()=>document.getElementById('cartVolume').textContent.replace(/\D/g,'')==='20');
 // Verify that a second Telegram edit also reaches iOS.
 await tg.locator('#catalog .counter button').last().click();
 await wait(()=>state.cart?.value?.cart?.one===30,'Telegram second cart update saved');
 await pwa.evaluate(()=>document.dispatchEvent(new Event('visibilitychange')));
 await pwa.waitForFunction(()=>document.getElementById('cartVolume').textContent.replace(/\D/g,'')==='30');
 await pwa.locator('#v2Nav [data-v2-tab="profile"]').click();
 await pwa.locator('#pwaCustomerPoints').click();await pwa.locator('#pwaCustomerPointAdd').click();
 await pwa.locator('#pwaCustomerPointCity').fill('Москва');await pwa.locator('#pwaCustomerPointAddress').fill('Тестовый адрес');
 await pwa.locator('#pwaCustomerPointForm button[type=submit]').click();
 await wait(()=>state.points?.value?.some(p=>p.address==='Тестовый адрес'),'iOS point saved');
 await pwa.locator('#pwaCustomerPointsBack').click();
 await pwa.locator('#pwaCustomerClose').click();
 for(const page of [pwa,tg]){
  await page.locator('#v2Nav [data-v2-tab="cart"]').click();
  await page.locator('#checkoutOverlay.open').waitFor({state:'visible'});
  const pickup=page.locator('input[name="deliveryMethod"][value="pickup"]'),ozon=page.locator('input[name="deliveryMethod"][value="ozon"]');
  assert.equal(await pickup.isEnabled(),true,'pickup must be available');
  await ozon.click();
  await page.locator('#ozonFields').waitFor({state:'visible'});
  await pickup.click();
  assert.equal(await pickup.isChecked(),true);
  await page.locator('#ozonFields').waitFor({state:'hidden'});
  await page.locator('#pickupNote').waitFor({state:'visible'});
  assert.equal(await page.locator('#ozonPhone').isVisible(),true);
  assert.equal(await page.locator('#ozonCity').evaluate(e=>e.required),false);
  await ozon.click();
  assert.equal(await ozon.isChecked(),true);
  await page.locator('#ozonFields').waitFor({state:'visible'});
  const basketRow=page.locator('#checkoutBasketRows [data-product-id="one"]');
  await basketRow.getByText('Test Aroma',{exact:true}).waitFor();
  await basketRow.locator('[data-basket-action=minus]').click();
  assert.equal((await page.locator('#checkoutFinalTotal').textContent()).replace(/\D/g,''),'3000');
  await wait(()=>state.cart?.value?.cart?.one===20,'checkout edit uploaded');
  await basketRow.locator('[data-basket-action=plus]').click();
  await wait(()=>state.cart?.value?.cart?.one===30,'checkout edit restored');
  await page.locator('#promoCode').fill('BLIZKIE100');
  await page.locator('#promoApply').click();
  await page.locator('#promoStatus').filter({hasText:'Промокод применён'}).waitFor({state:'visible'});
  assert.equal((await page.locator('#checkoutFinalTotal').textContent()).replace(/\D/g,''),'3000');
  await page.locator('#checkoutClose').click();
  assert.equal(await page.locator('#promoCode').inputValue(),'');
  await page.locator('#v2Nav [data-v2-tab="cart"]').click();
  await page.locator('#checkoutOverlay.open').waitFor({state:'visible'});
  assert.equal(await page.locator('#promoCode').inputValue(),'');
  assert.equal((await page.locator('#checkoutFinalTotal').textContent()).replace(/\D/g,''),'4500');
  assert.equal(await page.locator('#checkoutPromoSaving').isVisible(),false);
  await page.locator('#checkoutClose').click();
 }
 await pwa.locator('#v2Nav [data-v2-tab="profile"]').click();
 await pwa.locator('#pwaCustomerLogout').click();
 await pwa.locator('#pwaCustomerPhonePanel').waitFor({state:'visible'});
 await pwa.locator('#pwaCustomerClose').click();
 await pwa.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await pwa.locator('#catalog .favorite-toggle[aria-pressed="false"]').waitFor({state:'visible'});
 assert.equal(issued,1,'linked account must not request another challenge');
 assert.equal(accepted,1);assert.equal(callStarted,1);assert.equal(lostVerifiedIdentity,true,'simulated network error after verification');assert.equal(lostFinalIdentity,true,'simulated network error after linking');assert.equal(enabledCount,1,'must not repeat completed account activation');
 // Telegram checkout is a separate acceptance path; no live orders or chat messages.
 await tg.locator('#v2Nav [data-v2-tab="cart"]').click();
 await tg.locator('#checkoutOverlay.open').waitFor({state:'visible'});
 await tg.locator('input[name="deliveryMethod"][value="pickup"]').click();
 await tg.locator('#orderComment').fill('Тестовая строка 1\nТестовая строка 2');
 await tg.locator('#checkoutForm button[type=submit]').click();
 await tg.waitForFunction(()=>window.__qaOrderLinks.length===1);
 await tg.locator('#checkoutOverlay').waitFor({state:'hidden'});
 assert.equal(await tg.locator('#orderConfirmedDialog').count(),0);
 assert.equal(telegramOrders.size,1,'lost server response must not duplicate order');
 assert.equal(telegramOrderRequests.length,2);
 assert.equal(telegramOrderRequests[0].id,telegramOrderRequests[1].id);
 const links=await tg.evaluate(()=>window.__qaOrderLinks);
 assert.equal(links.length,1);
 assert.equal(new URL(links[0]).pathname.toLowerCase(),shop==='minina'?'/mr11_mr':'/gagarin_parfume_shop');
 const draft=new URL(links[0]).searchParams.get('text');
 assert.match(draft,/000001/);assert.match(draft,/Test Aroma/);assert.match(draft,/30 мл/);assert.match(draft,/4[\s\u00a0\u202f]?500 ₽/);assert.match(draft,/Тестовая строка 1 Тестовая строка 2/);
 await wait(()=>!state.cart?.value?.cart?.one,'confirmed order clears synchronized cart');
 // Saved collections: create, restore after reload, open, edit and delete on both surfaces.
 for(const isTg of [true,false]){
  const page=await setup(isTg,true);
  await page.locator('#v2Nav [data-v2-tab="catalog"]').click();
  await page.locator('#catalog .add-btn').first().waitFor({state:'visible'});
  await page.locator('#scOpen').click();
  assert.equal(await page.locator('#scSave').isDisabled(),true);
  await page.locator('#scTitle').fill('QA подборка');
  await page.locator('#scList input[type=checkbox]').nth(0).check();
  await page.locator('#scList input[type=checkbox]').nth(1).check();
  await page.locator('#scSave').click();
  await page.locator('#scStatus').filter({hasText:'Подборка сохранена'}).waitFor();
  await page.locator('#scSave').click();
  await page.locator('#scSaved summary').click();
  assert.equal(await page.locator('#scSavedList .sc-saved-row').count(),1);
  await page.locator('#scClose').click();
  await page.reload({waitUntil:'domcontentloaded'});
  await page.locator('#v2Nav [data-v2-tab="catalog"]').click();
  await page.locator('#catalog .add-btn').first().waitFor({state:'visible'});
  await page.locator('#scOpen').click();
  await page.locator('#scSaved summary').click();
  await page.locator('#scSavedList .sc-saved-name').click();
  assert.equal(await page.locator('#scTitle').inputValue(),'QA подборка');
  await page.locator('#scTitle').fill('QA изменена');
  await page.locator('#scSave').click();
  await page.locator('#scSaved summary').click();
  await page.locator('#scSavedList').getByRole('button',{name:'Открыть',exact:true}).click();
  assert.equal(await page.locator('.section-head .section-title').textContent(),'QA изменена');
  await page.locator('#scExit').click();
  await page.locator('#scOpen').click();
  if(!await page.locator('#scSaved').evaluate(e=>e.open))await page.locator('#scSaved summary').click();
  await page.locator('#scSavedList').getByRole('button',{name:'Удалить QA изменена'}).click();
  assert.equal(await page.locator('#scSavedList .sc-saved-row').count(),0);
  await page.context().close();
 }
 assert.deepEqual(errors,[]);
 console.log(shop+': Telegram order retry, automatic Telegram chat handoff with full message, and saved collections on both surfaces passed (isolated fixtures)');
 console.log(shop+': unified verified-phone login without handoff, automatic favorite/cart/PVZ sync and isolated guest state (mock CRM)');
}finally{await browser.close();await new Promise(r=>server.close(r))}
