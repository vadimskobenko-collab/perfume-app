import assert from 'node:assert/strict';
import {readFileSync,existsSync} from 'node:fs';
import {resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {chromium,devices} from 'playwright';
import {execFileSync} from 'node:child_process';
if(!process.env.PWA_RESUME){
 for(const mode of ['0','1'])execFileSync(process.execPath,[fileURLToPath(import.meta.url)],{stdio:'inherit',env:{...process.env,PWA_RESUME:mode}});
 process.exit(0);
}
const root=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const html=readFileSync(resolve(root,'index.html'),'utf8');
const shop=html.match(/const crmShop='(gagarin|minina)'/)[1];
const launch=process.env.CHROME_BIN?{executablePath:process.env.CHROME_BIN}:{};
const browser=await chromium.launch({...launch,headless:true,args:['--no-sandbox']});
const ctx=await browser.newContext({...devices['iPhone 13'],serviceWorkers:'block'});
const page=await ctx.newPage(),errors=[],requests=[];
const session='s'.repeat(43),challenge='a'.repeat(43);
let profile=null,orders=[],firstFailure=true;
page.on('pageerror',e=>errors.push(e.message));
try{
 await page.addInitScript(()=>{
  Object.defineProperty(navigator,'standalone',{value:true});
  const item={id:'11111111-1111-4111-8111-111111111111',name:'Тестовый аромат',name_ru:'',search_aliases:'',category:'Унисекс',description:'Тест',price_per_ml:150,is_active:true,week_slot:null,sort_order:1,product_images:[]};
  const query=table=>{const result={data:table==='products'?[item]:[],error:null};const chain=new Proxy({}, {get(t,k){if(k==='then')return (ok,fail)=>Promise.resolve(result).then(ok,fail);return ()=>chain}});return chain;};
  const db={from:query,rpc:async()=>({data:[],error:null}),storage:{from:()=>({getPublicUrl:()=>({data:{publicUrl:''}})})}};
  window.supabase={createClient:()=>db};window.GAGARIN_SUPABASE_URL='https://mock.invalid';window.GAGARIN_SUPABASE_PUBLISHABLE_KEY='test';window.MININA_SUPABASE_URL='https://mock.invalid';window.MININA_SUPABASE_PUBLISHABLE_KEY='test';
 });
 await page.route('**/*',async route=>{
  const url=new URL(route.request().url());
  if(url.hostname==='perfume-crm.duckdns.org'){
   let d={};try{d=route.request().postDataJSON()||{}}catch{}
   requests.push({body:d,auth:route.request().headers().authorization});
   let result={shop:d.shop};
   if(d.action==='config')Object.assign(result,{orders:true,samplesV1:true,sampleGiftV3:true,orderPhoneRequired:true,contacts:true,history:true,pwaServerV1:true,pwaStorageV1:true,policy:'https://perfume-crm.duckdns.org/policy/'+(shop==='minina'?'by_minina':'gagarin'),pwaCallV1:true,pwaAccountV1:true,pwaCheckoutV1:true,pwaPolicyVersion:'pwa-phone-v1-20261225'});
   else if(d.action==='pwa_call_start_v1')Object.assign(result,{status:'pending',challenge,dial:'+78000000000',expires_in:300});
   else if(d.action==='pwa_call_status_v1')Object.assign(result,{status:'verified',session_token:session});
   else if(d.action==='pwa_identity_v1')Object.assign(result,{verifiedPhone:'+79990000000',profile});
   else if(d.action==='pwa_profile_v1'){profile=d.profile;Object.assign(result,{verifiedPhone:'+79990000000',profile})}
   else if(d.action==='pwa_history_v1')result.orders=orders;
   else if(d.action==='pwa_order_v1'){
    if(firstFailure){firstFailure=false;return route.fulfill({status:503,contentType:'application/json',body:JSON.stringify({error:'Тестовый сбой соединения'})})}
    orders=[{id:d.id,orderNo:'000001',state:'new',detail:'Тестовый аромат: 10 мл',amount:d.amount,items:d.items,method:d.method}];
    Object.assign(result,{id:d.id,orderNo:'000001',state:'new'});
   }
   return route.fulfill({status:200,contentType:'application/json',body:JSON.stringify(result)});
  }
  if(url.hostname!=='pwa-test.invalid')return route.fulfill({status:200,body:''});
  if(url.pathname==='/index.html'||url.pathname==='/')return route.fulfill({status:200,contentType:'text/html; charset=utf-8',body:html});
  if(url.pathname.endsWith('/supabase-config.js'))return route.fulfill({status:200,contentType:'application/javascript',body:''});
  const path=resolve(root,'.'+url.pathname);
  if(path.startsWith(root+'/')&&existsSync(path)&&path.endsWith('.js'))return route.fulfill({status:200,contentType:'application/javascript',body:readFileSync(path)});
  if(path.startsWith(root+'/')&&existsSync(path)&&path.endsWith('.css'))return route.fulfill({status:200,contentType:'text/css',body:readFileSync(path)});
  return route.fulfill({status:404,body:''});
 });
 await page.goto('https://pwa-test.invalid/index.html',{waitUntil:'domcontentloaded'});
 await page.waitForFunction(()=>window.createPerfumePwaCustomer!==undefined);
 await page.waitForTimeout(500);
 await page.locator('#v2Nav [data-v2-tab="profile"]').click({timeout:15000});
 await page.locator('#pwaCustomerDialog').waitFor({state:'visible'});
 await page.locator('#pwaCustomerPhone').fill('+79990000000');
 await page.locator('#pwaCustomerStart').click();
 assert.equal(requests.some(r=>r.body.action==='pwa_call_start_v1'),false);
 await page.locator('#pwaPrivacy summary').click();
 assert.match(await page.locator('#pwaPrivacy').innerText(),/SMS.RU/);
 assert.equal(await page.locator('#pwaCustomerPolicy').getAttribute('href'),'https://perfume-crm.duckdns.org/policy/'+(shop==='minina'?'by_minina':'gagarin'));
 await page.locator('#pwaPrivacy summary').click();
 await page.locator('#pwaCustomerAccept').check();
 await page.locator('#pwaCustomerPhone').fill('1234567890');
 await page.locator('#pwaCustomerStart').click();
 assert.equal(requests.some(r=>r.body.action==='pwa_call_start_v1'),false);
 await page.locator('#pwaCustomerPhone').fill('+79990000000');
 await page.locator('#pwaCustomerStart').click();
 await page.locator('#pwaCustomerCallPanel').waitFor({state:'visible'});
 assert.equal(await page.locator('#pwaCustomerDial').getAttribute('href'),'tel:+78000000000');
 if(process.env.PWA_RESUME==='1'){
  await page.reload({waitUntil:'domcontentloaded'});
  await page.locator('#v2Nav [data-v2-tab="profile"]').click();
 }
 await page.locator('#pwaCustomerProfilePanel').waitFor({state:'visible',timeout:20000});
 assert.equal(requests.filter(r=>r.body.action==='pwa_call_start_v1').length,1);
 assert.equal(requests.find(r=>r.body.action==='pwa_call_status_v1').body.challenge,challenge);
 assert.equal(await page.evaluate(k=>sessionStorage.getItem(k),'perfume-pwa-session-v1:'+shop+':call'),null);
 await page.locator('#pwaCustomerFirst').fill('Test');
 await page.locator('#pwaCustomerLast').fill('Buyer');
 await page.locator('#pwaCustomerBirth').fill('01011990');
 await page.locator('#pwaCustomerProfileSave').click();
 await page.locator('#pwaCustomerAccountPanel').waitFor({state:'visible'});
 await page.locator('#pwaCustomerClose').click();
 await page.locator('#v2Nav [data-v2-tab="catalog"]').click();
 await page.locator('.card-title').filter({hasText:'Тестовый аромат'}).click({timeout:15000});
 await page.locator('#addModal').click();
 await page.locator('#checkout').click();
 await page.locator('#checkoutOverlay').waitFor({state:'visible'});
 const pickup=page.locator('input[name="deliveryMethod"][value="pickup"]');
 if(shop==='minina')assert.ok(!await pickup.count()||await pickup.isDisabled());
 else assert.equal(await pickup.isDisabled(),false);
 const radio=page.locator('input[name="deliveryMethod"][value="ozon"]');
 if(!await radio.isChecked())await radio.check({force:true});
 await page.locator('#ozonCity').fill('Москва');
 await page.locator('#ozonAddress').fill('Пункт выдачи, 1');
 await page.locator('#orderComment').fill('Тест');
 assert.equal(await page.locator('#ozonPhone').inputValue(),'+7 (999) 000-00-00');
 await page.locator('#checkoutForm button[type=submit]').click();
 await page.locator('#checkoutError').filter({hasText:'Тестовый сбой'}).waitFor({timeout:10000});
 await page.locator('#checkoutForm button[type=submit]').click();
 await page.locator('#pwaCustomerHistory').filter({hasText:'Заказ № 000001'}).waitFor({timeout:15000});
 const placed=requests.filter(r=>r.body.action==='pwa_order_v1');
 assert.equal(placed.length,2);
 assert.equal(placed[0].body.id,placed[1].body.id);
 assert.equal(placed[1].body.shop,shop);
 assert.equal(placed[1].body.address,'Пункт выдачи, 1');
 assert.equal(placed[1].body.amount,1500);
 assert.equal(placed[1].auth,'Bearer '+session);
 assert.ok(requests.every(r=>!r.body.shop||r.body.shop===shop));
 await page.locator('#pwaCustomerLogout').click();
 await page.locator('#pwaCustomerPhonePanel').waitFor({state:'visible'});
 assert.equal(await page.locator('#pwaCustomerAccept').isChecked(),false);
 assert.equal(await page.locator('#pwaCustomerPhone').inputValue(),'');
 assert.equal(await page.locator('#pwaCustomerFirst').inputValue(),'');
 console.log(shop+': actual mobile storefront sign-in, profile, checkout, retry and history passed with mocked APIs');
}catch(e){
 console.error('Page errors: '+errors.join('; '));
 console.error('Visible status: '+await page.locator('#pwaCustomerStatus').textContent().catch(()=>''));throw e;
}finally{await ctx.close();await browser.close()}
