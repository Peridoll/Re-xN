(() => {
  'use strict';

  const chat = document.getElementById('standard-chat');
  window.addEventListener('message', ({ data }) => {
    if (typeof data?.type === 'string' && data.type.startsWith('ON_')) {
      chat.contentWindow.postMessage(data, window.location.origin);
    }
  });
  chat.src = '../lib/chat/dist/ui.html';
})();
