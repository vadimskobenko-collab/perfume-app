import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync(new URL('../admin.html',import.meta.url),'utf8');
const names=['mixNormalize','mixEligibleProducts','mixMatchingProducts','mixCloseSearch','mixShowSearch','mixChooseProduct','mixSearchInput','mixOptions'],code=names.map(n=>{const l=html.split('\n').find(x=>x.startsWith('function '+n+'('));assert.ok(l,n);return l}).join('\n');
new Function('assert',code+`
const products=[{id:'p',name:'Tilia',name_ru:'Тилия',is_active:true,filterMeta:{brand:'Marc-Antoine Barrois'}},{id:'q',name:'Stellar Time',is_active:true},{id:'x',name:'Tilia inactive',is_active:false},{id:'gift',name:'Gift',is_active:true,category:'Подарочная упаковка'}];
function element(){return {value:'',hidden:true,children:[],textContent:'',replaceChildren(...args){this.children=args;this.value=''},append(x){this.children.push(x)}}}
const fields=Object.fromEntries(['mixProduct','mixProductSearch','mixSearchResults'].map(id=>[id,element()])),$=id=>fields[id],Option=function(text,value){this.text=text;this.value=value},document={createElement:element};
let mixBusy=false,mixPending=null,mixLoading=false,selected=0;const mixFresh=()=>true,mixSelectProduct=()=>{selected++};
mixOptions();assert.equal($('mixProduct').children.length,3);assert.equal(mixMatchingProducts('Тилия')[0].id,'p');assert.equal(mixMatchingProducts('Marc Antoine').length,1);assert.equal(mixMatchingProducts('Gift').length,0);
$('mixProductSearch').value='til';mixSearchInput();assert.equal($('mixSearchResults').hidden,false);assert.equal($('mixSearchResults').children.length,1);$('mixSearchResults').children[0].onclick();assert.equal($('mixProduct').value,'p');assert.equal($('mixProductSearch').value,'Tilia');assert.equal($('mixSearchResults').hidden,true);assert.equal(selected,1);
mixOptions();assert.equal($('mixProduct').value,'p');
$('mixProductSearch').value='stell';mixSearchInput();assert.equal($('mixProduct').value,'');assert.equal(selected,2);$('mixSearchResults').children[0].onclick();assert.equal($('mixProduct').value,'q');assert.equal(selected,3);
mixPending={};mixChooseProduct('p');assert.equal($('mixProduct').value,'q');mixPending=null;
$('mixProductSearch').value='nonexistent';mixSearchInput();assert.equal($('mixProduct').value,'');assert.equal($('mixSearchResults').children[0].textContent.includes('Ничего не найдено'),true);
`)(assert);
for(const id of ['mixShop','mixProduct','mixProductSearch','mixSearchResults','mixVariantFields','mixSupplierDetails','mixSupplierLabel','mixRefreshPrices','mixNextHint'])assert.equal((html.match(new RegExp('id="'+id+'"','g'))||[]).length,1,id);
assert.ok(/<select id="mixProduct" hidden/.test(html));assert.ok(/<div id="mixSupplierCard" hidden/.test(html));assert.ok(/<details id="mixSupplierDetails"/.test(html));
console.log('Mixing search UX regression: PASS');
