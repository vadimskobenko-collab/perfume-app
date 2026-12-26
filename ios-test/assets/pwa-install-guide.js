(() => {
  'use strict';
  const button = document.getElementById('copyInstallURL');
  const input = document.getElementById('installURL');
  const status = document.getElementById('copyInstallStatus');
  if (!button || !input || !status) return;
  button.hidden = false;
  button.addEventListener('click', async () => {
    status.hidden = false;
    try {
      if (!navigator.clipboard?.writeText) throw new Error('Clipboard unavailable');
      await navigator.clipboard.writeText(input.value);
      status.textContent = 'Ссылка скопирована. Откройте Safari и вставьте её в адресную строку.';
    } catch {
      document.getElementById('safariFallback').open = true;
      input.focus();
      input.select();
      input.setSelectionRange(0, input.value.length);
      status.textContent = 'Удерживайте выделенную ссылку и выберите «Скопировать». Затем вставьте её в Safari.';
    }
  });
})();
