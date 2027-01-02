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
const browser=await chromium.launch({...(process.env.CHROME_BIN?{executablePath:process.env.CHROME_BIN}:{channel:'chrome'}),headless:true,args:['--no-sandbox']});
try{
 const context=await browser.newContext({viewport:{width:390,height:844},isMobile:true,hasTouch:true,deviceScaleFactor:3,serviceWorkers:'block'});
 const page=await context.newPage(),errors=[],chatLinks=[];
 page.on('pageerror',e=>errors.push(e.message));page.on('dialog',d=>d.accept());
 await page.route('**/*',async route=>{
  const u=new URL(route.request().url());
  if(u.origin===origin)return route.continue();
  if(u.hostname==='t.me'&&route.request().isNavigationRequest()){chatLinks.push(u);return route.fulfill({status:204,body:''});}
  if(u.href.includes('cdn.jsdelivr.net/npm/@supabase/supabase-js'))return route.fulfill({contentType:'application/javascript',body:stub});
  if(u.origin==='https://perfume-crm.duckdns.org'&&u.pathname==='/api'){
   const headers={'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Allow-Headers':'Content-Type, Authorization'};
   if(route.request().method()==='OPTIONS')return route.fulfill({status:204,headers});
   const d=route.request().postDataJSON();requests.push(d);assert.equal(d.shop,shop);
   const send=(data,status=200)=>route.fulfill({status,contentType:'application/json',headers,body:JSON.stringify({shop,...data})});
   if(d.action==='config'){if(requests.filter(x=>x.action==='config').length===1)return send({error:'Temporary unavailable'},503);return send(config);}
   if(d.action==='pwa_pilot_start_v1'){assert.equal(d.phone,phone);assert.equal(d.accept,true);return send({status:'pending',challenge:'c'.repeat(43),dial:'+78000000000',expires_in:300});}
   if(d.action==='pwa_pilot_status_v1')return send({status:'verified',session_token:'s'.repeat(43)});
   if(d.action==='promo_quote'){assert.equal(d.promo,'BLIZKIE100');return send({promo:d.promo,amount:1000});}
   assert.equal(route.request().headers().authorization,'Bearer '+'s'.repeat(43));
   if(d.action==='pwa_pilot_identity_v1')return send({verifiedPhone:phone,profile,accountId});
   if(d.action==='pwa_pilot_profile_v1'){profile=d.profile;assert.equal(profile.birthDate,'2000-02-29');return send({verifiedPhone:phone,profile,accountId});}
   if(d.action==='pwa_pilot_order_v1'){
    assert.equal(d.phone.replace(/\D/g,''),'79991234567');assert.equal(d.city,'Москва');assert.equal(d.address,'Тестовый адрес 12');assert.equal(d.method,'ozon');assert.deepEqual(d.items,[{id:'one',qty:10}]);if(orders.length===0||orders[0].id===d.id){assert.equal(d.amount,1000);assert.equal(d.promo,'BLIZKIE100')}else{assert.equal(d.amount,1500);assert.equal(Object.hasOwn(d,'promo'),false,'new order must omit prior promo')}
    let o=orders.find(o=>o.id===d.id);if(!o){o={...d,orderNo:String(orders.length?orders.length+2:1).padStart(6,'0'),state:'new',detail:'Test Aroma · 10 мл',at:Date.now()};orders.push(o);}
    if(!lostResponse){lostResponse=true;return route.abort('failed');}
    return send({id:o.id,orderNo:o.orderNo,state:o.state});
   }
   if(d.action==='pwa_pilot_history_v1')return send({orders:[...orders,{id:'ready-order',orderNo:'000002',state:'ready',items:[],amount:1500,detail:'Готов к выдаче',at:Date.now(),method:'ozon'}]});
   if(d.action==='pwa_pilot_cancel_v1'){assert.equal(d.id,orders[0].id);assert.equal(d.reason,'Проверка отмены');orders[0].state='cancelled';orders[0].cancelReason=d.reason;return send({id:d.id,state:'cancelled'});}
   return send({error:'Unexpected '+d.action},400);
  }
  return route.abort();
 });
 await page.goto(origin+'/ios-test/',{waitUntil:'domcontentloaded'});
 // The transient error may resolve before DOMContentLoaded. Assert recovery and retry count below.
 await page.locator('#pwaReleaseBanner').filter({hasText:'Закрытое тестирование · Заказы поступают в магазин'}).waitFor({state:'visible',timeout:15000});
 assert.ok(requests.filter(x=>x.action==='config').length>=2,'automatic CRM reconnect after initial 503');
 await page.locator('#v2Nav [data-v2-tab="profile"]').click();await page.locator('#pwaCustomerStart').waitFor({state:'visible'});
 const field=page.locator('#pwaCustomerPhone');await field.focus();await field.press('End');await page.keyboard.type('89991234567');
 assert.equal(await field.inputValue(),'+7 (999) 123-45-67');
 // Backspace at a formatting mark and whole-number replacement.
 await field.fill('+7 (179)');await field.press('End');await field.press('Backspace');
 assert.equal((await field.inputValue()).replace(/\D/g,''),'717');
 await field.press('Backspace');assert.equal((await field.inputValue()).replace(/\D/g,''),'71');
 await field.fill('89991234567');assert.equal(await field.inputValue(),'+7 (999) 123-45-67');
 await field.evaluate(e=>e.setSelectionRange(5,6));await field.press('Backspace');
 assert.equal((await field.inputValue()).replace(/\D/g,'').length,10);
 await field.fill('+79991234567');assert.equal(await field.inputValue(),'+7 (999) 123-45-67');
 await page.locator('#pwaCustomerAccept').check();await page.locator('#pwaCustomerRemember').check();await page.locator('#pwaCustomerStart').click();
 await page.locator('#pwaCustomerProfilePanel').waitFor({state:'visible',timeout:15000});
 await page.locator('#pwaCustomerFirst').fill('Тест');await page.locator('#pwaCustomerLast').fill('Покупатель');
 const birth=page.locator('#pwaCustomerBirth');await birth.focus();await page.keyboard.type('29022000');assert.equal(await birth.inputValue(),'29.02.2000');
 await page.locator('#pwaCustomerProfileSave').click();await page.locator('#pwaCustomerAccountPanel').waitFor({state:'visible'});
 assert.equal(await page.locator('#pwaCustomerAccountName').textContent(),'Тест Покупатель');
 await page.locator('#pwaCustomerPoints').click();await page.locator('#pwaCustomerPointAdd').click();
 await page.locator('#pwaCustomerPointCity').fill('Москва');await page.locator('#pwaCustomerPointAddress').fill('Тестовый адрес 12');await page.locator('#pwaCustomerPointForm button[type=submit]').click();
 await page.locator('#pwaCustomerPointsList').getByText('Тестовый адрес 12').waitFor();
 await page.locator('#pwaCustomerPointsBack').click();await page.locator('#pwaCustomerClose').click();
 await page.locator('#v2Nav [data-v2-tab="catalog"]').click();await page.locator('#catalog .card-title').waitFor();
 await page.locator('#filterDetails > summary').click();await page.locator('button.attribute-search-trigger[aria-controls="filterBrandSuggestions"]').click();await page.locator('#filterBrandSearch').fill('кли');
 await page.locator('#filterBrandSuggestions [role=option]').filter({hasText:'Clive Christian'}).click();assert.equal(await page.locator('#filterBrand').inputValue(),'Clive Christian');
 await page.locator('#filterNotes').click();await page.locator('#noteSearch').fill('van');await page.locator('#noteList label').filter({hasText:'Ваниль'}).locator('input').check();
 await page.locator('#noteApply').click();await page.locator('#resetFilters').click();
 await page.locator('#catalog .add-btn').click();await page.locator('#v2Nav [data-v2-tab="cart"]').click();await page.locator('#checkoutOverlay.open').waitFor();
 await page.locator('label.delivery-option').filter({has:page.locator('input[value=ozon]')}).click();
 assert.equal(await page.locator('#ozonPhone').inputValue(),'+7 (999) 123-45-67');
 assert.equal(await page.locator('#ozonCity').inputValue(),'Москва');assert.equal(await page.locator('#ozonAddress').inputValue(),'Тестовый адрес 12');
 const pickup=page.locator('input[name=deliveryMethod][value=pickup]');
 assert.equal(await pickup.isEnabled(),true);
 await pickup.click();
 assert.equal(await pickup.isChecked(),true);
 await page.locator('#ozonFields').waitFor({state:'hidden'});
 await page.locator('#pickupNote').waitFor({state:'visible'});
 assert.equal(await page.locator('#ozonPhone').inputValue(),'+7 (999) 123-45-67');
 await page.locator('input[name=deliveryMethod][value=ozon]').click();
 await page.locator('#ozonFields').waitFor({state:'visible'});
 assert.equal(await page.locator('#ozonAddress').inputValue(),'Тестовый адрес 12');
 const basketRow=page.locator('#checkoutBasketRows [data-product-id="one"]');
 await basketRow.getByText('Test Aroma',{exact:true}).waitFor();
 await basketRow.locator('[data-basket-action=plus]').click();
 assert.equal((await page.locator('#checkoutFinalTotal').textContent()).replace(/\D/g,''),'3000');
 await basketRow.locator('[data-basket-action=minus]').click();
 assert.equal((await page.locator('#checkoutFinalTotal').textContent()).replace(/\D/g,''),'1500');
 await page.locator('#promoCode').fill('BLIZKIE100');await page.locator('#promoApply').click();
 await page.waitForFunction(()=>document.getElementById('promoStatus').textContent.includes('Промокод применён'));
 const submit=page.locator('#checkoutForm button[type=submit]');await submit.click();await page.locator('#checkoutError').waitFor({state:'visible'});
 await submit.click();
 await page.locator('#checkoutOverlay').waitFor({state:'hidden'});
 for(let i=0;i<40&&!chatLinks.length;i++)await new Promise(r=>setTimeout(r,100));
 assert.equal(chatLinks.length,1);assert.equal(chatLinks[0].pathname.toLowerCase(),shop==='minina'?'/mr11_mr':'/gagarin_parfume_shop');
 const draft=chatLinks[0].searchParams.get('text');assert.match(draft,/000001/);assert.match(draft,/Test Aroma/);assert.match(draft,/BLIZKIE100/);assert.match(draft,/Тестовый адрес 12/);
 await page.locator('#v2Nav [data-v2-tab="profile"]').click();
 await page.locator('#pwaCustomerOrders').click();
 await page.locator('#pwaCustomerHistoryPanel').waitFor({state:'visible'});
 const first=page.locator('#pwaCustomerHistory .pwa-order-card').filter({hasText:'000001'});await first.waitFor();
 assert.equal(orders.length,1);const submits=requests.filter(r=>r.action==='pwa_pilot_order_v1');assert.equal(submits.length,2);assert.equal(submits[0].id,submits[1].id);
 const ready=page.locator('#pwaCustomerHistory .pwa-order-card').filter({hasText:'000002'});assert.equal(await ready.getByRole('button',{name:'Отменить заказ'}).count(),0);
 await first.getByRole('button',{name:'Отменить заказ'}).click();await first.locator('textarea').fill('Проверка отмены');await first.getByRole('button',{name:'Подтвердить отмену'}).click();
 await page.locator('#pwaCustomerHistory .pwa-order-card').filter({hasText:'000001'}).getByText('Отменён',{exact:true}).waitFor();
 await page.locator('#pwaCustomerClose').click();
 assert.equal(await page.locator('#promoCode').inputValue(),'','promo cleared immediately after successful order');
 await page.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await page.locator('#catalog .add-btn').click();
 await page.locator('#v2Nav [data-v2-tab="cart"]').click();
 await page.locator('#checkoutOverlay.open').waitFor();
 await page.locator('input[name=deliveryMethod][value=ozon]').click();
 assert.equal(await page.locator('#promoCode').inputValue(),'');
 assert.equal(await page.locator('#checkoutPromoSaving').isVisible(),false);
 assert.equal((await page.locator('#checkoutFinalTotal').textContent()).replace(/\D/g,''),'1500');
 await page.locator('#checkoutForm button[type=submit]').click();
 await page.locator('#checkoutOverlay').waitFor({state:'hidden'});
 for(let i=0;i<40&&chatLinks.length<2;i++)await new Promise(r=>setTimeout(r,100));
 assert.equal(chatLinks.length,2);assert.doesNotMatch(chatLinks[1].searchParams.get('text'),/Промокод:/);
 assert.equal(orders.length,2);
 assert.notEqual(orders[0].id,orders[1].id);
 assert.equal(Object.hasOwn(orders[1],'promo'),false);
 assert.equal(orders[1].amount,1500);
 await page.reload({waitUntil:'domcontentloaded'});await page.locator('#v2Nav [data-v2-tab=profile]').click();await page.locator('#pwaCustomerAccountPanel').waitFor({state:'visible'});assert.equal(await page.locator('#pwaCustomerAccountName').textContent(),'Тест Покупатель');
 await page.locator('#pwaCustomerClose').click();
 await page.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await page.locator('#catalog .add-btn').click();
 await page.locator('#v2Nav [data-v2-tab="cart"]').click();
 await page.locator('#checkoutBasketRows [data-basket-action=remove]').click();
 await page.locator('#checkoutOverlay.open.empty-cart').waitFor({state:'visible'});
 assert.equal(await page.locator('#emptyCartTitle').textContent(),'Ваша корзина пуста');
 assert.equal(await page.locator('#checkoutForm').isVisible(),false);
 assert.equal(await page.locator('#v2NavCartCount').isVisible(),false);
 await page.locator('#emptyCartCatalog').click();
 await page.locator('#checkoutOverlay').waitFor({state:'hidden'});
 assert.equal(await page.locator('#v2Nav [data-v2-tab=catalog]').getAttribute('aria-current'),'page');
 assert.deepEqual(errors,[]);console.log(shop+': phone, date, profile, saved pickup point, bilingual filters, promo, authenticated checkout, automatic Telegram draft, idempotency, cancellation and session restoration passed (mock CRM; zero live calls/orders)');
}catch(e){console.error('Smoke error:',e.message); console.error('Open pages:',await Promise.all(browser.contexts().flatMap(c=>c.pages()).map(async p=>({url:p.url(),banner:await p.locator('#pwaReleaseBanner').evaluate(e=>({text:e.textContent,hidden:e.hidden,display:getComputedStyle(e).display})).catch(()=>null)}))));console.error('Requests:',requests.map(r=>r.action));throw e;}finally{await browser.close();await new Promise(r=>server.close(r));}
