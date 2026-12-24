import test from 'node:test';
import assert from 'node:assert/strict';
import {createPwaAccount, normalizePhone} from '../assets/pwa-account-v1.mjs';
function setup(config={shop:'gagarin',pwaAccountV1:true,pwaCheckoutV1:true},token='verified-token'){
 const calls=[];
 const auth={signInWithOtp:async x=>(calls.push(x),{}),verifyOtp:async x=>(calls.push(x),{data:{session:{access_token:token}}}),getSession:async()=>({data:{session:token?{access_token:token}:null}}),signOut:async()=>({})};
 const api=createPwaAccount({shop:'gagarin',auth,config,request:async x=>(calls.push(x),{ok:true})});
 return {api,calls};
}
test('normalizes Russian telephone numbers',()=>{assert.equal(normalizePhone('8 (999) 123-45-67'),'+79991234567');assert.throws(()=>normalizePhone('abc79991234567'));assert.throws(()=>normalizePhone('123'));});
test('disabled and wrong-shop flags fail closed',async()=>{for(const cfg of [{},{shop:'minina',pwaAccountV1:true}]){const {api,calls}=setup(cfg);await assert.rejects(api.sendCode('89991234567','captcha'));assert.equal(calls.length,0);}});
test('captcha required before sending SMS',async()=>{const {api,calls}=setup();await assert.rejects(api.sendCode('89991234567'));assert.equal(calls.length,0);});
test('OTP verification requires pending request and six digits',async()=>{const {api,calls}=setup();await assert.rejects(api.verifyCode('123456'));await api.sendCode('89991234567','captcha');await assert.rejects(api.verifyCode('abc'));await api.verifyCode('123456');assert.equal(calls[2].body.action,'pwa_identity_v1');assert.equal(calls[2].headers.Authorization,'Bearer verified-token');});
test('cannot override shop or action in payload',async()=>{const {api,calls}=setup();await api.call('pwa_history_v1',{shop:'minina',action:'admin'});assert.deepEqual(calls[0].body,{shop:'gagarin',action:'pwa_history_v1'});});
test('no account session or checkout flag blocks request',async()=>{const a=setup(undefined,null);await assert.rejects(a.api.call('pwa_history_v1'));assert.equal(a.calls.length,0);const b=setup({shop:'gagarin',pwaAccountV1:true});await assert.rejects(b.api.call('pwa_order_v1'));assert.equal(b.calls.length,0);});
