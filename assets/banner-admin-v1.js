window.initBannerPanel=function(options){
 'use strict';
 const {db,bucket,admin,initial}=options;
 const $=id=>document.getElementById(id),root=$('bnPanel'),dialog=$('bnDialog'),form=$('bnForm');
 const shops={gagarin:'GAGARIN',minina:'by MININA'};
 const links={gagarin:'../perfume-app/',minina:'../Perfume-by-Minina/'};
 const keys=Array.from(root.querySelectorAll('[data-bn-shop]'));
 const groups=['Шапка магазина','Карусель','Кнопки под каруселью','Подбор аромата'];
 const group=id=>id==='hero'?0:id==='guide'?3:['sale','set'].includes(id)?2:1;
 const dims=(id)=>[[850,256],shop==='minina'?[1024,427]:[1938,811],[1800,600],[1536,512]][group(id)];
 const extra=id=>id.startsWith('extra-');
 const preview=new Map(),files=new Map();
 let shop=initial,rows=[],version=null,previews={},dirty=false,busy=false,gen=0,edit=null,source=null,loadToken=0;
 const moment=v=>v?new Date(Date.parse(v)+3*3600000).toISOString().slice(0,16):'';
 const utc=v=>v?new Date(v+':00+03:00').toISOString():null;
 const fmt=v=>moment(v).replace(/^(\d+)-(\d+)-(\d+)T/,'$3.$2.$1 ');
 const storage=db.storage.from(bucket);
 function info(msg,invalid=false){$('bnInfo').textContent=msg;$('bnInfo').dataset.error=String(invalid)}
 function button(text,fn,cls,title){
   const el=document.createElement('button');el.type='button';el.textContent=text;
   if(cls)el.className=cls;
   if(title){el.title=title;el.setAttribute('aria-label',title)}
   el.onclick=()=>{if(!busy)fn(el)};return el;
 }
 function dataURL(row){
   if(preview.has(row.slot))return preview.get(row.slot);
   if(row.image_path)return storage.getPublicUrl(row.image_path).data.publicUrl;
   return previews[shop]?.[row.slot]||'';
 }
 function cleanFile(slot){
   if(preview.has(slot))URL.revokeObjectURL(preview.get(slot));
   preview.delete(slot);files.delete(slot);
 }
 function dispose(){
   for(const slot of [...preview.keys()])cleanFile(slot);
   if(dialog.open)dialog.close();
   rows=[];version=null;dirty=false;edit=null;source=null;loadToken++;$('bnGroups').replaceChildren()
 }
 function toolbar(){
   keys.forEach(b=>{b.disabled=busy;b.setAttribute('aria-pressed',String(b.dataset.bnShop===shop))});
   $('bnShopLink').href=links[shop];
   $('bnPublish').disabled=busy||!dirty||version===null;
   $('bnPublish').textContent=dirty?'Опубликовать · '+shops[shop]:'Опубликовать';
   $('bnReload').textContent=dirty?'Отменить':'Обновить';
   $('bnReload').disabled=busy;
   $('bnGroups').inert=busy;
 }
 function status(row){
   if(!row.enabled)return ['Скрыт',false];
   if(row.ends_at&&Date.parse(row.ends_at)<=Date.now())return ['Срок истёк',false];
   if(row.starts_at&&Date.parse(row.starts_at)>Date.now())return ['С '+fmt(row.starts_at)+' МСК',false];
   return [row.ends_at?'До '+fmt(row.ends_at)+' МСК':'Включён',true];
 }
 function changed(focus){
   dirty=true;draw();
   info('Изменения видны только здесь. Опубликуй их для '+shops[shop]+'.');
   const target=Array.from(root.querySelectorAll('.bnRow')).find(n=>n.dataset.slot===focus);
   if(target)target.scrollIntoView({block:'nearest'});
 }
 function move(row,other){
   const a=rows.indexOf(row),b=rows.indexOf(other);
   if(a<0||b<0)return;
   [rows[a],rows[b]]=[rows[b],rows[a]];changed(row.slot);
 }
 function draw(){
   toolbar();const host=$('bnGroups');host.replaceChildren();
   groups.forEach((name,groupIndex)=>{
     const items=rows.filter(b=>group(b.slot)===groupIndex);
     const block=document.createElement('section');block.className='bnSection';
     const heading=document.createElement('h3');heading.textContent=name;block.append(heading);
     if(groupIndex===1){
       const add=button('+ Слайд',()=>openEditor(null),'bnAdd');add.disabled=rows.length>=40;heading.append(add);
     }
     items.forEach((b,i)=>{
       const row=document.createElement('div');row.className='bnRow';row.dataset.slot=b.slot;
       const [st,on]=status(b);row.dataset.muted=String(!on);
       const label=document.createElement('div'),title=document.createElement('div'),tag=document.createElement('span');
       title.className='bnName';title.textContent=b.label;
       tag.className='bnTag'+(on?' on':'');tag.textContent=st;label.append(title,tag);
       const pic=button('',()=>openEditor(b),'bnPicture','Открыть баннер «'+b.label+'»');
       pic.style.aspectRatio=dims(b.slot).join('/');
       const img=new Image();img.alt=b.label;img.loading='lazy';
       const fail=()=>{const t=document.createElement('span');t.textContent='Превью недоступно';pic.replaceChildren(t)};
       img.onerror=fail;
       const url=dataURL(b);
       if(url){img.src=url;pic.append(img)}else fail();
       const actions=document.createElement('div');actions.className='bnButtons';
       if(groupIndex===1||groupIndex===2){
         const prev=button('↑',()=>move(b,items[i-1]),'bnMove','Выше · '+b.label);
         const next=button('↓',()=>move(b,items[i+1]),'bnMove','Ниже · '+b.label);
         prev.disabled=!i;next.disabled=i===items.length-1;actions.append(prev,next);
       }
       actions.append(button(b.enabled?'Скрыть':'Показать',()=>{b.enabled=!b.enabled;changed(b.slot)},'bnToggle'),
         button('Изменить',()=>openEditor(b),'bnEdit','Изменить · '+b.label));
       row.append(pic,label,actions);block.append(row)
     });
     host.append(block)
   });
 }
 async function load(next){
   if(busy||dialog.open)return false;
   if(dirty&&!confirm('Отменить неопубликованные изменения в '+shops[shop]+'?'))return false;
   const epoch=++gen;dispose();shop=next;busy=true;toolbar();info('Загружаем баннеры…');
   try{
     let timer;const [q,p]=await Promise.race([Promise.all([
       db.from('shop_banner_revisions').select('revision,shop_banners(*)').eq('shop',shop).single(),
       previews[shop]?previews:fetch('./assets/banner-previews-v1.json').then(r=>r.ok?r.json():{}).catch(()=>({}))
     ]),new Promise((_,reject)=>{timer=setTimeout(()=>reject(Error('Banner load timeout')),12000)})]).finally(()=>clearTimeout(timer));
     if(epoch!==gen)return;
     const list=q.data?.shop_banners;
     const required=['hero','volume','kit','delivery','set','sale','guide'];
     if(shop==='gagarin')required.push('giveaway');
     if(q.error||!Array.isArray(list)||list.some(b=>b.shop!==shop)||!required.every(s=>list.some(b=>b.slot===s)))throw Error();
     previews=p;rows=list.sort((a,b)=>a.position-b.position);version=q.data.revision;
     draw();info('Публикация изменит только '+shops[shop]+'. Время показа указано по Москве.');
   }catch{
     if(epoch===gen)info('Не удалось получить баннеры. Проверь подключение и нажми «Обновить».',true);
   }finally{if(epoch===gen){busy=false;toolbar()}}
   return epoch===gen;
 }
 function showTarget(){
   const link=$('bnAction').value==='url';
   $('bnURLBox').hidden=!link;$('bnURL').disabled=!link;$('bnURL').required=link;
 }
 function original(){
   const img=$('bnOriginal'),url=edit.restore?previews[shop]?.[edit.item.slot]:dataURL(edit.item);
   $('bnCrop').hidden=true;$('bnSliders').hidden=true;img.hidden=!url;
   if(url)img.src=url;else img.removeAttribute('src');
   $('bnEmpty').hidden=!!url;
   $('bnRestore').hidden=extra(edit.item.slot)||(!edit.item.image_path&&!files.has(edit.item.slot)&&!source)||edit.restore;
 }
 function openEditor(item){
   const fresh=!item;
   if(fresh)item={slot:'extra-'+crypto.randomUUID(),enabled:true,label:'',image_path:null,action:'none',href:null,starts_at:null,ends_at:null};
   form.reset();edit={item,fresh,restore:false};source=null;loadToken++;
   const [w,h]=dims(item.slot);
   $('bnEditTitle').textContent=(fresh?'Новый слайд':groups[group(item.slot)])+' · '+shops[shop];
   $('bnFrame').style.aspectRatio=w+'/'+h;
   $('bnRatio').textContent='Рекомендуемый размер '+w+' × '+h+' px. JPG, PNG или WebP. Загружай готовый баннер со всеми надписями.';
   $('bnApply').disabled=false;$('bnLabel').value=item.label;$('bnVisible').checked=item.enabled;
   $('bnStart').value=moment(item.starts_at);$('bnEnd').value=moment(item.ends_at);
   $('bnTarget').hidden=group(item.slot)>1;
   $('bnAction').querySelector('[value="default"]').disabled=extra(item.slot);
   $('bnAction').value=item.action;$('bnURL').value=item.href||'';
   $('bnError').textContent='';$('bnRemove').hidden=fresh||!extra(item.slot);
   original();showTarget();dialog.showModal();dialog.scrollTop=0;
 }
 function drawCrop(){
   if(!source)return;
   const canvas=$('bnCrop'),ctx=canvas.getContext('2d');
   const [width,height]=dims(edit.item.slot);
   const ratio=width/height;
   const iw=source.naturalWidth,ih=source.naturalHeight;
   const factor=Math.min(iw/width,ih/height)/($('bnZoom').value/100);
   const sw=factor*width,sh=factor*height;
   canvas.width=Math.min(width*2,Math.round(sw));canvas.height=Math.round(canvas.width/ratio);
   $('bnX').disabled=iw-sw<1;$('bnY').disabled=ih-sh<1;
   ctx.imageSmoothingQuality='high';
   ctx.drawImage(source,(iw-sw)*$('bnX').value/100,(ih-sh)*$('bnY').value/100,sw,sh,0,0,canvas.width,canvas.height);
   $('bnCrop').hidden=false;$('bnOriginal').hidden=true;$('bnEmpty').hidden=true;
   $('bnSliders').hidden=false;$('bnRestore').hidden=extra(edit.item.slot);
 }
 $('bnAction').onchange=showTarget;
 $('bnSelect').onclick=()=>$('bnFile').click();
 $('bnFile').onchange=async()=>{
   const file=$('bnFile').files[0];$('bnFile').value='';
   if(!file||!edit)return;
   const token=++loadToken;$('bnError').textContent='';
   if(!['image/webp','image/jpeg','image/png'].includes(file.type)||file.size>25*1024*1024){
     $('bnError').textContent='Нужен JPG, PNG или WebP до 25 МБ.';return;
   }
   const img=new Image(),url=URL.createObjectURL(file);
   $('bnApply').disabled=true;
   try{
     img.src=url;await img.decode();
     if(!dialog.open||token!==loadToken)return;
     if(img.naturalWidth<100||img.naturalHeight<40)throw Error();
     source=img;edit.restore=false;
     $('bnZoom').value=100;$('bnX').value=50;$('bnY').value=50;drawCrop();
     if(!elText('bnLabel'))$('bnLabel').value=file.name.replace(/\.[^.]+$/,'').slice(0,110);
   }catch{if(token===loadToken)$('bnError').textContent='Изображение слишком маленькое или повреждено. Выбери другой файл.'}
   finally{URL.revokeObjectURL(url);if(token===loadToken)$('bnApply').disabled=false}
 };
 function elText(id){return $(id).value.trim()}
 for(const id of ['bnZoom','bnX','bnY'])$(id).oninput=drawCrop;
 $('bnRestore').onclick=()=>{loadToken++;source=null;edit.restore=true;$('bnApply').disabled=false;$('bnError').textContent='';original()};
 $('bnClose').onclick=$('bnBack').onclick=()=>dialog.close();
 dialog.onclose=()=>{source=null;edit=null;loadToken++;form.reset();$('bnOriginal').removeAttribute('src')};
 $('bnRemove').onclick=()=>{
   const b=edit.item;if(!extra(b.slot)||!confirm('Убрать слайд «'+b.label+'» из карусели?'))return;
   cleanFile(b.slot);rows=rows.filter(v=>v!==b);dialog.close();changed();
 };
 form.onsubmit=async e=>{
   e.preventDefault();if(!edit||$('bnApply').disabled)return;
   const draft=edit,token=loadToken,slot=draft.item.slot,action=$('bnAction').value;
   const message=t=>{$('bnError').textContent=t};
   let href=null;
   if(!elText('bnLabel'))return message('Укажи название баннера.');
   if(action==='url'){
     try{const u=new URL(elText('bnURL'));if(u.protocol!=='https:'||u.username||u.password||u.href.length>1600)throw Error();href=u.href}
     catch{return message('Проверь ссылку. Она должна начинаться с https://')}
   }
   const starts_at=utc($('bnStart').value),ends_at=utc($('bnEnd').value);
   if(starts_at&&ends_at&&starts_at>=ends_at)return message('Дата окончания должна быть позже даты начала.');
   if(draft.fresh&&!source)return message('Загрузи изображение слайда.');
   const b={...draft.item,label:elText('bnLabel'),enabled:$('bnVisible').checked,action,href,starts_at,ends_at};
   if(source){
     $('bnApply').disabled=true;
     const canvas=$('bnCrop');
     const make=(mime,quality)=>new Promise(resolve=>canvas.toBlob(resolve,mime,quality));
     let blob=await make('image/webp',.94);
     if(blob?.size>5242880)blob=await make('image/jpeg',.91);
     if(!dialog.open||edit!==draft||token!==loadToken)return;
     $('bnApply').disabled=false;
     if(!blob||blob.size>5242880)return message('Не удалось подготовить баннер. Выбери изображение поменьше.');
     cleanFile(slot);preview.set(slot,URL.createObjectURL(blob));files.set(slot,blob);b.image_path=null;
   }else if(draft.restore){cleanFile(slot);b.image_path=null}
   if(draft.fresh)rows.splice(rows.findIndex(x=>group(x.slot)>1),0,b);
   else rows[rows.indexOf(draft.item)]=b;
   dialog.close();changed(slot);
 };
 async function publish(){
   if(busy||!dirty||version===null)return;
   const epoch=gen,selected=shop;
   busy=true;toolbar();info('Публикуем баннеры…');
   try{
     const {data}=await db.auth.getSession();
     if(epoch!==gen)return;
     if(data?.session?.user?.id!==admin)throw Error('Сессия истекла. Войди в панель заново.');
     const payload=[];
     for(const row of rows){
       if(epoch!==gen)return;
       const {slot,enabled,action,href,label,starts_at,ends_at}=row;
       let image_path=row.image_path;
       const file=files.get(slot);
       if(file){
         const ext={'image/webp':'webp','image/jpeg':'jpg','image/png':'png'}[file.type];
         if(!file.savedPath){
           const path='banners-v1/'+selected+'/'+crypto.randomUUID()+'.'+ext;
           const upload=await storage.upload(path,file,{cacheControl:'31536000',upsert:false,contentType:file.type});
           if(upload.error)throw Error('Картинка не загрузилась. Изменения пока не опубликованы.');
           file.savedPath=path;
         }
         image_path=file.savedPath;
       }
       payload.push({slot,enabled,action,href,label,starts_at,ends_at,image_path});
     }
     if(epoch!==gen)return;
     const result=await db.rpc('publish_shop_banners_v1',{p_shop:selected,p_revision:version,p_items:payload});
     if(epoch!==gen)return;
     if(result.error?.message?.includes('banner_conflict'))throw Error('В другой вкладке уже есть изменения. Нажми «Отменить», чтобы загрузить актуальные баннеры.');
     if(result.error||result.data!==version+1)throw Error('Не удалось подтвердить публикацию. Проверь соединение и обнови список.');
     version=result.data;rows=payload;
     for(const slot of [...preview.keys()])cleanFile(slot);
     dirty=false;draw();info('Опубликовано в '+shops[shop]+'. На открытой витрине изменения появятся в течение минуты.');
   }catch(error){if(epoch===gen)info(error.message||'Ошибка публикации. Попробуй ещё раз.',true)}
   finally{if(epoch===gen){busy=false;toolbar()}}
 }
 keys.forEach(b=>b.onclick=()=>{if(b.dataset.bnShop!==shop)load(b.dataset.bnShop)});
 root.ontoggle=()=>{if(root.open&&version===null&&!busy)load(shop)};
 $('bnReload').onclick=()=>load(shop);$('bnPublish').onclick=publish;
 window.addEventListener('beforeunload',event=>{if(dirty){event.preventDefault();event.returnValue=''}});
 db.auth.onAuthStateChange((event,session)=>{
   if(!session||session.user?.id!==admin){gen++;busy=false;root.open=false;dispose();shop=initial;info('');toolbar()}
 });
 toolbar();
 return {
   selectShop(next){
     if(!Object.prototype.hasOwnProperty.call(shops,next)||busy||dialog.open)return false;
     if(next===shop)return true;
     if(dirty&&!confirm('Отменить неопубликованные изменения в '+shops[shop]+'?'))return false;
     // Switch locally; never await a network request from global navigation.
     gen++;dispose();shop=next;toolbar();info('');
     if(root.open)load(shop).catch(e=>{info('Не удалось получить баннеры. Нажмите «Обновить».',true)});
     return true;
   }
 };
};
