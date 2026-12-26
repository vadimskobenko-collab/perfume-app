(() => {
  'use strict';
  const base=new URL('./',document.currentScript.src),scope=new URL('../',base);
  const byId=id=>document.getElementById(id);
  const standalone=()=>matchMedia('(display-mode: standalone)').matches||navigator.standalone===true;
  const installPage=document.body.dataset.pwaPage==='install';
  function detect(n){const ua=n.userAgent||"",platform=n.userAgentData?.platform||"",legacy=n.platform||"";if(/Android/i.test(ua)||/^Android$/i.test(platform))return "android";if(/iPhone|iPad|iPod/i.test(ua)||/^(iOS|iPadOS)$/i.test(platform)||/iPhone|iPad|iPod/i.test(legacy)||(legacy==="MacIntel"&&n.maxTouchPoints>1))return "ios";return "other";}
  const platform=installPage&&document.documentElement.dataset.installPlatform||detect(navigator);
  const android=platform==='android';
  const ios=platform==='ios';
  if(standalone()&&installPage){location.replace(scope.href);return}
  const link=byId('pwaInstallLink'),button=byId('pwaNativeInstall'),chrome=byId('openChrome'),done=byId('installDone');
  if(installPage){
    byId('pwaIOS').hidden=!ios;
    byId('pwaAndroid').hidden=!android;
    if(byId('pwaOther'))byId('pwaOther').hidden=ios||android;
    byId('openSafari').hidden=!ios;
    chrome.hidden=!android;
  }
  let promptEvent=null,installed=false;
  async function promptInstall(){
    if(!promptEvent)return false;
    const event=promptEvent;promptEvent=null;
    if(button)button.hidden=true;
    try{await event.prompt();const choice=await event.userChoice;
      if(choice.outcome==='accepted'){if(done){done.textContent='Установка подтверждена. Откройте приложение с главного экрана.';done.hidden=false}return true}
    }catch{}
    if(chrome&&!installed)chrome.hidden=false;
    return false;
  }
  if(android&&!standalone()){
    window.addEventListener('beforeinstallprompt',event=>{
      event.preventDefault();promptEvent=event;
      if(button)button.hidden=false;if(chrome)chrome.hidden=true;
    });
    if(button)button.addEventListener('click',()=>{void promptInstall()});
    window.addEventListener('appinstalled',()=>{installed=true;promptEvent=null;if(button)button.hidden=true;if(chrome)chrome.hidden=true;if(link)link.hidden=true;if(done){done.textContent='Приложение установлено. Откройте его с главного экрана.';done.hidden=false}});
  }
  if(link){
    link.hidden=standalone();
    link.addEventListener('click',event=>{
      if(android&&promptEvent){event.preventDefault();void promptInstall();return}
      const tg=window.Telegram?.WebApp;
      if(tg?.initData&&typeof tg.openLink==='function'){try{tg.openLink(link.href,{try_instant_view:false});event.preventDefault()}catch{}}
    });
  }
  if('serviceWorker' in navigator&&isSecureContext)navigator.serviceWorker.register(new URL('sw.js',scope),{scope:scope.pathname,updateViaCache:'none'}).catch(()=>{});
})();