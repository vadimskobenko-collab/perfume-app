const assert=require('node:assert/strict');
const fs=require('node:fs');
const html=fs.readFileSync('admin.html','utf8');
const code=html.match(/function mixCalculate\([^\n]+/)[0];
const calculate=new Function(code+';return mixCalculate')();
for(const [oil,concentration,density,oilDensity] of [[50,35,.81,1],[150,35,.79,.92],[12.35,27.5,.805,.98],[1,100,.81,1]]){
 const r=calculate(oil,concentration,density,oilDensity);
 assert.ok(Math.abs(r.total-oil/(concentration/100))<1e-10);
 assert.ok(Math.abs(r.alcohol-(r.total-oil))<1e-10);
 assert.ok(Math.abs(r.grams-r.alcohol*density)<1e-10);
 assert.ok(Math.abs(r.weight-(oil*oilDensity+r.grams))<1e-10);
}
assert.equal(calculate(0,35,.81),null);assert.equal(calculate(50,0,.81),null);
console.log('Mixing precision: fractional ml/g and variable concentration preserve the formula');
