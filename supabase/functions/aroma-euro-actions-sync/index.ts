// Aroma Euro price adapter. No database or stock mutations.
const BASE = "https://aroma-euro.ru";
const OWNER = "790e859f-04ee-414c-8743-f32fa3c7f532";
const CORS = {"Access-Control-Allow-Origin":"https://vadimskobenko-collab.github.io","Access-Control-Allow-Headers":"authorization, apikey, x-client-info, content-type, x-retry-count, traceparent, tracestate, baggage","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin","Cache-Control":"no-store"};
const json=(data,status=200)=>new Response(JSON.stringify(data),{status,headers:{...CORS,"Content-Type":"application/json; charset=utf-8"}});
const decode=s=>String(s).replace(/&(#x[0-9a-f]+|#\d+|nbsp|amp|quot|apos|lt|gt|ndash|mdash|thinsp|ensp|emsp);/gi,(m,k)=>{if(k[0]==="#"){const n=k[1].toLowerCase()==="x"?parseInt(k.slice(2),16):parseInt(k.slice(1),10);return n>=0&&n<=0x10ffff?String.fromCodePoint(n):m}return ({nbsp:" ",amp:"&",quot:'"',apos:"'",lt:"<",gt:">",ndash:"–",mdash:"—",thinsp:" ",ensp:" ",emsp:" "})[k.toLowerCase()]??m});
const clean=s=>decode(String(s).replace(/<!--[\s\S]*?-->/g," ").replace(/<(script|style|noscript|template)\b[^>]*>[\s\S]*?<\/\1\s*>/gi," ").replace(/<[^>]+>/g," ")).replace(/\s+/g," ").trim();
const normal=s=>String(s||"").normalize("NFD").replace(/\p{M}/gu,"").toLowerCase().replace(/ё/g,"е").replace(/[^\p{L}\p{N}]+/gu," ").trim();
const normCompact=s=>normal(s).replace(/ /g,"");
function safe(value,oil=false){if(typeof value!=="string"||!value||value.length>1000)throw Error("Некорректная ссылка");const u=new URL(value,BASE);if(u.origin!==BASE||u.username||u.password||u.hash)throw Error("Разрешён только сайт aroma-euro.ru");if(oil&&!/^\/perfume\/[^/]+\/?$/.test(u.pathname))throw Error("Нужна точная карточка масла");return u;}
async function page(value,oil=false){
 let u=safe(value,oil);const signal=AbortSignal.timeout(8500);
 for(let i=0;i<4;i++){const r=await fetch(u,{redirect:"manual",signal,headers:{"Accept":"text/html,application/xhtml+xml","Accept-Language":"ru-RU,ru;q=0.9","Cache-Control":"no-cache","User-Agent":"PerfumeInventory/1.1"}});
 if([301,302,303,307,308].includes(r.status)){const loc=r.headers.get("location");await r.body?.cancel();if(!loc)throw Error("Некорректное перенаправление");u=safe(new URL(loc,u).href,oil);continue;}
 if(!r.ok){await r.body?.cancel();throw Error("Сайт поставщика: HTTP "+r.status);}
 if(!r.body||!/text\/html|application\/xhtml/i.test(r.headers.get("content-type")||"")){await r.body?.cancel();throw Error("Ответ поставщика не является HTML");}
 const reader=r.body.getReader(),decoder=new TextDecoder(/charset=windows-1251/i.test(r.headers.get("content-type")||"")?"windows-1251":"utf-8");let html="",bytes=0;
 try{while(true){const {done,value}=await reader.read();if(done)break;bytes+=value.byteLength;if(bytes>4000000)throw Error("Страница слишком большая");html+=decoder.decode(value,{stream:true});}html+=decoder.decode();}finally{await reader.cancel().catch(()=>{});}
 return {html,url:u.href};}
 throw Error("Слишком много перенаправлений");
}
function price(s){return Number(String(s).replace(/\s/g,"").replace(",","."))}
function parse(html,kind,url,metadataOnly=false){
 const h=html.match(/<h1\b[^>]*>([\s\S]*?)<\/h1\s*>/i);const title=clean(h?.[1]||"");if(!title)throw Error("Название товара не найдено");
 let area=clean(html.slice((h.index||0)+h[0].length)).slice(0,16000);
 // Stop before delivery or the other variants' inventory table.
 const cut=area.search(/(?:\b|^)(?:Доставка(?:\s+—|\s+Варианты|\s+В\s+пределах)|Список вариантов товара|Варианты оплаты|Минимальное кол-во парфюмерного масла)/i);
 // Cyrillic does not satisfy JS \b; use explicit delimiters.
 const cut2=area.search(/(?:^|\s)(?:Доставка(?=\s|$)|Список вариантов товара|Варианты оплаты|Минимальное кол-во парфюмерного масла)/i);
 if(cut2>=0)area=area.slice(0,cut2);else if(cut>=0)area=area.slice(0,cut);
 if(kind==="oil"){
  const codes=[...area.matchAll(/КОД\s*:\s*([\p{L}\p{N}._/-]+)/giu)].map(m=>m[1]);const code=codes[0]||area.match(/Артикул\s*([\p{L}\p{N}._/-]+)/iu)?.[1];if(!code)throw Error("Артикул не распознан");
  const values=[...new Set([...area.matchAll(/(\d+(?:[.,]\d{1,4})?)\s*(?:₽|руб\.?)\s*\/?\s*за\s*1\s*(?:грамм(?:а)?|гр\.?)(?=\s|$|[.,])/gi)].map(m=>price(m[1])))];
  const validPrice=values.length===1&&values[0]>0&&values[0]<=100000;
  if(!validPrice&&!metadataOnly)throw Error("Базовая цена за грамм не распознана однозначно");
  const unavailable=/(?:нет\s+в\s+наличии|отсутствует\s+в\s+наличии)/i.test(area);
  const available=!unavailable&&/в\s+наличии/i.test(area);
  return {title,code,price:validPrice?values[0]:null,unit:"g",rule:"base",availability:unavailable?"Нет в наличии":available?"В наличии":"Не определено",url,fetched_at:new Date().toISOString()};
 }
 if(url.replace(/\/$/,"")===BASE+"/aksessuary/voda-parfyumernaya-1-ml"){
  const code=area.match(/КОД\s*:\s*([\p{L}\p{N}._/-]+)/iu)?.[1];
  if(code!=="AC-0441"||!/вода\s+парфюмерная,\s*1\s*мл/i.test(title))throw Error("Карточка основы или артикул изменились");
  const wholesale=area.match(/Оптовые\s+цены\s*:\s*Кол-во\s*500\s*\+\s*Цены\s*(\d+(?:[.,]\d{1,4})?)\s*₽/i);
  if(!wholesale)throw Error("Оптовый тариф 500+ не распознан");
  const actual=price(wholesale[1]);if(actual!==2.5)throw Error("Оптовая цена основы изменилась: "+actual+" ₽/мл. Подтвердите новый тариф.");
  return {title,code,price:actual,unit:"ml",rule:"over_1000_ml",tariff:"500+",availability:/нет\s+в\s+наличии/i.test(area)?"Нет в наличии":/в\s+наличии/i.test(area)?"В наличии":"Не определено",url,fetched_at:new Date().toISOString()};
 }
 if(!/спирт|база|основа/i.test(title))throw Error("Нужна карточка спирта или основы");
 const values=new Set();
 for(const m of area.matchAll(/(?:свыше|более)\s*1\s*000\s*мл|1\s*000\s*\+\s*мл/gi)){
  const hit=area.slice(m.index+m[0].length,m.index+m[0].length+140).match(/^\s*[:–—-]?\s*(\d+(?:[.,]\d{1,6})?)\s*(?:₽|руб\.?)\s*(?:\/\s*(?:1\s*)?мл|за\s*1\s*мл)/i);
  if(hit)values.add(price(hit[1]));
 }
 // Also support a conventional HTML table: match the explicit tariff header and same-column price.
 for(const table of html.matchAll(/<table\b[^>]*>([\s\S]*?)<\/table\s*>/gi)){
  const rows=[...table[1].matchAll(/<tr\b[^>]*>([\s\S]*?)<\/tr\s*>/gi)].map(r=>[...r[1].matchAll(/<t[dh]\b[^>]*>([\s\S]*?)<\/t[dh]\s*>/gi)].map(c=>clean(c[1])));
  for(let i=0;i+1<rows.length;i++){const row=rows[i],next=rows[i+1];if(row.length!==next.length)continue;for(let j=0;j<row.length;j++){if(!/^(?:свыше|более)\s*1\s*000\s*мл$|^1\s*000\s*\+\s*мл$/i.test(row[j]))continue;const m=next[j].match(/^(\d+(?:[.,]\d{1,6})?)\s*(?:₽|руб\.?)\s*(?:\/\s*(?:1\s*)?мл|за\s*1\s*мл)$/i);if(m)values.add(price(m[1]));}}
 }
 if(values.size!==1)throw Error("Тариф свыше 1000 мл с явной ценой за 1 мл не распознан");
 const value=[...values][0];if(!(value>0&&value<=100000))throw Error("Некорректная цена спирта");
 return {title,price:value,unit:"ml",rule:"over_1000_ml",url,fetched_at:new Date().toISOString()};
}
function attr(attrs,name){const m=attrs.match(new RegExp("(?:^|\\s)"+name+"\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))","i"));return decode(m?.[1]??m?.[2]??m?.[3]??"")}
function matches(title,url,name,brand){
 const text=normCompact(title+" "+decodeURIComponent(new URL(url).pathname));
 return normal(name).split(" ").filter(Boolean).every(w=>text.includes(w))&&normal(brand).split(" ").filter(Boolean).every(w=>text.includes(w));
}
function anchors(html,name,brand){
 const found=new Map();
 for(const m of html.matchAll(/<a\b([^>]*)>([\s\S]*?)<\/a\s*>/gi)){
  let u;try{u=safe(attr(m[1],"href"),true);u.search="";}catch{continue}
  const title=clean(attr(m[1],"title")||m[2]);
  if(!matches(title,u.href,name,brand))continue;
  const slug=decodeURIComponent(u.pathname).split("/").filter(Boolean).at(-1)||"";
  const label=title.length>=5&&/[\p{L}]/u.test(title)?title:slug.replace(/-/g," ");
  if(!found.has(u.href)||label.length>found.get(u.href).title.length)found.set(u.href,{url:u.href,title:label});
 }
 return [...found.values()];
}
async function oilQuote(url){const p=await page(url,true);return parse(p.html,"oil",p.url);}
function exactName(title,name,brand){
 const main=title.split(/\(\s*(?:мотив|моно аромат)\s*\)/i)[0];
 const actual=normCompact(main),expected=normCompact(name),full=normCompact(brand+" "+name);
 return actual===expected||(!!brand&&actual===full);
}
async function search(query,name,brand,seedUrl=""){
 if(!query||query.length>150||!name||name.length>150||brand.length>100)throw Error("Укажите название аромата");
 const u=new URL("/index.php",BASE);u.search=new URLSearchParams({dispatch:"products.search",search_performed:"Y",q:query}).toString();
 const found=new Map(),loaded=new Map();
 function add(items){for(const x of items)found.set(x.url,x)}
 const seedJob=seedUrl?(async()=>{try{const p=await page(seedUrl,true),q=parse(p.html,"oil",p.url,true);if(exactName(q.title,name,brand)){loaded.set(p.url,q);add([{url:p.url,title:q.title},...anchors(p.html,name,brand)]);}}catch{}})():Promise.resolve();
 let searchError=null;
 const searchJob=(async()=>{try{const p=await page(u.href);add(anchors(p.html,name,brand));if(!found.size&&normal(query)!==normal(name)){u.searchParams.set("q",name);const alt=await page(u.href);add(anchors(alt.html,name,brand));}}catch(e){searchError=e}})();
 await Promise.all([seedJob,searchJob]);
 if(!found.size&&searchError)throw searchError;
 const isPremium=x=>/(?:givaudan|giv)[\s-]*premium/i.test(x.title+" "+x.url);
 const list=[...found.values()].sort((a,b)=>Number(isPremium(b))-Number(isPremium(a)));
 const items=await Promise.all(list.slice(0,12).map(async item=>{
  try{
   let info=loaded.get(item.url);
   if(!info){const p=await page(item.url,true);info=parse(p.html,"oil",p.url,true)}
   const exact=exactName(info.title,name,brand);
   return {...item,url:info.url,title:info.title,code:info.code,availability:info.availability,quote:info.price===null?null:info,exact};
  }catch(e){return {...item,exact:false,unverified:true};}
 }));
 return {items,search_url:u.href,truncated:list.length>12};
}
async function authorized(req){
 const token=req.headers.get("Authorization")||"";
 if(!/^Bearer [^\s]+$/i.test(token))return false;
 const base=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_ANON_KEY");
 if(!base||!key)return false;
 const r=await fetch(base+"/auth/v1/user",{headers:{Authorization:token,apikey:key},signal:AbortSignal.timeout(5000)});
 if(!r.ok)return false;
 const u=await r.json();return u.id===OWNER;
}
async function handler(req){
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:CORS});
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 try{if(!await authorized(req))return json({error:"Доступ только администратору"},403);}catch{return json({error:"Не удалось проверить авторизацию"},503);}
 try{
 const raw=await req.text();if(raw.length>4096)return json({error:"Слишком большой запрос"},413);
 const data=JSON.parse(raw);
 if(!["gagarin","minina"].includes(data.shop))return json({error:"Неизвестный магазин"},400);
 if(data.kind==="search"){const q=String(data.query||"").trim(),n=String(data.name||q).trim(),b=String(data.brand||"").trim();return json(await search(q,n,b,String(data.seed_url||'')));}
 if(data.kind==="oil")return json(await oilQuote(data.url));
 if(data.kind==="spirit"){const p=await page(data.url);return json(parse(p.html,"spirit",p.url));}
 return json({error:"Неизвестный вид сырья"},400);
 }catch(e){return json({error:String(e?.message||"Сайт поставщика не ответил").slice(0,240)},422);}
}


