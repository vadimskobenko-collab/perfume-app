import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
const [owner,repo]=process.env.GITHUB_REPOSITORY.split('/');
const origin='https://'+owner+'.github.io',base=origin+'/'+repo+'/ios-test/';
const shop=repo==='perfume-app'?'gagarin':'minina',brand=shop==='gagarin'?'GAGARIN':'MININA';
const paths=['index.html','assets/pwa-customer-v2.js','assets/pwa-push-v1.js','sw.js','manifest.webmanifest','install.html','account.html','assets/pwa-install.js','../index.html','../assets/customer-sync-v1.js'];
let published=false,last='';
for(let attempt=1;attempt<=10&&!published;attempt++){
 try{
  for(const path of paths){
   const r=await fetch(base+path+'?verify='+process.env.GITHUB_SHA,{cache:'no-store',signal:AbortSignal.timeout(12000)});
   assert.equal(r.status,200,path);
   const live=await r.text(),source=await readFile('ios-test/'+path,'utf8');
   assert.ok(live===source,path+' has not been published at this revision');
  }
  published=true;
 }catch(e){last=e.message;console.log('Pages verification '+attempt+': '+last);if(attempt<10)await new Promise(r=>setTimeout(r,10000));}
}
assert.ok(published,last);
const manifest=JSON.parse(await readFile('ios-test/manifest.webmanifest','utf8'));
assert.equal(manifest.name,shop==='gagarin'?'Gagarin Perfume':'Perfume by MININA');assert.equal(manifest.display,'standalone');assert.equal(manifest.start_url,'./');
for(const icon of manifest.icons){const r=await fetch(new URL(icon.src,base),{signal:AbortSignal.timeout(12000)});assert.equal(r.status,200);assert.ok(r.headers.get('content-type')?.includes('image/png'));}
const api='https://perfume-crm.duckdns.org/api';
const pre=await fetch(api,{method:'OPTIONS',headers:{Origin:origin,'Access-Control-Request-Method':'POST','Access-Control-Request-Headers':'authorization,content-type'},signal:AbortSignal.timeout(12000)});
assert.ok(pre.ok,'CRM preflight');assert.ok([origin,'*'].includes(pre.headers.get('access-control-allow-origin')));
const allow=pre.headers.get('access-control-allow-headers')?.toLowerCase()||'';assert.ok(allow.includes('authorization')&&allow.includes('content-type'),'CRM must accept auth and JSON headers');
const r=await fetch(api,{method:'POST',headers:{Origin:origin,'Content-Type':'application/json'},body:JSON.stringify({action:'config',shop}),signal:AbortSignal.timeout(12000)});
assert.ok(r.ok,'CRM config');assert.ok([origin,'*'].includes(r.headers.get('access-control-allow-origin')));
const c=await r.json();assert.equal(c.shop,shop);assert.equal(c.orders,true);for(const flag of ['pwaServerV1','pwaStorageV1','pwaCallV1','pwaAccountV1','pwaCheckoutV1'])assert.equal(c[flag],true,'Public iOS capability '+flag);assert.equal(c.pwaPolicyVersion,'pwa-phone-v1-20261225');assert.equal(c.policy,'https://perfume-crm.duckdns.org/policy/'+(shop==='minina'?'by_minina':'gagarin'));
const policy=await fetch(c.policy,{signal:AbortSignal.timeout(12000)});assert.ok(policy.ok,'privacy policy');
console.log(brand+': live Telegram and iOS Pages files match checked-out revision; manifest/icons, HTTPS CRM, CORS and policy endpoint verified. Public orders '+(c.pwaCheckoutV1?'enabled':'still closed')+'. No customer data or orders accessed.');

const pushApi='https://lsfvqgbcgykyyrdbgdtn.supabase.co/functions/v1/perfume-web-push';
const pr=await fetch(pushApi,{method:'POST',headers:{Origin:origin,'Content-Type':'application/json'},body:JSON.stringify({shop,action:'config'}),signal:AbortSignal.timeout(25000)});assert.ok(pr.ok,'Push config HTTP '+pr.status);const pc=await pr.json();assert.equal(pc.shop,shop);assert.match(pc.publicKey,/^[A-Za-z0-9_-]{87}$/);const denied=await fetch(pushApi,{method:'POST',headers:{Origin:origin,'Content-Type':'application/json'},body:JSON.stringify({shop,action:'count'}),signal:AbortSignal.timeout(12000)});assert.ok([401,403].includes(denied.status),'Push admin protection');console.log(brand+': push public key, shop scope and unauthorized admin rejection verified. No notifications sent.');
