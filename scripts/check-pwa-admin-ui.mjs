import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync(new URL('../admin.html',import.meta.url),'utf8');
const start=html.indexOf('function pwaAdminShop(){'),end=html.indexOf("el('pwaTestBuild').textContent=",start);
assert.ok(start>0&&end>start&&end<html.indexOf("const base='https://perfume-crm.duckdns.org'"),'handlers must initialize before CRM and POS modules');
const block=html.slice(start,end);
const harness=new Function('assert',String.raw`
return (async()=>{
 const ids=['pwaTestDialBox','pwaTestDial','pwaTestBackup','pwaTestResult','pwaTestCheck','pwaTestStart','pwaTestPoll','pwaTestPhone'];
 const fields=Object.fromEntries(ids.map(id=>[id,{hidden:true,disabled:false,textContent:'',value:'',removeAttribute(key){delete this[key]}}]));
 const el=id=>fields[id];
 let shop='gagarin',requests=[],fail=false;
 const document={querySelector:()=>({dataset:{store:shop}})},ADMIN='test-admin';
 const db={auth:{getSession:async()=>({data:{session:{user:{id:ADMIN},access_token:'fake'}}})}};
 const AbortController=class{abort(){}};
 const setTimeout=()=>0,clearTimeout=()=>{};
 const fetch=async(url,options)=>{let r=JSON.parse(options.body);requests.push(r);assert.equal(options.headers.Authorization,'Bearer fake');if(fail)throw Error('CRM unavailable');const d=r.action.endsWith('check_v1')?{shop:r.shop,ready:true}:r.action.endsWith('start_v1')?{shop:r.shop,status:'pending',challenge:'opaque',dial:'+78000000000',expires_in:300}:{shop:r.shop,status:'verified'};return {ok:true,json:async()=>d}};
 ${block}
 await fields.pwaTestCheck.onclick();assert.match(fields.pwaTestResult.textContent,/ключ принят/);
 fields.pwaTestPhone.value='+79990000000';await fields.pwaTestStart.onclick();assert.equal(fields.pwaTestDial.href,'tel:+78000000000');assert.equal(fields.pwaTestDialBox.hidden,false);
 await fields.pwaTestPoll.onclick();assert.match(fields.pwaTestResult.textContent,/Тест пройден/);assert.equal(fields.pwaTestDialBox.hidden,true);
 shop='minina';await fields.pwaTestCheck.onclick();assert.equal(requests.at(-1).shop,'minina');
 fail=true;await fields.pwaTestCheck.onclick();assert.match(fields.pwaTestResult.textContent,/CRM unavailable/);assert.equal(fields.pwaTestCheck.disabled,false);
})()
`);
await harness(assert);
console.log('Early SMS.RU admin handlers passed');
