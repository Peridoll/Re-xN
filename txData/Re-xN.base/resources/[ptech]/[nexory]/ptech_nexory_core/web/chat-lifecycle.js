window.addEventListener('message', ({ data }) => {
  if (data?.type !== 'ON_NEXORY_CHAT_CLOSE') return;

  document.querySelector('#app .chat-input textarea')?.dispatchEvent(
    new KeyboardEvent('keyup', { key: 'Escape', bubbles: true }),
  );
});
