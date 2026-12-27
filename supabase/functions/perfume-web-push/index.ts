import webpush from "npm:web-push@3.6.7";
const origin="https://vadimskobenko-collab.github.io";
const base=Deno.env.get("SUPABASE_URL")!,key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const enc=new TextEncoder();
const hash=async(s:string)=>Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",enc.encode(s)))).map(x=>x.toString(16).padStart(2,"0")).join("");
const headers={"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Content-Type":"application/json","Cache-Control":"no-store"};
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers});
class Bad extends Error{status:number;constructor(status:number,msg:string){super(msg);this.status=status}}
async function rest(path:string,method="GET",body?:unknown,prefer="return=representation"){
 const r=await fetch(base+"/rest/v1/"+path,{method,headers:{apikey:key,Authorization:"Bearer "+key,"Content-Type":"application/json",Prefer:prefer},body:body===undefined?undefined:JSON.stringify(body),signal:AbortSignal.timeout(8000)});
 if(!r.ok)throw new Bad(503,"Хранилище уведомлений временно недоступно");
 const t=await r.text();return t?JSON.parse(t):[];
}
const shops={minina:{name:"Perfume by MININA",url:origin+"/Perfume-by-Minina/ios-test/"},gagarin:{name:"GAGARIN PARFUM",url:origin+"/perfume-app/ios-test/"}};
const subtable="perfume_push_subscriptions_v1",keytable="perfume_push_keys_v1";
async function vapid(shop:string){
 let rows=await rest(keytable+"?shop=eq."+shop);
 if(!rows.length){const k=webpush.generateVAPIDKeys();await rest(keytable+"?on_conflict=shop","POST",{shop,public_key:k.publicKey,private_key:k.privateKey},"resolution=ignore-duplicates,return=minimal");rows=await rest(keytable+"?shop=eq."+shop)}
 if(!rows[0])throw new Bad(503,"Уведомления временно недоступны");
 return rows[0];
}
function validated(s:any){
 if(!s||typeof s.endpoint!=="string"||s.endpoint.length>2048||!s.keys)throw new Bad(400,"Некорректная подписка");
 let u:URL;try{u=new URL(s.endpoint)}catch{throw new Bad(400,"Некорректная подписка")}
 if(u.protocol!=="https:"||u.port||u.username||u.password||u.hash||!((u.hostname.endsWith(".push.apple.com")||u.hostname==="web.push.apple.com")||u.hostname==="fcm.googleapis.com"||u.hostname==="updates.push.services.mozilla.com"))throw new Bad(400,"Сервис уведомлений не поддерживается");
 if(!/^[A-Za-z0-9_-]{87}$/.test(s.keys.p256dh||"")||!/^[A-Za-z0-9_-]{22}$/.test(s.keys.auth||""))throw new Bad(400,"Некорректная подписка");
 return {endpoint:u.href,keys:{p256dh:s.keys.p256dh,auth:s.keys.auth}};
}
async function account(req:Request,shop:string){
 const auth=req.headers.get("authorization")||"";
 if(!/^Bearer [A-Za-z0-9_-]{43}$/.test(auth))throw new Bad(401,"Войдите в личный кабинет");
 const r=await fetch("https://perfume-crm.duckdns.org/api",{method:"POST",headers:{Authorization:auth,"Content-Type":"application/json"},body:JSON.stringify({action:"pwa_identity_v1",shop}),signal:AbortSignal.timeout(12000)});
 if(!r.ok)throw new Bad(r.status===401||r.status===403?401:503,"Не удалось проверить вход в кабинет");
 const d=await r.json();if(d.shop!==shop||!d.profile||!d.accountId)throw new Bad(401,"Войдите в личный кабинет");
}
async function admin(req:Request){
 const a=req.headers.get("authorization")||"";
 if(!a.startsWith("Bearer "))throw new Bad(401,"Войдите в админку");
 const r=await fetch(base+"/auth/v1/user",{headers:{Authorization:a,apikey:Deno.env.get("SUPABASE_ANON_KEY")||""},signal:AbortSignal.timeout(8000)});
 if(!r.ok||(await r.json()).id!=="790e859f-04ee-414c-8743-f32fa3c7f532")throw new Bad(403,"Нет доступа");
}
async function deliver(row:any,k:any,shop:keyof typeof shops,title:string,body:string){
 const payload=JSON.stringify({title,body,url:shops[shop].url});
 try{
  // Use the library's encrypted payload and VAPID headers, but fetch without redirects.
  const opts=webpush.generateRequestDetails(validated(row.subscription),payload,{TTL:3600,vapidDetails:{subject:shops[shop].url,publicKey:k.public_key,privateKey:k.private_key}});
  const r=await fetch(opts.endpoint,{method:"POST",headers:opts.headers as any,body:opts.body as any,redirect:"error",signal:AbortSignal.timeout(8000)});
  if(r.status===404||r.status===410){await rest(subtable+"?shop=eq."+shop+"&endpoint_hash=eq."+row.endpoint_hash,"DELETE");return "expired"}
  return r.ok?"sent":"failed";
 }catch{return "failed"}
}
Deno.serve(async req=>{
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers});
 if(req.method!=="POST")return reply({error:"Method not allowed"},405);
 if(req.headers.get("origin")&&req.headers.get("origin")!==origin)return reply({error:"Origin"},403);
 try{
  const raw=await req.text();if(raw.length>12000)throw new Bad(400,"Запрос слишком большой");
  const d=JSON.parse(raw),shop=d.shop as keyof typeof shops;
  if(shop!=="minina"&&shop!=="gagarin")throw new Bad(400,"Неизвестный магазин");
  if(d.action==="config"){const k=await vapid(shop);return reply({shop,publicKey:k.public_key})}
  if(d.action==="count"||d.action==="broadcast"){
   await admin(req);
   if(d.action==="count"){
    const r=await fetch(base+"/rest/v1/"+subtable+"?shop=eq."+shop+"&select=endpoint_hash&limit=1",{headers:{apikey:key,Authorization:"Bearer "+key,Prefer:"count=exact"},signal:AbortSignal.timeout(8000)});
    if(!r.ok)throw new Bad(503,"Не удалось получить число подписок");
    const count=Number(r.headers.get("content-range")?.split("/")[1]);if(!Number.isSafeInteger(count))throw new Bad(503,"Нет данных");
    return reply({shop,count});
   }
   const title=String(d.title||"").trim(),body=String(d.body||"").trim(),cursor=String(d.cursor||"");
   if(!title||title.length>80||!body||body.length>200||cursor&&!/^[a-f0-9]{64}$/.test(cursor))throw new Bad(400,"Проверьте заголовок и текст");
   const rows=await rest(subtable+"?shop=eq."+shop+"&order=endpoint_hash.asc&limit=20"+(cursor?"&endpoint_hash=gt."+cursor:""));
   const k=await vapid(shop),out={sent:0,failed:0,expired:0};
   for(let i=0;i<rows.length;i+=5)for(const status of await Promise.all(rows.slice(i,i+5).map((r:any)=>deliver(r,k,shop,title,body))))out[status]++;
   return reply({shop,...out,next:rows.length===20?rows[19].endpoint_hash:null});
  }
  if(!["subscribe","unsubscribe","test"].includes(d.action)||!/^[a-f0-9]{64}$/.test(d.owner||""))throw new Bad(400,"Некорректный запрос");
  const s=validated(d.subscription),endpoint_hash=await hash(s.endpoint),owner_hash=await hash(d.owner);
  const scope=subtable+"?shop=eq."+shop+"&endpoint_hash=eq."+endpoint_hash;
  if(d.action==="subscribe"){
   await account(req,shop);
   const rows=await rest(scope);
   if(rows.length&&rows[0].owner_hash!==owner_hash)throw new Bad(409,"Подписка уже связана с другим устройством");
   if(rows.length)await rest(scope+"&owner_hash=eq."+owner_hash,"PATCH",{subscription:s,updated_at:new Date().toISOString()});
   else await rest(subtable,"POST",{shop,endpoint_hash,owner_hash,subscription:s});
   return reply({shop,subscribed:true});
  }
  const own=scope+"&owner_hash=eq."+owner_hash;
  if(d.action==="unsubscribe"){await rest(own,"DELETE");return reply({shop,subscribed:false})}
  await account(req,shop);
  const cutoff=new Date(Date.now()-60000).toISOString();
  const rows=await rest(own+"&or=(last_test_at.is.null,last_test_at.lt."+encodeURIComponent(cutoff)+")","PATCH",{last_test_at:new Date().toISOString()});
  if(!rows.length)throw new Bad(429,"Повторите тест через минуту");
  const status=await deliver(rows[0],await vapid(shop),shop,shops[shop].name,"Уведомления подключены. 🤍");
  if(status!=="sent")throw new Bad(503,"Сервис push не подтвердил отправку");
  return reply({shop,sent:true});
 }catch(e){return reply({error:e instanceof Bad?e.message:"Не удалось выполнить операцию"},e instanceof Bad?e.status:500)}
});