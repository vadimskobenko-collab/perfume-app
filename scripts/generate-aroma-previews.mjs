import fs from 'node:fs/promises';
import vm from 'node:vm';
import path from 'node:path';
import {execFileSync} from 'node:child_process';
import os from 'node:os';

const shop=process.argv[2];
if(!['gagarin','minina'].includes(shop)) throw Error('Specify gagarin or minina');
const minina=shop==='minina';
const brand=minina?'Perfume by Minina':'GAGARIN PARFUM';
const base='https://vadimskobenko-collab.github.io/'+(minina?'Perfume-by-Minina':'perfume-app')+'/';
const context=vm.createContext({window:{}});
if(minina) vm.runInContext(await fs.readFile('store-config.js','utf8'),context);
vm.runInContext(await fs.readFile('supabase-config.js','utf8'),context);
const prefix=minina?'MININA':'GAGARIN';
const supabase=new URL(context.window[prefix+'_SUPABASE_URL']);
const key=context.window[prefix+'_SUPABASE_PUBLISHABLE_KEY'];
if(supabase.protocol!=='https:'||!key||key.startsWith('sb_secret_')) throw Error('Public Supabase configuration required');
const headers={apikey:key};
if(key.startsWith('eyJ')) {
 const claims=JSON.parse(Buffer.from(key.split('.')[1],'base64url').toString());
 if(claims.role!=='anon') throw Error('Only anonymous key allowed');
 headers.Authorization='Bearer '+key;
}
const rows=[];
for(let offset=0;;offset+=500){
 const u=new URL('/rest/v1/products',supabase);
 u.search=new URLSearchParams({select:'id,name,category,description,product_images(storage_path,sort_order)',is_active:'eq.true',order:'id.asc',limit:'500',offset:String(offset)}).toString();
 const r=await fetch(u,{headers,signal:AbortSignal.timeout(30000)});
 if(!r.ok) throw Error('Catalog request failed: '+r.status);
 const batch=await r.json();
 if(!Array.isArray(batch)) throw Error('Invalid catalog response');
 rows.push(...batch);
 if(batch.length<500) break;
}
if(!rows.length) throw Error('Empty catalog: preserve previous previews');
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const bucket=context.window.MININA_STORE?.storageBucket||'product-images';
function imageUrl(raw){
 if(!raw) return '';
 try{
  const u=/^https?:\/\//i.test(raw)?new URL(raw):new URL('/storage/v1/object/public/'+encodeURIComponent(bucket)+'/'+raw.split('/').map(encodeURIComponent).join('/'),supabase);
  return u.protocol==='https:'?u.href:'';
 }catch{return ''}
}
const output='aroma-previews-v4';
await fs.mkdir(output,{recursive:true});
const tmp=await fs.mkdtemp(path.join(os.tmpdir(),'aroma-'));
const pages=new Map();
const ids=[];
for(const p of rows){
 const id=String(p.id);
 if(!/^[A-Za-z0-9_-]{1,80}$/.test(id)||!p.name||/^подарочная упаковка$/i.test(String(p.category||'').trim()))continue;
 const images=(p.product_images||[]).slice().sort((a,b)=>(a.sort_order??0)-(b.sort_order??0));
 let image='';
 const source=images.map(x=>imageUrl(x.storage_path)).find(Boolean);
 if(source){
  const response=await fetch(source,{signal:AbortSignal.timeout(30000)});
  if(!response.ok)throw Error('Image fetch failed: '+response.status);
  const input=path.join(tmp,'source');
  await fs.writeFile(input,Buffer.from(await response.arrayBuffer()));
  execFileSync('convert',[input+'[0]','-auto-orient','-thumbnail','220x220','-background','white','-alpha','remove','-alpha','off','-gravity','center','-extent','200x200','-strip','-quality','92',path.join(output,id+'.jpg')]);
  image=base+output+'/'+id+'.jpg';
 }
 const title=p.name;
 const raw=String(p.description||'');
 const match=raw.match(/<!--PERFUME_FILTER_META_V1:([^>]*)-->\s*$/);
 let info={};try{if(match)info=JSON.parse(decodeURIComponent(match[1]))}catch{}
 const notes=(Array.isArray(info.notes)?info.notes:String(info.notes||'').split(/[,;\n]+/)).map(n=>String(n||'').trim()).filter(n=>n&&n.length<=30);
 const unique=[...new Map(notes.map(n=>[n.toLocaleLowerCase('ru'),n])).values()];
 const selected=/^altha[iï]r$/i.test(p.name.trim())?['Ваниль','Корица','Пралине']:unique.slice(0,3);
 const description=selected.length?selected.map(n=>n.charAt(0).toLocaleUpperCase('ru')+n.slice(1).toLocaleLowerCase('ru')).join(' · '):String(info.family||'').trim().slice(0,65)||'Выбрать аромат';
 const canonical=base+output+'/'+id+'.html';
 const direct=base+'index.html?aroma='+encodeURIComponent(id);
 const meta=(property,content)=>'<meta property="'+property+'" content="'+esc(content)+'">';
 const html='<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>'+esc(title)+'</title><meta name="description" content="'+esc(description)+'"><link rel="canonical" href="'+esc(canonical)+'">'+meta('og:type','article')+meta('og:site_name',brand)+meta('og:title',title)+meta('og:description',description)+meta('og:url',canonical)+(image?meta('og:image',image)+meta('og:image:type','image/jpeg')+meta('og:image:width','200')+meta('og:image:height','200')+meta('og:image:alt',p.name):'')+'<meta name="twitter:card" content="'+'summary'+'"><style>body{margin:0;background:#f7f4ef;color:#29241e;font:16px system-ui;display:grid;min-height:100vh;place-items:center}main{max-width:380px;padding:24px;text-align:center}img{width:200px;height:200px;object-fit:contain;border-radius:16px}a{display:block;background:#29241e;color:white;padding:14px;border-radius:12px;text-decoration:none}small{letter-spacing:.14em}</style></head><body><main><small>'+esc(brand)+'</small>'+(image?'<p><img width="200" height="200" src="'+esc(image)+'" alt="'+esc(p.name)+'"></p>':'')+'<h1>'+esc(p.name)+'</h1><p>'+esc(description)+'</p><a id="open" href="'+esc(direct)+'">Открыть аромат</a></main><script>location.replace(document.getElementById("open").href);</script></body></html>\n';
 pages.set(id+'.html',html);
 ids.push(id);
}
if(!ids.length)throw Error('No eligible products');
await fs.mkdir(output,{recursive:true});
for(const [file,html] of pages) await fs.writeFile(path.join(output,file),html);
await fs.writeFile(path.join(output,'manifest.json'),JSON.stringify({version:1,[shop]:ids.sort()},null,2)+'\n');
await fs.rm(tmp,{recursive:true,force:true});
console.log('Generated '+ids.length+' public aroma previews for '+shop);
