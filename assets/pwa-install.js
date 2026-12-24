(() => {
  'use strict';
  const base = new URL('./', document.currentScript.src);
  const scope = new URL('../', base);
  const standalone = () => matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
  const installPage = document.body.dataset.pwaPage === 'install';
  if ('serviceWorker' in navigator && isSecureContext) {
    navigator.serviceWorker.register(new URL('sw.js', scope), {scope: scope.pathname, updateViaCache:'none'}).catch(() => {});
  }
  if (standalone() && installPage) { location.replace(scope.href); return; }
  const link = document.getElementById('pwaInstallLink');
  if (link) {
    link.hidden = standalone();
    link.addEventListener('click', event => {
      const tg = window.Telegram?.WebApp;
      if (tg?.initData && typeof tg.openLink === 'function') {
        event.preventDefault();
        try { tg.openLink(link.href); } catch { location.href = link.href; }
      }
    });
  }
  if (!installPage) return;
  const ios = /iPad|iPhone|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const android = /Android/i.test(navigator.userAgent);
  document.getElementById('pwaIOS').hidden = android;
  document.getElementById('pwaAndroid').hidden = ios;
  const button = document.getElementById('pwaNativeInstall');
  let promptEvent = null;
  window.addEventListener('beforeinstallprompt', event => {
    event.preventDefault(); promptEvent = event; button.hidden = false;
  });
  button.addEventListener('click', async () => {
    if (!promptEvent) return;
    const event = promptEvent; promptEvent = null; button.hidden = true;
    try { await event.prompt(); await event.userChoice; } catch {}
  });
  window.addEventListener('appinstalled', () => { button.hidden = true; promptEvent = null; });
  const copy = document.getElementById('pwaCopy');
  copy.addEventListener('click', async () => {
    try { await navigator.clipboard.writeText(location.origin + scope.pathname + 'install.html'); copy.textContent = 'Ссылка скопирована'; }
    catch { document.getElementById('pwaCopyFallback').hidden = false; }
  });
})();