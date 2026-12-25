import assert from 'node:assert/strict';
import {readFileSync,existsSync} from 'node:fs';
import {resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {chromium,devices} from 'playwright';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'..');
const html=readFileSync(resolve(root,'index.html'),'utf8');
const shop=html.match(/const crmShop='(gagarin|minina)'/)[1];
const browser=await chromium.launch({...process.env.CHROME_BIN?{executablePath:process.env.CHROME_BIN}:{},headless:true,args:['--no-sandbox']});
try {
 for(const mode of ['telegram','ios']){
 const ctx=await browser.newContext({...devices['iPhone 13'],serviceWorkers:'block'});
 const page=await ctx.newPage(),errors=[];
 page.on('pageerror',e=>errors.push(e.message));
 try{
 await page.addInitScript(mode=>{
  const item={id:'11111111-1111-4111-8111-111111111111',name:'Тестовый аромат',name_ru:'',search_aliases:'',category:'Унисекс',description:'Тест',price_per_ml:150,is_active:true,week_slot:null,sort_order:1,product_images:[]};
  const query=table=>{const result={data:table==='products'?[item,{...item,id:'22222222-2222-4222-8222-222222222222',name:'Tilia',name_ru:'',search_aliases:''}]:[],error:null};const chain=new Proxy({}, {get(t,k){if(k==='then')return (ok,fail)=>Promise.resolve(result).then(ok,fail);return ()=>chain}});return chain;};
  const db={from:query,rpc:async()=>({data:[],error:null}),storage:{from:()=>({getPublicUrl:()=>({data:{publicUrl:''}})})}};
  window.supabase={createClient:()=>db};window.GAGARIN_SUPABASE_URL='https://mock.invalid';window.GAGARIN_SUPABASE_PUBLISHABLE_KEY='test';window.MININA_SUPABASE_URL='https://mock.invalid';window.MININA_SUPABASE_PUBLISHABLE_KEY='test';
  if(mode==='telegram')window.Telegram={WebApp:{initData:'test',initDataUnsafe:{},ready(){},expand(){},onEvent(){},offEvent(){},isVersionAtLeast(){return false},setHeaderColor(){},setBackgroundColor(){},HapticFeedback:{impactOccurred(){},selectionChanged(){}},MainButton:{hide(){},show(){},setText(){},onClick(){},offClick(){}},BackButton:{hide(){},show(){},onClick(){},offClick(){}}}};
  else Object.defineProperty(navigator,'standalone',{value:true});
 },mode);
 await page.route('**/*',async route=>{
  const url=new URL(route.request().url());
  if(url.hostname==='perfume-crm.duckdns.org'){
   let d={};try{d=route.request().postDataJSON()||{}}catch{}
   return route.fulfill({status:200,contentType:'application/json',body:JSON.stringify({shop:d.shop,orders:true,samplesV1:true,sampleGiftV3:true,orderPhoneRequired:true,pwaCallV1:false,pwaAccountV1:false,pwaCheckoutV1:false})});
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
 await page.locator('#v2Nav [data-v2-tab="catalog"]').click({timeout:15000});
 const search=page.locator('#search'),card=page.locator('.card-title').filter({hasText:'Тестовый аромат'});
 await card.waitFor({state:'visible',timeout:15000});
 assert.equal(await search.getAttribute('enterkeyhint'),'search');
 await search.fill('Тили');
 const suggestions=page.locator('#searchSuggestions');
 await suggestions.locator('[role="option"]').filter({hasText:'Tilia'}).waitFor({state:'visible'});
 assert.equal(await suggestions.locator('[role="option"]').count(),1);
 await suggestions.locator('[role="option"]').click();
 assert.equal(await search.inputValue(),'Tilia');
 assert.equal(await search.evaluate(e=>document.activeElement===e),false);
 await page.locator('.card-title').filter({hasText:'Tilia'}).waitFor({state:'visible'});
 assert.equal(await page.locator('#ozonCitySuggestions,#ozonAddressSuggestions,#pcFirstNameSuggestions,#pcLastNameSuggestions,#pwaCustomerFirstSuggestions').count(),0);
 await search.fill('Тили');
 await search.press('ArrowDown');await search.press('Enter');
 assert.equal(await search.inputValue(),'Tilia');
 assert.equal(await suggestions.isVisible(),false);
 await search.fill('неттакогоаромата');
 await card.waitFor({state:'hidden'});
 await search.fill('Тестовый');
 await card.waitFor({state:'visible'});
 assert.equal(await search.evaluate(e=>document.activeElement===e),true);
 assert.equal(await search.evaluate(e=>{const ref=document.createElement('span');ref.style.color='var(--gold-dark)';e.parentElement.append(ref);const ok=getComputedStyle(e).caretColor===getComputedStyle(ref).color;ref.remove();return ok}),true);

 // Check every editable text field, including hidden/dynamically generated controls.
 const allFields=await page.evaluate(()=>{
  const selector='input:not([type]),input[type=text],input[type=search],input[type=tel],input[type=email],input[type=url],input[type=password],input[type=number],textarea,[contenteditable=true],[contenteditable=plaintext-only]';
  const probe=document.createElement('span');probe.style.color='var(--gold-dark)';document.body.append(probe);
  const expected=getComputedStyle(probe).color;probe.remove();
  const scratch=document.createElement('div');scratch.style.cssText='position:fixed;left:-10000px;top:0;';
  for(const type of ['text','tel','email','url','password','number','search']){const f=document.createElement('input');f.type=type;scratch.append(f)}
  scratch.append(document.createElement('textarea'));
  const ed=document.createElement('div');ed.contentEditable='true';scratch.append(ed);
  document.body.append(scratch);
  const results=[...document.querySelectorAll(selector)].map(e=>{const style=getComputedStyle(e);return {id:e.id||e.type||e.tagName,caret:style.caretColor,expected,ratio:parseFloat(style.lineHeight)/parseFloat(style.fontSize)}});
  scratch.remove();return results;
 });
 assert.ok(allFields.length>=20);
 for(const field of allFields){
  assert.equal(field.caret,field.expected,field.id+' caret color');
  assert.ok(field.ratio>=1.15&&field.ratio<=1.25,field.id+' text line height: '+field.ratio);
 }
 await search.evaluate(e=>e.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',isComposing:true,bubbles:true,cancelable:true})));
 assert.equal(await search.evaluate(e=>document.activeElement===e),true);
 await search.press('Enter');
 assert.equal(await search.evaluate(e=>document.activeElement===e),false);
 assert.equal(await search.inputValue(),'Тестовый');
 await card.waitFor({state:'visible'});
 await search.focus();
 await search.evaluate(e=>e.dispatchEvent(new Event('search',{bubbles:true})));
 assert.equal(await search.evaluate(e=>document.activeElement===e),false);
 await search.fill('');
 await search.evaluate(e=>e.dispatchEvent(new Event('search',{bubbles:true})));
 assert.equal(await search.evaluate(e=>document.activeElement===e),true);
 await card.waitFor({state:'visible'});
 console.log(shop+' / '+mode+': search results, Enter blur, native search event, IME and themed caret passed');
 }catch(e){console.error('Page errors: '+errors.join('; '));throw e}
 finally{await ctx.close()}
 }
}finally{await browser.close()}