const ISS="https://token.actions.githubusercontent.com",AUD="aroma-euro-weekly-sync-v1",WORKFLOW="vadimskobenko-collab/perfume-app/.github/workflows/aroma-weekly-sync.yml@refs/heads/main";
const bytes=s=>Uint8Array.from(atob(s.replace(/-/g,"+").replace(/_/g,"/").padEnd(Math.ceil(s.length/4)*4,"=")),c=>c.charCodeAt(0));
async function verified(req){
 const token=(req.headers.get("authorization")||"").replace(/^Bearer /i,"");if(token.length>16000)return false;
 const [h,p,s,...rest]=token.split(".");if(!h||!p||!s||rest.length)return false;
 const head=JSON.parse(new TextDecoder().decode(bytes(h))),claims=JSON.parse(new TextDecoder().decode(bytes(p))),now=Math.floor(Date.now()/1000);
 if(head.alg!=="RS256"||claims.iss!==ISS||claims.aud!==AUD||String(claims.repository_id)!=="1376945885"||String(claims.repository_owner_id)!=="324611861"||claims.ref!=="refs/heads/main"||claims.workflow_ref!==WORKFLOW||!["schedule","workflow_dispatch","push"].includes(claims.event_name)||!Number.isFinite(claims.exp)||claims.exp<now||claims.exp>now+900||!Number.isFinite(claims.nbf)||claims.nbf>now+30)return false;
 const r=await fetch(ISS+"/.well-known/jwks",{signal:AbortSignal.timeout(6000)});if(!r.ok)return false;const key=(await r.json()).keys.find(k=>k.kid===head.kid&&k.kty==="RSA");if(!key)return false;
 const imported=await crypto.subtle.importKey("jwk",key,{name:"RSASSA-PKCS1-v1_5",hash:"SHA-256"},false,["verify"]);
 return crypto.subtle.verify("RSASSA-PKCS1-v1_5",imported,bytes(s),new TextEncoder().encode(h+"."+p));
}
async function rest(path,method="GET",body){
 const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),base=Deno.env.get("SUPABASE_URL");if(!key||!base)throw Error("Server configuration unavailable");
 const r=await fetch(base+"/rest/v1/"+path,{method,headers:{apikey:key,Authorization:"Bearer "+key,"Content-Type":"application/json","Prefer":"return=representation"},...(body===undefined?{}:{body:JSON.stringify(body)}),signal:AbortSignal.timeout(12000)});if(!r.ok)throw Error("DB HTTP "+r.status);const raw=await r.text();return raw?JSON.parse(raw):null;
}
Deno.serve(async req=>{
 if(req.method!=="POST")return json({error:"Method not allowed"},405);
 try{if(!await verified(req))return json({error:"Unauthorized"},403)}catch{return json({error:"Unauthorized"},403)}
 try{
  const raw=await req.text();if(raw.length>150000)return json({error:"Too large"},413);const data=JSON.parse(raw);
  if(data.kind==="catalog"){
   const [catalog,variants]=await Promise.all([rest("aroma_supplier_scan_v1?select=sku,name,brand,last_success&order=sku"),rest("aroma_supplier_variants_v1?select=sku,url&limit=10000")]);
   return json({catalog:catalog.map(x=>({...x,urls:variants.filter(v=>v.sku===x.sku).map(v=>v.url)}))});
  }
  if(data.kind!=="merge"||!Array.isArray(data.results)||data.results.length>10)return json({error:"Invalid payload"},400);
  let merged=0;
  for(const entry of data.results){
   if(!/^[a-f0-9-]{36}$/.test(entry.sku)||!Array.isArray(entry.items)||entry.items.length>50)continue;
   const rows=await rest("aroma_supplier_scan_v1?select=sku,name,brand&sku=eq."+entry.sku);
   if(rows.length!==1)continue;const job=rows[0];
   const items=entry.items.filter(x=>x.exact===true&&typeof x.title==="string"&&exactName(x.title,job.name,job.brand));
   if(items.length)merged+=Number(await rest("rpc/aroma_cache_merge_v1","POST",{p_sku:entry.sku,p_items:items}));
   const priced=items.filter(x=>x.quote&&x.quote.price>0).length;
   const status={last_attempt:new Date().toISOString(),last_error:priced?(entry.error?String(entry.error).slice(0,400):null):String(entry.error||"No confirmed prices").slice(0,400)};
   if(priced)status.last_success=new Date().toISOString();
   await rest("aroma_supplier_scan_v1?sku=eq."+entry.sku,"PATCH",status);
  }
  return json({merged});
 }catch(e){return json({error:"Sync failed; previous prices retained"},500)}
});
