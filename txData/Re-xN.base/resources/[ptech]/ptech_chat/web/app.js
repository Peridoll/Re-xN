'use strict';

const byId = (id) => document.getElementById(id);
const palette = byId('palette');
const commandForm = byId('command-form');
const giveForm = byId('give-form');
const commandsMode = byId('commands-mode');
const itemsMode = byId('items-mode');
const shortcutMode = byId('shortcut-mode');
const shortcutForm = byId('shortcut-form');
const shortcutInput = byId('shortcut-key');
const saveShortcutButton = byId('save-shortcut');
const shortcutStatus = byId('shortcut-status');
const commandInput = byId('command');
const itemQuery = byId('item-query');
const targetInput = byId('target');
const countInput = byId('count');
const commandStatus = byId('command-status');
const itemStatus = byId('item-status');
const reloadItems = byId('reload-items');
const giveButton = byId('give-button');
const preview = byId('give-preview');
const limit = 10;

let session = 0;
let commandNames = [];
let items = null;
let chosenItem = null;
let itemTimeout;
let submitting = false;
let shortcut = '';
let shortcutAvailable = false;
let savingShortcut = false;

const normalize = (text) => text.normalize('NFKC').toLowerCase();

function post(endpoint, data = {}) {
  return fetch(`https://${GetParentResourceName()}/${endpoint}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify({ session, ...data }),
  }).then((response) => {
    if (!response.ok) throw new Error('NUI request failed');
    return response.json();
  });
}

function rank(value, query) {
  const match = normalize(value);
  if (match === query) return 0;
  if (match.startsWith(query)) return 1;
  return match.includes(query) ? 2 : 3;
}

function findMatches(entries, query, fields) {
  return entries.map((entry) => ({
    entry,
    rank: Math.min(...fields(entry).map((field) => rank(field, query))),
  })).filter((match) => match.rank < 3)
    .sort((left, right) => left.rank - right.rank)
    .slice(0, limit)
    .map((match) => match.entry);
}

function resultList(element, input, choose) {
  let entries = [];
  let active = 0;

  function highlight(index, scroll) {
    element.children[active]?.firstElementChild.classList.remove('active');
    active = index;
    const row = element.children[active]?.firstElementChild;
    row?.classList.add('active');
    if (scroll) row?.scrollIntoView({ block: 'nearest' });
  }

  input.addEventListener('keydown', (event) => {
    if (event.isComposing || event.keyCode === 229 || !entries.length) return;
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault();
      const step = event.key === 'ArrowDown' ? 1 : -1;
      highlight((active + step + entries.length) % entries.length, true);
    }
    if (event.key === 'Tab' && !event.shiftKey && choose(entries[active], event.key)) {
      event.preventDefault();
    }
  });

  return {
    selected: () => entries[active],
    render(nextEntries, getText) {
      entries = nextEntries;
      active = 0;
      const rows = entries.map((entry) => {
        const row = document.createElement('li');
        const button = document.createElement('button');
        button.type = 'button';
        for (const text of getText(entry)) {
          const label = document.createElement('span');
          label.textContent = text;
          button.append(label);
        }
        button.addEventListener('click', () => choose(entry, 'click'));
        row.append(button);
        return row;
      });
      element.replaceChildren(...rows);
      highlight(active, false);
    },
  };
}

const commandResults = resultList(byId('commands'), commandInput, (name, key) => {
  const completed = `/${name} `;
  if (key === 'Tab' && commandInput.value === completed) return false;
  commandInput.value = completed;
  commandInput.focus();
  commandInput.setSelectionRange(completed.length, completed.length);
  renderCommands();
  return true;
});

function selectItem(item, key) {
  if (key === 'Tab' && (chosenItem === item || !itemQuery.value.trim())) return false;
  chosenItem = item;
  itemQuery.value = item.name;
  renderItems();
  updateGivePreview();
  targetInput.focus();
  return true;
}

const itemResults = resultList(byId('items'), itemQuery, selectItem);

function renderCommands() {
  const [name = '', ...args] = commandInput.value.trimStart().replace(/^\//, '').split(/\s+/);
  const matches = args.some(Boolean) ? [] : findMatches(commandNames, normalize(name), (entry) => [entry]);
  commandResults.render(matches, (entry) => [`/${entry}`]);
  commandStatus.textContent = matches.length || args.some(Boolean) ? '' : '候補がありません';
}

function renderItems() {
  const matches = items ? findMatches(items, normalize(itemQuery.value.trim()), (item) => [item.name, item.label]) : [];
  itemResults.render(matches, (item) => [item.label, item.name]);
  if (items) itemStatus.textContent = matches.length ? '' : '一致するアイテムがありません';
}

function mergeCommands(names) {
  const combined = new Map(commandNames.map((name) => [normalize(name), name]));
  for (const name of Array.isArray(names) ? names : []) {
    if (normalize(name) !== 'chatcmd') combined.set(normalize(name), name);
  }
  commandNames = [...combined.values()].sort((left, right) => left.localeCompare(right));
  renderCommands();
}

function updateGivePreview() {
  const target = targetInput.value;
  const count = countInput.valueAsNumber;
  const valid = chosenItem && targetInput.validity.valid && (target === 'me' || Number(target) > 0)
    && countInput.validity.valid && Number.isInteger(count);

  giveButton.disabled = !valid;
  preview.value = valid ? `/giveitem ${target} ${chosenItem.name} ${count}` : (
    chosenItem ? '対象と個数を入力' : 'アイテムを選択'
  );
}

function showItemsError(message, retry) {
  clearTimeout(itemTimeout);
  itemTimeout = undefined;
  itemStatus.textContent = message;
  reloadItems.hidden = !retry;
}

function loadItems() {
  if (items || itemTimeout) return;
  const currentSession = session;
  reloadItems.hidden = true;
  itemStatus.textContent = 'アイテム一覧を読み込み中…';
  itemTimeout = setTimeout(() => showItemsError('アイテム一覧を取得できませんでした', true), 5000);
  post('items').then((result) => {
    if (!result.ok && currentSession === session && !palette.hidden) {
      showItemsError('アイテム一覧を取得できませんでした', true);
    }
  }).catch(() => {
    if (currentSession === session && !palette.hidden) showItemsError('アイテム一覧を取得できませんでした', true);
  });
}

function setMode(mode) {
  commandForm.hidden = mode !== 'commands';
  giveForm.hidden = mode !== 'items';
  shortcutForm.hidden = mode !== 'shortcut';
  commandsMode.setAttribute('aria-pressed', String(mode === 'commands'));
  itemsMode.setAttribute('aria-pressed', String(mode === 'items'));
  shortcutMode.setAttribute('aria-pressed', String(mode === 'shortcut'));
  if (mode === 'items') {
    itemQuery.focus();
    loadItems();
  } else if (mode === 'shortcut') {
    shortcutInput.focus();
  } else {
    commandInput.focus();
  }
}

function updateShortcutControls() {
  shortcutInput.disabled = savingShortcut || (!shortcutAvailable && !shortcut);
  saveShortcutButton.disabled = shortcutInput.disabled || shortcutInput.value === shortcut;
}

function loadShortcut(data) {
  shortcut = data?.key || '';
  shortcutAvailable = data?.available === true;
  savingShortcut = false;
  shortcutInput.replaceChildren(new Option('未設定', ''));
  for (const key of data?.options || []) {
    const option = new Option(key, key);
    option.disabled = !shortcutAvailable;
    shortcutInput.add(option);
  }
  shortcutInput.value = shortcut;
  shortcutStatus.textContent = shortcutAvailable ? '' : 'この環境ではキーによる起動を利用できません。';
  updateShortcutControls();
}

async function execute(command, status) {
  if (submitting || !command.trim()) return;
  submitting = true;
  const currentSession = session;
  try {
    if (!(await post('execute', { command })).ok) throw new Error('Command rejected');
  } catch {
    if (currentSession === session && !palette.hidden) {
      status.textContent = 'コマンドを実行できませんでした。入力内容を確認してください。';
    }
  } finally {
    if (currentSession === session) submitting = false;
  }
}

function requestClose() {
  post('close').catch(() => {});
}

commandsMode.addEventListener('click', () => setMode('commands'));
itemsMode.addEventListener('click', () => setMode('items'));
shortcutMode.addEventListener('click', () => setMode('shortcut'));
shortcutInput.addEventListener('change', () => {
  shortcutStatus.textContent = '';
  updateShortcutControls();
});
shortcutForm.addEventListener('submit', async (event) => {
  event.preventDefault();
  if (saveShortcutButton.disabled) return;

  const currentSession = session;
  const key = shortcutInput.value;
  savingShortcut = true;
  updateShortcutControls();
  try {
    const result = await post('saveShortcut', { key });
    if (!result.ok) throw new Error('Shortcut rejected');
    if (currentSession === session && !palette.hidden) {
      shortcut = result.key;
      shortcutStatus.textContent = shortcut ? 'キーを保存しました。' : 'キーの割り当てを解除しました。';
    }
  } catch {
    if (currentSession === session && !palette.hidden) {
      shortcutStatus.textContent = 'キー設定を保存できませんでした。';
    }
  } finally {
    if (currentSession === session) {
      savingShortcut = false;
      updateShortcutControls();
    }
  }
});
byId('close').addEventListener('click', requestClose);
reloadItems.addEventListener('click', loadItems);
commandInput.addEventListener('input', renderCommands);
itemQuery.addEventListener('input', () => {
  chosenItem = null;
  renderItems();
  updateGivePreview();
});
targetInput.addEventListener('input', updateGivePreview);
countInput.addEventListener('input', updateGivePreview);

commandForm.addEventListener('submit', (event) => {
  event.preventDefault();
  execute(commandInput.value, commandStatus);
});

itemQuery.addEventListener('keydown', (event) => {
  if (event.key !== 'Enter' || event.isComposing || event.keyCode === 229) return;
  event.preventDefault();
  const item = itemResults.selected();
  if (item) selectItem(item, event.key);
});

giveForm.addEventListener('submit', (event) => {
  event.preventDefault();
  if (!giveButton.disabled) execute(preview.value, itemStatus);
});

document.addEventListener('keydown', (event) => {
  if (!palette.hidden && event.key === 'Escape' && !event.isComposing && event.keyCode !== 229) {
    event.preventDefault();
    requestClose();
  }
});

window.addEventListener('message', ({ data }) => {
  if (data?.type === 'open') {
    session = data.session;
    palette.hidden = false;
    itemsMode.hidden = true;
    commandForm.reset();
    giveForm.reset();
    commandNames = [];
    items = null;
    chosenItem = null;
    submitting = false;
    itemStatus.textContent = '';
    reloadItems.hidden = true;
    loadShortcut(data.shortcut);
    mergeCommands(data.commands);
    renderItems();
    updateGivePreview();
    setMode('commands');
    return;
  }
  if (data?.type === 'close') {
    palette.hidden = true;
    clearTimeout(itemTimeout);
    itemTimeout = undefined;
    return;
  }
  if (palette.hidden || data?.session !== session) return;
  if (data.type === 'commands') {
    mergeCommands(data.commands);
    itemsMode.hidden = data.canGive !== true;
  }
  if (data.type === 'items') {
    if (Array.isArray(data.items)) {
      items = data.items;
      showItemsError('', false);
      renderItems();
    } else if (data.reason === 'denied') {
      showItemsError('アイテム付与の権限がありません', false);
    } else {
      showItemsError('インベントリが準備中です', true);
    }
  }
});

post('ready').catch(() => {});
