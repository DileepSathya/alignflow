window.copyVclearPlanNote = async function (text, html) {
  if (navigator.clipboard?.write && window.ClipboardItem) {
    try {
      await navigator.clipboard.write([new ClipboardItem({
        'text/plain': new Blob([text], {type: 'text/plain'}),
        'text/html': new Blob([html], {type: 'text/html'}),
      })]);
      return;
    } catch {
      // Some browser policies only allow copying through a copy event.
    }
  }

  let copied = false;
  function onCopy(event) {
    if (!event.clipboardData) return;
    event.clipboardData.setData('text/plain', text);
    event.clipboardData.setData('text/html', html);
    event.preventDefault();
    event.stopImmediatePropagation();
    copied = true;
  }
  document.addEventListener('copy', onCopy, true);
  try {
    if (!document.execCommand('copy') || !copied) throw new Error('Copy denied');
  } finally {
    document.removeEventListener('copy', onCopy, true);
  }
};
