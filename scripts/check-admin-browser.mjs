import assert from 'node:assert/strict';
import {readFileSync,existsSync} from 'node:fs';
import {resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {chromium,devices} from 'playwright';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const html=readFileSync(resolve(root,'admin.html'),'utf8');
const adminId=html.match(/const ADMIN='([^']+)'/)[1];
const launch=process.env.CHROME_BIN?{executablePath:process.env.CHROME_BIN}:{};
const browser=await chromium.launch({...launch,headless:true,args:['--no-sandbox']});
try {
 for(const mode of ['desktop','iphone']) for(const selected of ['gagarin','minina']){
  const ctx=await browser.newContext(mode==='iphone'?devices['iPhone 13']:{viewport:{width:1280,height:900}});
  const page=await ctx.newPage(), requests=[], errors=[], sdkRequests=[];
  const fallback=mode==='desktop';
  page.on('pageerror',e=>errors.push(e.message));
  // All auth, database and CRM traffic is simulated; no real user, orders or provider calls.
  await page.addInitScript(({id,fallback})=>{
   const session={user:{id,email:'test@example.invalid'},access_token:'test-only'};
   const result={data:[],error:null};
   const chain=new Proxy({}, {get(t,k){if(k==='then')return (ok,fail)=>Promise.resolve(result).then(ok,fail);return ()=>chain}});
   let loggedIn=!fallback;
   const db={auth:{getSession:async()=>({data:{session:loggedIn?session:null},error:null}),signInWithPassword:async()=>{loggedIn=true;return {data:{session},error:null}},onAuthStateChange:()=>({data:{subscription:{unsubscribe(){}}}}),signOut:async()=>({})},from:()=>chain,rpc:async()=>result,storage:{from:()=>({getPublicUrl:()=>({data:{publicUrl:''}})})},functions:{invoke:async()=>result}};
   window.__mockAdminSDK={createClient:()=>db};
   if(!fallback){window.supabase=window.__mockAdminSDK;window.GAGARIN_SUPABASE_URL='https://mock.invalid';window.GAGARIN_SUPABASE_PUBLISHABLE_KEY='test-only';}
  },{id:adminId,fallback});
  await page.route('**/*',async route=>{
   const url=new URL(route.request().url());
   if(url.hostname==='cdn.jsdelivr.net'&&url.pathname.includes('supabase-js')){sdkRequests.push('primary');return route.abort('failed');}
   if(url.hostname==='unpkg.com'&&url.pathname.includes('supabase-js')){sdkRequests.push('backup');return route.fulfill({status:200,contentType:'application/javascript',body:'window.supabase=window.__mockAdminSDK;'});}
   if(url.hostname==='perfume-crm.duckdns.org'){
    let r={};try{r=route.request().postDataJSON()||{}}catch{}
    requests.push(r);
    let response={shop:r.shop};
    if(r.action==='dashboard') response={people:[],orders:[],mail:false,shop:r.shop};
    else if(r.action==='pwa_call_admin_check_v1')response.ready=true;
    else if(r.action==='pwa_call_admin_start_v1')Object.assign(response,{status:'pending',challenge:'test-only',dial:'+78000000000',expires_in:300});
    else if(r.action==='pwa_call_admin_status_v1')response.status='verified';
    return route.fulfill({status:200,contentType:'application/json',body:JSON.stringify(response)});
   }
   if(url.hostname!=='admin-test.invalid')return route.fulfill({status:200,body:''});
   if(url.pathname==='/admin.html')return route.fulfill({status:200,contentType:'text/html; charset=utf-8',body:html});
   if(url.pathname==='/supabase-config.js')return route.fulfill({status:200,contentType:'application/javascript',body:''});
   const path=resolve(root,'.'+url.pathname);
   if(path.startsWith(root+'/')&&existsSync(path)&&path.endsWith('.js'))return route.fulfill({status:200,contentType:'application/javascript',body:readFileSync(path)});
   return route.fulfill({status:404,body:''});
  });
  await page.goto('https://admin-test.invalid/admin.html?diag=1',{waitUntil:'domcontentloaded'});
  try{
   await page.locator('#adminShopChooser').waitFor({state:'visible',timeout:10000});
   assert.equal(await page.locator('#loginPanel').isVisible(),false);
   assert.equal(await page.locator('#dashboard').isVisible(),false);
   assert.equal(requests.length,0);
   await page.locator('[data-entry-shop="'+selected+'"]').click({timeout:10000});
   if(fallback){
    await page.locator('#loginBtn').filter({hasText:'Войти'}).waitFor({state:'visible'});
    await page.locator('#mail').fill('test@example.invalid');await page.locator('#pass').fill('fixture-only');
    await page.locator('#loginBtn').click();
    assert.deepEqual(sdkRequests,['primary','backup']);
   }
   await page.locator('#dashboard').waitFor({state:'visible',timeout:15000});
   assert.equal(await page.locator('#adminShopChooser').isVisible(),false);
   assert.equal(await page.locator('#adminStores, [data-bn-shop]').count(),0);
   assert.equal(await page.locator('#adminStoreName').textContent(),selected==='minina'?'Perfume by Minina':'GAGARIN');
   await page.locator('[data-admin-section="banners"]').click();
   assert.match(await page.locator('#bnShopLink').getAttribute('href'),selected==='minina'?/Perfume-by-Minina/:/perfume-app/);
   await page.locator('[data-admin-section="bots"]').click({timeout:10000});
   await page.locator('#pwaTestCheck').click({timeout:10000});
   await page.locator('#pwaTestResult').filter({hasText:'ключ принят'}).waitFor({timeout:10000});
   assert.ok(requests.some(r=>r.action==='pwa_call_admin_check_v1'&&r.shop===selected));
   await page.locator('#pwaTestPhone').fill('+79990000000');
   await page.locator('#pwaTestStart').click();
   await page.locator('#pwaTestDialBox').waitFor({state:'visible'});
   assert.equal(await page.locator('#pwaTestDial').getAttribute('href'),'tel:+78000000000');
   await page.locator('#pwaTestPoll').click();
   await page.locator('#pwaTestResult').filter({hasText:'Тест пройден'}).waitFor({timeout:10000});
   assert.equal(await page.locator('#pwaTestDialBox').isVisible(),false);
   assert.ok(requests.every(r=>!r.shop||r.shop===selected),'No cross-shop CRM requests');
   await page.locator('[data-admin-workspace="cashier"]').click();
   await page.locator('#adminPOS').waitFor({state:'visible'});
   assert.equal(await page.locator('#posWorkspaceHeading').textContent(),'Кассир');
   assert.equal(await page.locator('[data-pos-tab="orders"]').isVisible(),true);
   assert.equal(await page.locator('[data-pos-tab="stock"]').isVisible(),false);
   await page.locator('[data-pos-tab="sale"]').click();
   assert.equal(await page.locator('#posPay').isVisible(),true);
   assert.equal(await page.locator('#posMainCash').isVisible(),false);
   assert.equal(await page.locator('#posWeeklyPayout').isVisible(),false);
   await page.locator('[data-pos-tab="orders"]').click();
   assert.equal(await page.locator('[data-pos-pane="orders"]').isVisible(),true);
   await page.locator('[data-admin-workspace="warehouse"]').click();
   assert.equal(await page.locator('#posWorkspaceHeading').textContent(),'Склад');
   assert.equal(await page.locator('[data-pos-pane="stock"]').isVisible(),true);
   for(const name of ['mix','purchases','weeklybuy','assortment','movements'])assert.equal(await page.locator('[data-pos-tab="'+name+'"]').isVisible(),true);
   assert.equal(await page.locator('[data-pos-tab="orders"]').isVisible(),false);
   await page.locator('[data-admin-workspace="finance"]').click();
   assert.equal(await page.locator('#posWorkspaceHeading').textContent(),'Финансы');
   for(const name of ['finance','payouts','journal'])assert.equal(await page.locator('[data-pos-tab="'+name+'"]').isVisible(),true);
   await page.locator('[data-pos-tab="payouts"]').click();
   assert.equal(await page.locator('#posWeeklyPayout').isVisible(),true);
   await page.locator('[data-admin-workspace="store"]').click();
   assert.equal(await page.locator('#adminPOS').isVisible(),false);
   assert.equal(await page.locator('#adminSections [data-admin-section="orders"]').isVisible(),true);
   console.log(mode+' / '+selected+': entry selection, fixed store and SMS.RU clicks passed (mocked network)');
  }catch(e){console.error(mode+' page errors: '+errors.join('; '));console.error('UI diagnostics: '+await page.locator('#adminDiag').textContent().catch(()=>''));throw e}
  finally{await ctx.close()}
 }
}finally{await browser.close()}
