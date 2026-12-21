/* Each shop keeps its own original artwork and actions as the offline fallback. */
window.initPerfumeBanners = function (options) {
  'use strict';
  const {db,shop,bucket,onAction}=options;
  const byId=id=>document.getElementById(id);
  const track=byId('volumeCarouselTrack'), carousel=byId('volumeCarousel');
  const dots=byId('volumeCarouselDots'), wrap=carousel.closest('.volume-promo-wrap');
  const short=document.querySelector('.set-entry'), guide=byId('guideStart');
  const originals=new Map();
  document.querySelectorAll('[data-banner-slot]').forEach(node=>{
    const slot=node.dataset.bannerSlot,img=node.querySelector('img');
    originals.set(slot,{node,img,src:img.getAttribute('src'),alt:img.alt,label:node.getAttribute('aria-label')});
    if(node.parentNode===track)img.classList.add('is-loaded');
  });
  const defaults=[...originals].map(([slot],position)=>({slot,position,shop,enabled:true,action:'default'}));
  const links={};
  const cache='perfume-published-banners-v1-'+shop;
  let active=0,rotation=0,touch=null,skipTapUntil=0,signature='',lastRead=0,updating=false,live=defaults;
  function show(n){
    const len=track.children.length;
    if(!len)return;
    active=(n%len+len)%len;
    track.style.transform='translate3d(-'+(active*100)+'%,0,0)';
    Array.from(dots.children).forEach((el,i)=>{
      el.classList.toggle('active',i===active);
      if(i===active)el.setAttribute('aria-current','true');else el.removeAttribute('aria-current');
      const slide=track.children[i];
      slide.setAttribute('aria-hidden',String(i!==active));
      slide.querySelectorAll('button,a').forEach(button=>button.tabIndex=i===active?0:-1);
    });
  }
  function restart(){
    clearInterval(rotation);
    if(track.children.length>1&&!document.hidden)rotation=setInterval(()=>show(active+1),5000);
  }
  carousel.addEventListener('touchstart',e=>{touch=e.changedTouches[0];clearInterval(rotation)},{passive:true});
  carousel.addEventListener('touchend',e=>{
    if(!touch)return;
    const dx=e.changedTouches[0].clientX-touch.clientX,dy=e.changedTouches[0].clientY-touch.clientY;
    if(Math.abs(dx)>40&&Math.abs(dx)>Math.abs(dy)){
      skipTapUntil=Date.now()+320;
      show(active+(dx<0?1:-1));
    }
    touch=null;restart();
  },{passive:true});
  carousel.addEventListener('touchcancel',()=>{touch=null;restart()},{passive:true});
  carousel.addEventListener('click',e=>{if(Date.now()<skipTapUntil){e.preventDefault();e.stopPropagation()}},true);
  carousel.addEventListener('focusin',()=>clearInterval(rotation));
  carousel.addEventListener('focusout',restart);
  function activeNow(b){
    const now=Date.now();
    return b.shop===shop&&b.enabled===true&&(!b.starts_at||Date.parse(b.starts_at)<=now)&&(!b.ends_at||Date.parse(b.ends_at)>now);
  }
  function imageURL(path){
    if(!path||!db||!path.startsWith('banners-v1/'+shop+'/')||!/^banners-v1\/(gagarin|minina)\/[0-9a-f-]{36}\.(webp|jpg|png)$/.test(path))return '';
    return db.storage.from(bucket).getPublicUrl(path).data.publicUrl;
  }
  function target(b,custom){
    if(b.action==='url'){
      try{
        const u=new URL(b.href);
        if(u.protocol==='https:'&&!u.username&&!u.password)return {url:u.href};
      }catch{}
      return null;
    }
    if(['catalog','sale','set','guide'].includes(b.action))return {action:b.action};
    return b.slot==='kit'&&custom&&b.action==='default'?{action:'set'}:null;
  }
  function setTarget(node,b,custom){
    node.querySelector('.bn-hit')?.remove();
    const cta=node.querySelector('#bannerSet');
    if(cta)cta.classList.toggle('bn-off',custom||b.action!=='default');
    const dest=target(b,custom);
    if(!dest)return;
    const link=document.createElement(dest.url?'a':'button');
    link.className='bn-hit';
    link.setAttribute('aria-label',b.label||node.querySelector('img').alt);
    if(dest.url){
      link.href=dest.url;link.target='_blank';link.rel='noopener noreferrer';
    }else{
      link.type='button';link.onclick=()=>onAction(dest.action);
    }
    node.append(link);
  }
  function paint(b,original){
    const {node,img,src,alt,label}=original;
    const url=imageURL(b.image_path);
    function apply(custom){
      node.classList.toggle('bn-custom',custom);
      img.alt=custom?b.label:alt;
      const name=custom?b.label:label;
      if(name)node.setAttribute('aria-label',name);else node.removeAttribute('aria-label');
      if(!['sale','set','guide'].includes(b.slot))setTarget(node,b,custom);
    }
    apply(!!url);
    img.onerror=()=>{
      img.onerror=null;
      if(src&&url){apply(false);img.src=src}
      else if(!src){links[b.slot]=b.image_path;signature='';render(live)}
    };
    if((url||src)&&img.getAttribute('src')!==(url||src))img.src=url||src;
    node.classList.remove('bn-off');
    return node;
  }
  function render(rows){
    const list=rows.filter(activeNow).filter(b=>!b.slot.startsWith('extra-')||(imageURL(b.image_path)&&links[b.slot]!==b.image_path));
    const key=JSON.stringify(list);
    if(key===signature)return;
    signature=key;
    const ids=new Map(list.map(row=>[row.slot,row]));
    for(const slot of ['hero','sale','set','guide']){
      const original=originals.get(slot);
      if(ids.has(slot))paint(ids.get(slot),original);else original.node.classList.add('bn-off');
    }
    const shortcuts=list.filter(b=>['set','sale'].includes(b.slot));
    shortcuts.forEach(b=>short.append(originals.get(b.slot).node));
    short.classList.toggle('bn-off',!shortcuts.length);
    short.classList.toggle('bn-reordered',shortcuts.length!==2||shortcuts[0]?.slot!=='sale');
    byId('scentGuide').classList.toggle('bn-no-entry',!ids.has('guide'));
    const slides=[],buttons=[];
    list.forEach(b=>{
      if(['hero','sale','set','guide'].includes(b.slot))return;
      let original=originals.get(b.slot);
      if(!original){
        if(!/^extra-[a-f0-9-]{36}$/.test(b.slot))return;
        const node=document.createElement('div'),img=document.createElement('img');
        node.className='volume-carousel-slide';node.dataset.bannerSlot=b.slot;
        img.className='is-loaded';node.append(img);original={node,img,src:null,alt:b.label,label:b.label};
      }
      const n=slides.length;
      slides.push(paint(b,original));
      const dot=document.createElement('button');dot.type='button';dot.className='volume-carousel-dot';
      dot.setAttribute('aria-label',b.label||'Баннер '+(n+1));
      dot.onclick=()=>{show(n);restart()};
      buttons.push(dot);
    });
    track.style.transition='none';track.replaceChildren(...slides);dots.replaceChildren(...buttons);
    wrap.classList.toggle('bn-off',!slides.length);
    dots.classList.toggle('bn-off',slides.length<2);
    show(0);restart();
    requestAnimationFrame(()=>requestAnimationFrame(()=>track.style.removeProperty('transition')));
  }
  async function refresh(){
    if(!db||updating||document.hidden)return;
    updating=true;
    try{
      const {data,error}=await db.from('shop_banners').select('shop,slot,label,enabled,image_path,action,href,starts_at,ends_at,position').eq('shop',shop).eq('enabled',true).order('position');
      if(error||!Array.isArray(data))return;
      live=data.filter(activeNow);
      lastRead=Date.now();render(live);
      try{localStorage.setItem(cache,JSON.stringify(live))}catch{}
    }catch{}finally{updating=false}
  }
  try{
    const previous=JSON.parse(localStorage.getItem(cache));
    if(Array.isArray(previous)&&previous.every(b=>b&&b.shop===shop&&typeof b.slot==='string'))live=previous;
    render(live);
  }catch{live=defaults;signature='';render(live)}
  refresh();
  document.addEventListener('visibilitychange',()=>{
    restart();
    if(!document.hidden){render(live);if(Date.now()-lastRead>5000)refresh()}
  });
  window.addEventListener('pageshow',e=>{if(e.persisted)refresh()});
  setInterval(()=>{if(!document.hidden){render(live);if(Date.now()-lastRead>55000)refresh()}},15000);
};
