import assert from 'node:assert/strict';
import {readFileSync,readdirSync} from 'node:fs';
import {randomUUID} from 'node:crypto';
import {PGlite} from '@electric-sql/pglite';

// Real PostgreSQL functions in a local WASM database. No network or production data.
const db=new PGlite();
const owner='790e859f-04ee-414c-8743-f32fa3c7f532';
const sku='00000000-0000-4000-8000-000000000001';
await db.exec(readFileSync(new URL('./baseline.sql',import.meta.url),'utf8'));
if(!process.argv.includes('--baseline')) {
 const dir=new URL('../../supabase/migrations/',import.meta.url);
 for(const name of readdirSync(dir).filter(n=>/_pos_(operating_day_expenses|mixing_precision)\.sql$/.test(n)).sort()) await db.exec(readFileSync(new URL(name,dir),'utf8'));
}
await db.exec(`select set_config('request.jwt.claim.sub','${owner}',false);
 insert into perfume_pos.receipt_counters values ('gagarin','retail',0),('gagarin','online',0),('minina','retail',0),('minina','online',0);
 insert into public.products(id,name,category,price_per_ml) values ('${sku}','Isolated fixture','Унисекс',150);`);
const today=(await db.query("select (now() at time zone 'Europe/Moscow')::date::text as day")).rows[0].day;
const yesterday=(await db.query("select ((now() at time zone 'Europe/Moscow')::date-1)::text as day")).rows[0].day;
const rpc=async(name,args)=> (await db.query(`select public.${name}(${args.map((_,i)=>'$'+(i+1)).join(',')}) as value`,args)).rows[0].value;
const pos=(shop,action,data={})=>rpc('perfume_pos_v1',[shop,action,data]);
const report=(shop,from=today,to=today)=>rpc('perfume_pos_report_v1',[shop,from,to]);
const state=shop=>pos(shop,'state');
const rate=(shop,action='state',data={})=>rpc('perfume_pos_expense_rate_v1',[shop,action,data]);
const open=(shop,day=today,cash=10000)=>pos(shop,'open',{cash,day});
const qty=async(shop,key)=>Number((await state(shop)).stock.find(s=>s.sku===key)?.qty||0);
async function seed(shop){
 await db.query('select perfume_pos.set_shop_recipe_v1($1,$2,100,10,$3)',[shop,sku,{kind:'isolated test'}]);
 await pos(shop,'receipt',{sku,qty:100,request_id:randomUUID(),reason:'Isolated test'});
 await pos(shop,'receipt',{sku:'bottle:10',qty:10,total_cost:500,request_id:randomUUID(),reason:'Isolated test'});
}
const saleData=shift=>({shift_id:shift,request_id:randomUUID(),payment:'cash',lines:[{sku,qty:10,price:150},{sku:'bottle:10',qty:1,price:0}]});
let passed=0,failed=0;
async function test(name,fn){
 await db.exec('begin');
 try{await fn();passed++;console.log('PASS '+name);}catch(e){failed++;console.log('FAIL '+name+': '+e.message);}
 finally{await db.exec('rollback');}
}
for(const shop of ['gagarin','minina']){
 await test(shop+' no operating days = no fixed expenses',async()=>{const r=await report(shop,yesterday,today);assert.equal(r.fixed_expenses,0);assert.equal(r.net_profit,0);});
 await test(shop+' daily report no operating day',async()=>{const r=await rpc('perfume_pos_online_v1',[shop,'report',{day:today}]);assert.equal(r.fixed_expenses,0);assert.equal(r.net_profit,0);});
 await test(shop+' graph agrees with empty report',async()=>{const t=await rpc('perfume_pos_finance_trend_v1',[shop,yesterday,today]);assert.equal(t.length,2);assert.ok(t.every(x=>x.fixed_expenses===0&&x.net_profit===0));});
 await test(shop+' rejects unapproved identity',async()=>{await db.query("select set_config('request.jwt.claim.sub',$1,true)",[randomUUID()]);await assert.rejects(()=>state(shop),/Access denied/);});
 await test(shop+' repeated open cannot create second shift',async()=>{await open(shop);await assert.rejects(()=>open(shop),/already open/);});
 await test(shop+' retail sale and retry post stock and cash once',async()=>{
  await seed(shop);const sh=await open(shop),data=saleData(sh.id);const s=await pos(shop,'sale',data),retry=await pos(shop,'sale',data);
  assert.equal(s.total,1500);assert.equal(s.cost,150);assert.equal(retry.id,s.id);assert.equal(retry.duplicate,true);
  assert.equal(await qty(shop,sku),90);assert.equal(await qty(shop,'bottle:10'),9);
  assert.equal((await state(shop)).cash_account.expected,11500);
  const r=await report(shop);assert.equal(r.retail.cost,150);assert.equal(r.net_profit,-4150);
 });
 await test(shop+' insufficient stock rolls back entire sale',async()=>{
  await seed(shop);const sh=await open(shop),data=saleData(sh.id);data.lines[1].qty=11;
  await db.exec('savepoint sale_failure');await assert.rejects(()=>pos(shop,'sale',data),/quantity/);await db.exec('rollback to savepoint sale_failure');assert.equal(await qty(shop,sku),100);assert.equal(await qty(shop,'bottle:10'),10);assert.equal((await state(shop)).cash_account.expected,10000);assert.equal((await report(shop)).retail.count,0);
 });
 await test(shop+' zero revenue still carries cost',async()=>{await seed(shop);const sh=await open(shop),data=saleData(sh.id);data.lines[0].price=0;const r=await pos(shop,'sale',data);assert.equal(r.total,0);assert.equal(r.cost,150);assert.equal((await report(shop)).retail.cost,150);});
 await test(shop+' refund retry restores money and historic cost once',async()=>{
  await seed(shop);const sh=await open(shop),sale=await pos(shop,'sale',saleData(sh.id));
  await db.query('select perfume_pos.set_shop_recipe_v1($1,$2,100,20,$3)',[shop,sku,{kind:'later batch'}]);
  const before=await report(shop);assert.equal(before.retail.cost,150);
  const data={shift_id:sh.id,sale_id:sale.id,request_id:randomUUID(),reason:'Fixture refund',restock:[sku,'bottle:10']};
  const a=await pos(shop,'refund',data);await pos(shop,'refund',data);assert.equal(a.restored_cost,150);assert.equal(await qty(shop,sku),100);assert.equal((await state(shop)).cash_account.expected,10000);assert.equal((await report(shop)).retail.total,0);
 });
 await test(shop+' online completion posts once and records cost',async()=>{
  await seed(shop);await open(shop);const id=randomUUID();
  const order={id,orderNo:'fixture',state:'new',amount:1500,created_ms:Date.now()};
  await rpc('perfume_pos_online_v1',[shop,'confirmed',{order}]);
  await rpc('perfume_pos_online_stock_v1',[shop,'save',{id,lines:[{sku,qty:10},{sku:'bottle:10',qty:1}]}]);
  await rpc('perfume_pos_online_v1',[shop,'payment',{id,payment:'cash'}]);
  await rpc('perfume_pos_online_v1',[shop,'delivery',{id,delivery_cost:0}]);
  const done={...order,state:'done',previous:'new'};
  await rpc('perfume_pos_online_v1',[shop,'confirmed',{order:done}]);await rpc('perfume_pos_online_v1',[shop,'confirmed',{order:done}]);
  assert.equal(await qty(shop,sku),90);assert.equal(await qty(shop,'bottle:10'),9);const r=await report(shop);assert.equal(r.online.total,1500);assert.equal(r.online_product_cost,150);assert.equal(r.online_stock_pending,0);
 });
 await test(shop+' fractional mixing volume, cost and retry',async()=>{
  const data={sku,request_id:randomUUID(),qty:142.857,weight:125.214,oil_ml:50,oil_density:1,alcohol_density:0.81,concentration:35,oil_quote:{rule:'manual',unit:'g',price:25,factory:'Fixture',quality:'Fixture'}};
  const a=await rpc('perfume_pos_mix_receipt_v1',[shop,data]);const b=await rpc('perfume_pos_mix_receipt_v1',[shop,data]);
  assert.equal(a.total_cost,1482.14);assert.equal(b.duplicate,true);assert.equal(await qty(shop,sku),142.857);
  const batch=(await db.query('select alcohol_ml,alcohol_g from perfume_pos.mixing_batches_v1 where shop=$1',[shop])).rows[0];assert.ok(Math.abs(Number(batch.alcohol_ml)-92.857)<0.001);assert.ok(Math.abs(Number(batch.alcohol_g)-75.214)<0.001);
 });
 await test(shop+' cash and SBP stay separate',async()=>{await seed(shop);const sh=await open(shop),data=saleData(sh.id);data.payment='sbp';await pos(shop,'sale',data);const s=await state(shop);assert.equal(s.cash_account.expected,10000);assert.equal(s.main_cash.sbp,1500);});
 await test(shop+' closed/reopened same operating day charged once',async()=>{const a=await open(shop);await pos(shop,'close',{shift_id:a.id,cash:10000});await open(shop);const r=await report(shop);assert.equal(r.fixed_expenses,5500);const t=await rpc('perfume_pos_finance_trend_v1',[shop,yesterday,today]);assert.equal(t.reduce((sum,x)=>sum+x.fixed_expenses,0),5500);});
 await test(shop+' cash withdrawal retry and purchase profit classification',async()=>{const sh=await open(shop);const d={shift_id:sh.id,request_id:randomUUID(),amount:1000,reason:'Fixture purchase',category:'purchase'};await pos(shop,'cash_out',d);await pos(shop,'cash_out',d);assert.equal((await state(shop)).cash_account.expected,9000);assert.equal((await report(shop)).expenses,0);});
 await test(shop+' inventory adjustment is idempotent',async()=>{await seed(shop);const st=(await state(shop)).stock.find(x=>x.sku===sku);const d={request_id:randomUUID(),reason:'Fixture inventory',lines:[{sku,expected_qty:100,actual_qty:98,expected_updated_at:st.updated_at}]};const a=await rpc('perfume_pos_inventory_v1',[shop,'commit',d]);await rpc('perfume_pos_inventory_v1',[shop,'commit',d]);assert.equal(a.shortage,20);assert.equal(await qty(shop,sku),98);});
}
await test('stores keep cash and stock isolated',async()=>{await seed('gagarin');await seed('minina');const sh=await open('gagarin');await pos('gagarin','sale',saleData(sh.id));assert.equal(await qty('minina',sku),100);assert.equal((await state('minina')).main_cash.total,0);});
await test('daily expense configuration independent and historical',async()=>{
 const a=await open('gagarin',yesterday);await pos('gagarin','close',{shift_id:a.id,cash:10000});await open('gagarin');await open('minina');
 const g=await rate('gagarin');const updated=await rate('gagarin','save',{amount:6000,expected_updated_at:g.updated_at});assert.equal(updated.amount,6000);
 assert.equal((await report('gagarin',yesterday,today)).fixed_expenses,11500);assert.equal((await report('minina')).fixed_expenses,5500);
 const trend=await rpc('perfume_pos_finance_trend_v1',['gagarin',yesterday,today]);assert.deepEqual(trend.map(x=>x.fixed_expenses),[5500,6000]);
 const exp=await rpc('perfume_pos_export_v1',['gagarin',yesterday,today]);assert.equal(exp.report.fixed_expenses,exp.trend.reduce((s,x)=>s+x.fixed_expenses,0));
});
await test('expense setting rejects stale update',async()=>{await rate('gagarin','save',{amount:6000,expected_updated_at:null});await assert.rejects(()=>rate('gagarin','save',{amount:7000,expected_updated_at:null}),/изменилась/);});
await test('weekly payout uses operating days',async()=>{const monday=(await db.query("select date_trunc('week',now() at time zone 'Europe/Moscow')::date::text as d")).rows[0].d;const r=await rpc('perfume_pos_weekly_payout_v1',['minina','state',monday]);assert.equal(r.fixed_expenses,0);assert.equal(r.net_profit,0);});
console.log(JSON.stringify({passed,failed,mode:process.argv.includes('--baseline')?'production baseline':'patched'},null,2));
await db.close();
if(failed)process.exitCode=1;
