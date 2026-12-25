import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync(new URL('../admin.html',import.meta.url),'utf8');
const crmStart=html.indexOf("const base='https://perfume-crm.duckdns.org'");
const crmEnd=html.indexOf("el('mininaBotInspect').onclick=",crmStart);
const blockStart=html.indexOf("let pwaAdminTest=null,pwaAdminBusy=false;",crmStart);
const blockEnd=html.indexOf("db.auth.onAuthStateChange((event,session)=>{if(!session||session.user.id!==ADMIN){root.open=false;",blockStart);
const end=blockEnd>blockStart?blockEnd:html.indexOf("db.auth.onAuthStateChange((event,session)=>{if(!session||session.user.id!==ADMIN){pwaAdminReset();",blockStart);
assert.ok(crmStart<blockStart&&blockStart<end&&end<crmEnd,'SMS.RU handlers must be inside CRM closure');
assert.ok(html.indexOf("})();",end)<crmEnd);
const block=html.slice(blockStart,end);
const harness=new Function('assert',`
return (async()=>{
 const ids=['pwaTestDialBox','pwaTestDial','pwaTestBackup','pwaTestResult','pwaTestCheck','pwaTestStart','pwaTestPoll','pwaTestPhone'];
 const fields=Object.fromEntries(ids.map(id=>[id,{hidden:true,disabled:false,textContent:'',value:'',removeAttribute(key){delete this[key]}}]));
 const $=id=>fields[id];
 let shop='gagarin',requests=[];
 let fail=false;
 const api=async(action,extra,source)=>{requests.push({action,extra,source});if(fail)throw Error('CRM unavailable');if(action.endsWith('check_v1'))return {shop:source,ready:true};if(action.endsWith('start_v1'))return {shop:source,status:'pending',challenge:'opaque',dial:'+78000000000',expires_in:300};return {shop:source,status:'verified'};};
 ${block}
 await fields.pwaTestCheck.onclick();assert.match(fields.pwaTestResult.textContent,/ключ принят/);
 fields.pwaTestPhone.value='+79990000000';await fields.pwaTestStart.onclick();assert.equal(fields.pwaTestDial.href,'tel:+78000000000');assert.equal(fields.pwaTestDialBox.hidden,false);
 await fields.pwaTestPoll.onclick();assert.match(fields.pwaTestResult.textContent,/Тест пройден/);assert.equal(fields.pwaTestDialBox.hidden,true);
 shop='minina';await fields.pwaTestCheck.onclick();assert.equal(requests.at(-1).source,'minina');
 fail=true;await fields.pwaTestCheck.onclick();assert.match(fields.pwaTestResult.textContent,/CRM unavailable/);assert.equal(fields.pwaTestCheck.disabled,false);
})()
`);
await harness(assert);
console.log('SMS.RU admin handlers passed');
