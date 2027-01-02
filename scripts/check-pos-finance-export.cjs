const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const context={window:{},TextEncoder,Uint8Array,Uint32Array,DataView,Blob,Date,console};
vm.createContext(context);vm.runInContext(fs.readFileSync('assets/pos-excel-v1.js','utf8'),context);
const data={report:{fixed_expenses:6000,net_profit:-5000,unknown_day:0},trend:[
 {day:'2027-01-01',revenue:0,cost:0,delivery:0,fixed_expenses:0,net_profit:0,incomplete:0,expenses:0},
 {day:'2027-01-02',revenue:1500,cost:500,delivery:0,fixed_expenses:6000,net_profit:-5000,incomplete:0,expenses:0}
],analytics:{items:[],pending_online:0},sales:[],stock:[],movements:[],stock_at:'2027-01-02T10:00:00Z'};
const zip=Buffer.from(context.window.PerfumePOSExcel.make(data,'gagarin','2027-01-01','2027-01-02'));
const entries={};let offset=0;
while(zip.readUInt32LE(offset)===0x04034b50){
 const method=zip.readUInt16LE(offset+8),size=zip.readUInt32LE(offset+18),nameSize=zip.readUInt16LE(offset+26),extra=zip.readUInt16LE(offset+28);
 assert.equal(method,0);const name=zip.subarray(offset+30,offset+30+nameSize).toString();const start=offset+30+nameSize+extra;
 entries[name]=zip.subarray(start,start+size).toString();offset=start+size;
}
const sheet=entries['xl/worksheets/sheet1.xml'];assert.ok(sheet);
assert.match(sheet,/<c r="E10"[^>]*><v>0<\/v><\/c>/);
assert.match(sheet,/<c r="E11"[^>]*><v>6000<\/v><\/c>/);
assert.match(sheet,/<c r="D6"[^>]*><f>SUM\(E10:E11\)<\/f><v>6000<\/v><\/c>/);
assert.ok(!sheet.includes('$B$6'));assert.ok(!sheet.includes('календарный'));
assert.match(sheet,/<c r="F11"[^>]*><f>[^<]+<\/f><v>-5000<\/v><\/c>/);
console.log('Finance XLSX: zero non-operating day, per-day configured rate, totals and recalculation agree');
const purchase=Buffer.from(context.window.PerfumePOSExcel.makePurchases([{
 name:'Fixture oil',rawUnit:'ml',unit:'мл',stock:0,buy:100,purchaseQty:40,purchaseUnit:'мл масла',oilMl:40,
 spiritMl:74.286,spiritCost:185.72,unitPrice:25,priceUnit:'g',oilCost:null,budget:null,
 priceSource:'Для бюджета нужна подтверждённая плотность масла'
}],'gagarin',30)).toString();
assert.ok(purchase.includes('<c r="L3"><v>40</v></c>'));
assert.ok(purchase.includes('<c r="R3"/>'),'unknown budget must be empty, not zero');
assert.ok(purchase.includes('<c r="Z3" t="inlineStr"><is><t xml:space="preserve">г</t></is></c>'));
assert.ok(purchase.includes('autoFilter ref="A2:Z3"'));
assert.ok(!purchase.includes('1 г/мл'));
console.log('Purchase XLSX: oil remains in ml, supplier price unit preserved, unconfirmed budget blank');
