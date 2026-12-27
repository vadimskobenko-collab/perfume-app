'use strict';
const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const {rebase,initial,empty,equal,create}=require('../assets/customer-sync-v1.js');
assert.deepEqual(rebase('favorites',['a'],['a','b'],['a','c']),['a','c','b']);
assert.deepEqual(rebase('favorites',['a','b'],['b'],['a','b','c']),['b','c']);
const b=empty('cart');b.cart={a:10};
const l={...b,cart:{a:20}};
const r={...b,cart:{a:10,b:30}};
assert.ok(equal(rebase('cart',b,l,r).cart,{a:20,b:30}));
assert.ok(equal(rebase('cart',b,empty('cart'),r).cart,{b:30}));
assert.equal(initial('cart',l,r).cart.a,20);
assert.equal(initial('cart',l,r).cart.b,30);
const p=(id)=>({id,city:'Москва',address:'Адрес '+id,phone:''});
assert.deepEqual(rebase('points',[p('a')],[p('a'),p('b')],[p('a'),p('c')]).map(p=>p.id),['a','b','c']);
assert.throws(()=>rebase('points',[],[p('a'),p('b'),p('c')],[p('d'),p('e'),p('f')]));
for(const path of ['index.html','ios-test/index.html']){
 const html=fs.readFileSync(path,'utf8');
 assert.equal((html.match(/customerSync=window\.createPerfumeCustomerSync/g)||[]).length,1,path);
 assert.ok(html.includes('assets/customer-sync-v1.js'),path);
 for(const m of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi)){
  if(/\bsrc\s*=/.test(m[1])||/type=["']application\/json/.test(m[1]))continue;
  if(m[2].trim())new vm.Script(m[2],{filename:path});
 }
}
new vm.Script(fs.readFileSync('ios-test/assets/pwa-customer-v2.js','utf8'));
(async()=>{
 let owner='a',state={favorites:['guest'],cart:empty('cart'),points:[]},remote={favorites:{revision:1,value:['server']}};
 let writes=0,linked=true,statusReads=0;
 const copy=v=>JSON.parse(JSON.stringify(v));
 const s=create({scope:()=>owner,available:()=>true,canRefresh:()=>true,snapshot:k=>copy(state[k]),apply:(k,v)=>state[k]=copy(v),request:async(a,x)=>{
  if(a==='customer_sync_status_v1'){statusReads++;return {linked}}
  if(a==='customer_sync_read_v1')return {linked,state:copy(remote)};
  if(a==='customer_sync_write_v1'){
   writes++;let old=remote[x.resource],rev=old?.revision||0;
   if(rev!==x.revision)return {conflict:true,revision:rev,value:old.value};
   remote[x.resource]={revision:rev+1,value:copy(x.value)};return {conflict:false,...remote[x.resource]};
  }
  throw Error(a);
 }});
 assert.equal(await s.refresh(),true);assert.equal(statusReads,0);assert.deepEqual(state.favorites,['server']);
 state.favorites.push('local');s.changed('favorites');
 remote.favorites={revision:2,value:['server','other']};
 await s.flush();assert.deepEqual(remote.favorites.value,['server','other','local']);assert.equal(writes,2);
 state.cart.cart={a:30};s.changed('cart');await s.flush();
 assert.deepEqual(remote.cart.value.cart,{a:30});
 let otherState={favorites:[],cart:empty('cart'),points:[]};
 const other=create({phoneAccount:true,scope:()=> 'other-device',available:()=>true,canRefresh:()=>true,snapshot:k=>copy(otherState[k]),apply:(k,v)=>otherState[k]=copy(v),request:async(a,x)=>a==='customer_sync_status_v1'?{linked:true}:{linked:true,state:copy(remote)}});
 await other.refresh();assert.deepEqual(otherState.cart.cart,{a:30});
 owner=null;await s.refresh();assert.deepEqual(state.favorites,['guest']);assert.equal(s.active(),false);
 console.log('Revision conflict, cart merge, point limits, guest isolation and all embedded scripts passed');
})().catch(e=>{console.error(e);process.exitCode=1});

// Price input eligibility: sale-only and packaging-only orders must not show a discount field.
for(const path of ['index.html','ios-test/index.html']){
 const html=require('node:fs').readFileSync(path,'utf8');
 const m=html.match(/function promoEligible\(\)\{[\s\S]*?\n\}/);if(!m)throw Error('Missing promoEligible in '+path);
 const check=new Function('products','cart','setOrder','sampleQty','isGiftPackaging','onSale',m[0]+';return promoEligible()');
 const products=[{id:'regular'},{id:'sale',sale:true},{id:'pack',pack:true}];
 const run=(cart,set=false,samples={})=>check(products,cart,set,p=>samples[p.id]||0,p=>!!p.pack,p=>!!p.sale);
 for(const [name,actual,expected] of [['empty',run({}),false],['sale',run({sale:10}),false],['pack',run({pack:1}),false],['mixed',run({sale:10,regular:10}),true],['set',run({},true),true],['regular sample',run({sale:20},false,{regular:1}),true]])if(actual!==expected)throw Error(path+' promo '+name);
}
console.log('Promo eligibility matrix passed for Telegram and iOS');
