(() => {
  'use strict';

  let targets = [];
  let items = [];
  let cycle;
  let commandOnly = false;
  const chatInput = '#app .chat-input textarea';
  const commandName = /^\/[\w+.\-]+$/;
  const argumentValue = /^[\w+.\-]+$/;
  const giveItemInput = /^\/giveitem\s+(?:me|[1-9]\d*)\s+(\S*)$/;

  window.addEventListener('message', ({ data }) => {
    if (data?.type === 'ON_NEXORY_CHAT_CLOSE') {
      const input = document.querySelector(chatInput);
      input?.dispatchEvent(new KeyboardEvent('keyup', { key: 'Escape', bubbles: true }));
      return;
    }
    if (data?.type === 'ON_NEXORY_CHAT_MODE') {
      commandOnly = data.commandOnly === true;
      targets = [];
      items = [];
      cycle = undefined;
    }
    if (!commandOnly) return;
    if (data?.type === 'ON_OPEN') {
      requestAnimationFrame(() => {
        const input = document.querySelector(chatInput);
        if (!commandOnly || !input || input.value !== '') return;
        input.setRangeText('/', 0, 0, 'end');
        input.dispatchEvent(new Event('input', { bubbles: true }));
      });
    }
    if (data?.type === 'ON_OPEN' || data?.type === 'ON_SUGGESTION_REMOVE') {
      cycle = undefined;
      if (data.name === '/giveitem') targets = [];
    }
    if (data?.type === 'ON_PTECH_GIVEITEM_TARGETS') {
      targets = Array.isArray(data.players) ? data.players : [];
      if (!targets.length) cycle = undefined;
    }
    if (data?.type === 'ON_PTECH_GIVEITEM_ITEMS') {
      items = Array.isArray(data.items) ? data.items : [];
    }
  });

  function getCandidates(input) {
    const value = input.value;
    if (commandName.test(value)) {
      const rows = input.closest('#app').querySelectorAll('.suggestions .suggestion > p > span:first-child');
      const matches = Array.from(rows, (row) => row.textContent.trim())
        .filter((name) => commandName.test(name) && name.startsWith(value));
      return { start: 0, matches };
    }

    const start = value.search(/\S*$/);
    const commandAndArguments = value.slice(0, start).trim().split(/\s+/);
    if (commandAndArguments[0] !== '/giveitem' || !targets.length) return { start, matches: [] };

    const prefix = value.slice(start).normalize('NFKC').toLowerCase();
    if (giveItemInput.test(value)) {
      const matches = items.filter(({ name, label }) =>
        name.toLowerCase().includes(prefix) || label.normalize('NFKC').toLowerCase().includes(prefix)
      ).map(({ name }) => name);
      return { start, matches };
    }

    const choices = commandAndArguments.length === 1 ? targets : commandAndArguments.length === 3 ? ['1'] : [];
    return {
      start,
      matches: choices.filter((choice) => argumentValue.test(choice) && choice.toLowerCase().startsWith(prefix)),
    };
  }

  document.addEventListener('keydown', (event) => {
    if (!commandOnly) return;
    const input = event.target;
    if (!(input instanceof HTMLTextAreaElement) || !input.matches(chatInput)) return;

    const value = input.value;
    if (event.key !== 'Tab' || event.shiftKey || event.ctrlKey || event.altKey || event.metaKey ||
        event.isComposing || event.keyCode === 229 ||
        input.selectionStart !== value.length || input.selectionEnd !== value.length) {
      cycle = undefined;
      return;
    }

    if (cycle?.input === input && cycle.value === value) {
      if (!event.repeat) cycle.index = (cycle.index + 1) % cycle.matches.length;
    } else {
      const { start, matches } = getCandidates(input);
      if (!matches.length) {
        cycle = undefined;
        return;
      }

      cycle = { input, start, matches, index: Math.max(0, matches.indexOf(value.slice(start))) };
    }

    event.preventDefault();
    event.stopPropagation();
    const completion = cycle.matches[cycle.index];
    cycle.value = value.slice(0, cycle.start) + completion;
    if (input.value === cycle.value) return;

    input.setRangeText(completion, cycle.start, value.length, 'end');
    input.dispatchEvent(new Event('input', { bubbles: true }));
  }, { capture: true });

  document.addEventListener('input', ({ target, isComposing }) => {
    if (!commandOnly) return;
    if (!(target instanceof HTMLTextAreaElement) || !target.matches(chatInput)) return;
    if (!isComposing) {
      const slashCount = target.value.match(/^\/*/)[0].length;
      if (slashCount !== 1) {
        target.setRangeText('/', 0, slashCount, 'preserve');
        if (target.selectionEnd === 0) target.setSelectionRange(1, 1);
      }
    }
    if (cycle?.value !== target.value) cycle = undefined;
  }, { capture: true });
})();
