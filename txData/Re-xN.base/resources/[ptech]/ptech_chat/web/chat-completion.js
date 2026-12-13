(() => {
  'use strict';

  const argumentsByCommand = new Map();
  let items = [];
  const chatInput = '#app .chat-input textarea';
  const commandName = /^\/[\w+.\-]+$/;
  const argumentValue = /^[\w+.\-]+$/;
  const giveItemInput = /^\/giveitem\s+(?:me|[1-9]\d*)\s+(\S*)$/;
  let cycle;
  let pickedValue;
  let altHeld = false;

  const picker = document.createElement('aside');
  picker.id = 'ptech-chat-item-picker';
  picker.hidden = true;
  picker.setAttribute('aria-label', 'アイテム候補');
  const heading = document.createElement('h2');
  heading.textContent = 'アイテム候補';
  const mouseHint = document.createElement('small');
  mouseHint.textContent = 'Alt長押しでクリック';
  const itemList = document.createElement('div');
  itemList.className = 'ptech-item-list';
  picker.append(heading, mouseHint, itemList);
  document.body.append(picker);

  const chatVisibility = new MutationObserver(() => {
    if (!document.querySelector(chatInput)?.getClientRects().length) showPicker(false);
  });

  function showPicker(visible, input) {
    if (visible === !picker.hidden) return;
    picker.hidden = !visible;
    if (visible) {
      chatVisibility.observe(input.closest('.chat-input'), { attributes: true, attributeFilter: ['style'] });
    } else {
      chatVisibility.disconnect();
    }
    sendPickerState();
  }

  function sendPickerState() {
    fetch('https://ptech_chat/ptechItemPicker', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ visible: !picker.hidden, altHeld }),
    }).catch(() => {});
  }

  function updateAlt(held) {
    if (altHeld === held) return;
    altHeld = held;
    if (!picker.hidden) sendPickerState();
  }

  document.addEventListener('keydown', (event) => updateAlt(event.altKey));
  document.addEventListener('keyup', (event) => updateAlt(event.altKey));
  window.addEventListener('blur', () => updateAlt(false));

  function updateItemPicker(input = document.querySelector(chatInput)) {
    const match = input?.value.match(giveItemInput);
    if (!match || input.value === pickedValue || !items.length || !input.getClientRects().length) {
      showPicker(false);
      return;
    }

    const query = match[1].normalize('NFKC').toLowerCase();
    const matches = items.filter(({ name, label }) =>
      name.toLowerCase().includes(query) || label.normalize('NFKC').toLowerCase().includes(query)
    );
    const rows = matches.slice(0, 60).map((item) => {
      const button = document.createElement('button');
      button.type = 'button';
      const image = document.createElement('img');
      image.alt = '';
      image.loading = 'lazy';
      if (/^(?:nui:\/\/|https:\/\/cfx-nui-)[\w.-]+\//.test(item.image)) {
        image.src = item.image.replace(/^nui:\/\//, 'https://cfx-nui-');
      }
      image.addEventListener('error', () => { image.style.visibility = 'hidden'; }, { once: true });

      const details = document.createElement('span');
      const label = document.createElement('span');
      label.textContent = item.label;
      const id = document.createElement('small');
      id.textContent = item.name;
      details.append(label, id);
      button.append(image, details);
      button.addEventListener('mousedown', (event) => event.preventDefault());
      button.addEventListener('click', (event) => {
        const current = input.value.match(giveItemInput);
        if (!event.altKey || !current || !input.getClientRects().length) return;
        input.setRangeText(item.name, input.value.length - current[1].length, input.value.length, 'end');
        pickedValue = input.value;
        input.focus();
        input.dispatchEvent(new Event('input', { bubbles: true }));
      });
      return button;
    });
    if (!rows.length || matches.length > rows.length) {
      const hint = document.createElement('small');
      hint.textContent = rows.length ? '入力して候補を絞り込む' : '一致するアイテムがありません';
      rows.push(hint);
    }
    itemList.replaceChildren(...rows);
    itemList.scrollTop = 0;
    showPicker(true, input);
  }

  window.addEventListener('message', ({ data }) => {
    if (data?.type === 'ON_OPEN') {
      cycle = undefined;
      pickedValue = undefined;
    }
    if (data?.type === 'ON_SUGGESTION_REMOVE') {
      argumentsByCommand.delete(data.name);
      cycle = undefined;
      if (data.name === '/giveitem') {
        items = [];
        showPicker(false);
      }
    }
    if (data?.type === 'ON_SUGGESTION_ADD') {
      const suggestions = Array.isArray(data.suggestion) ? data.suggestion : [data.suggestion];
      for (const suggestion of suggestions) {
        if (commandName.test(suggestion?.name) && Array.isArray(suggestion.ptechArguments)) {
          argumentsByCommand.set(suggestion.name, suggestion.ptechArguments);
        }
        if (suggestion?.name === '/giveitem' && Array.isArray(suggestion.ptechItems)) {
          items = suggestion.ptechItems;
          updateItemPicker();
        }
      }
    }
  });

  function getCandidates(input) {
    const value = input.value;
    if (commandName.test(value)) {
      // Keep the original visible candidates as the input changes during completion.
      const rows = input.closest('#app').querySelectorAll('.suggestions .suggestion > p > span:first-child');
      const matches = Array.from(rows, (row) => row.textContent.trim())
        .filter((name) => commandName.test(name) && name.startsWith(value));
      return { start: 0, matches };
    }

    const start = value.search(/\S*$/);
    const commandAndArguments = value.slice(0, start).trim().split(/\s+/);
    const choices = argumentsByCommand.get(commandAndArguments[0])?.[commandAndArguments.length - 1];
    const prefix = value.slice(start).toLowerCase();
    const matches = Array.isArray(choices) ? choices.filter((choice) =>
      typeof choice === 'string' && argumentValue.test(choice) && choice.toLowerCase().startsWith(prefix)
    ) : [];
    return { start, matches };
  }

  document.addEventListener('keydown', (event) => {
    const input = event.target;
    if (!(input instanceof HTMLTextAreaElement) || !input.matches(chatInput)) return;

    const value = input.value;
    if (event.key !== 'Tab' || event.shiftKey || event.ctrlKey || event.altKey || event.metaKey ||
        event.isComposing || event.keyCode === 229 ||
        input.selectionStart !== value.length || input.selectionEnd !== value.length) {
      cycle = undefined;
      return;
    }

    if (cycle?.input === input && cycle.value === value && cycle.matches.length > 1) {
      if (!event.repeat) cycle.index = (cycle.index + 1) % cycle.matches.length;
    } else {
      cycle = undefined;
      const { start, matches } = getCandidates(input);
      if (!matches.length) return;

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

  document.addEventListener('input', ({ target }) => {
    if (!(target instanceof HTMLTextAreaElement) || !target.matches(chatInput)) return;
    if (cycle?.value !== target.value) cycle = undefined;
    if (pickedValue !== target.value) pickedValue = undefined;
    updateItemPicker(target);
  }, { capture: true });

  updateItemPicker();
})();
