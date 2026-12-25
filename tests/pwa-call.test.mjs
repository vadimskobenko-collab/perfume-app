import test from 'node:test';
import assert from 'node:assert/strict';
import {createCallLogin,normalizePhone} from '../assets/pwa-call-v1.mjs';
const token='a'.repeat(48), session='s'.repeat(48);
const pending={shop:'gagarin',status:'pending',challenge:token,dial:'+78000000000',backup_dial:'+74950000000',expires_in:300};
function setup(reply){
 let clock=10000, requests=[];
 const client=createCallLogin({shop:'gagarin',config:{shop:'gagarin',pwaCallV1:true},request:async r=>{requests.push(r);return reply(r)},now:()=>clock});
 return {client,requests,advance:ms=>clock+=ms};
}
test('normalizes Russian phone, rejects invalid input',()=>{
 assert.equal(normalizePhone('8 (999) 000-00-00'),'+79990000000');
 for(const v of ['123','+49123456789','text',''])assert.throws(()=>normalizePhone(v));
});
test('disabled by default and isolated shop config',async()=>{
 for(const config of [{},{shop:'minina',pwaCallV1:true}]){
  const c=createCallLogin({shop:'gagarin',config,request:async()=>{throw Error('unexpected network')}});
  await assert.rejects(c.start('+79990000000'),/недоступен/);
 }
});
test('call start and rate-limited poll; secret never in public state',async()=>{
 const {client,requests,advance}=setup(r=>r.action.endsWith('start_v1')?pending:{shop:'gagarin',status:'verified',session_token:session});
 let s=await client.start('89990000000');
 assert.equal(s.status,'pending');assert.equal(s.dial,'+78000000000');assert.equal(s.backupDial,'+74950000000');assert.equal(s.challenge,undefined);
 assert.equal(requests[0].phone,'+79990000000');assert.equal(requests[0].shop,'gagarin');
 await assert.rejects(client.start('89990000000'));
 await client.poll();assert.equal(requests.length,1);
 advance(3000);s=await client.poll();assert.equal(requests[1].challenge,token);assert.equal(s.status,'verified');assert.equal(s.session_token,undefined);assert.equal(client.getSession(),session);
 client.reset();assert.equal(client.getSession(),null);
});
test('rejects invalid provider dial and cross-shop response',async()=>{
 for(const data of [{...pending,dial:'javascript:alert(1)'},{...pending,shop:'minina'},{...pending,expires_in:301}]){
  const {client}=setup(()=>data);assert.equal((await client.start('89990000000')).status,'error');assert.equal(client.getSession(),null);
 }
});
test('expired challenge never polls or grants session',async()=>{
 const {client,advance,requests}=setup(()=>pending);await client.start('89990000000');advance(300001);
 assert.equal((await client.poll()).status,'expired');assert.equal(requests.length,1);assert.equal(client.getSession(),null);
});
test('unexpected verification response cannot authenticate',async()=>{
 const {client,advance}=setup(r=>r.action.endsWith('start_v1')?pending:{shop:'minina',status:'verified',session_token:session});
 await client.start('89990000000');advance(3000);assert.equal((await client.poll()).status,'pending');assert.equal(client.getSession(),null);
});
test('reset ignores late response',async()=>{
 let resolve;
 const c=createCallLogin({shop:'gagarin',config:{shop:'gagarin',pwaCallV1:true},request:()=>new Promise(r=>resolve=r)});
 const task=c.start('89990000000');c.reset();resolve(pending);await task;assert.equal(c.getState().status,'idle');assert.equal(c.getSession(),null);
});
