(() => {
  'use strict';

  const pager = document.getElementById('nexory-pager');
  const input = document.getElementById('pager-command');
  const preview = document.getElementById('pager-candidate');
  const counter = document.getElementById('pager-count');
  const book = document.getElementById('pager-book');
  const bookList = document.getElementById('pager-book-list');
  const adminBook = document.getElementById('pager-admin-book');
  const adminList = document.getElementById('pager-admin-list');
  const adminHint = document.getElementById('pager-admin-hint');
  const commands = new Map();
  const knownUsage = {
    '/resource_manager': 'リソースマネージャーを開く',
    '/resourcemanager': 'リソースマネージャーを開く',
    '/giveitem': '<プレイヤーID> <アイテム名> [個数] [タイプ]',
  };
  const history = [];
  const historyLimit = 50;
  // FiveM pairs +command and -command for key presses and releases.
  const commandName = /^\/(?![+-]|ptech_keys$)[\w+.\-]+$/i;
  const argumentValue = /^[\w+.\-]+$/;
  const giveItemInput = /^\/giveitem\s+(?:me|[1-9]\d*)\s+\S*$/i;
  let session;
  let commandAccess;
  let cycle;
  let historyOffset = 0;
  let draft = '/';
  let closeTimer;
  let bookTimer;
  let bookHeldKey;
  let bookIndex = 0;
  let bookFilter = '';
  let targets = [];
  let items = [];

  function registerSuggestions(suggestions) {
    for (const suggestion of Array.isArray(suggestions) ? suggestions : [suggestions]) {
      if (!commandName.test(suggestion?.name ?? '')) continue;
      const prior = commands.get(suggestion.name.toLowerCase());
      commands.set(suggestion.name.toLowerCase(), {
        name: suggestion.name,
        help: typeof suggestion.help === 'string' && suggestion.help.trim() || prior?.help,
        params: Array.isArray(suggestion.params) ? suggestion.params : prior?.params,
      });
    }
  }

  function findCandidates(value) {
    if (!commandAccess) return { start: 0, matches: [] };

    if (value === '/' || commandName.test(value)) {
      const prefix = value.toLowerCase();
      const matches = [...commands.values()].map(({ name }) => name)
        .filter((name) => !commandAccess[name.toLowerCase()] && name.toLowerCase().startsWith(prefix))
        .sort((left, right) => left.localeCompare(right));
      return { start: 0, matches };
    }

    const start = value.search(/\S*$/);
    const preceding = value.slice(0, start).trim().split(/\s+/);
    if (preceding[0].toLowerCase() !== '/giveitem' || !targets.length) return { start, matches: [] };

    const prefix = value.slice(start).normalize('NFKC').toLowerCase();
    if (giveItemInput.test(value)) {
      const matches = items.filter(({ name, label }) =>
        name.toLowerCase().includes(prefix) || label.normalize('NFKC').toLowerCase().includes(prefix),
      ).map(({ name }) => name);
      return { start, matches };
    }

    const choices = preceding.length === 1 ? targets : preceding.length === 3 ? ['1'] : [];
    const matches = choices.filter((choice) => argumentValue.test(choice) && choice.toLowerCase().startsWith(prefix));
    return { start, matches };
  }

  function commandUsage(name, entry) {
    const syntax = entry.params?.filter((param) => param?.name).map((param) =>
      param.optional ? '[' + param.name + ']' : '<' + param.name + '>',
    ).join(' ');
    return knownUsage[name] || syntax || entry.help || 'Enter で実行';
  }

  function usageHint(value) {
    const [command, ...args] = value.split(/\s+/);
    if (command === '/') return 'コマンド名を入力';
    const name = command.toLowerCase();
    const entry = commands.get(name);
    if (!entry || commandAccess?.[name] === 'hidden') return '候補なし';

    const param = entry.params?.[args.length - 1];
    if (param?.name) return param.help ? param.name + ' · ' + param.help : param.name;

    return commandUsage(name, entry);
  }

  function pagerIsOpen() {
    return !pager.hidden && !pager.classList.contains('is-closing');
  }

  function render() {
    if (!pagerIsOpen()) return;

    const { start, matches } = cycle ?? findCandidates(input.value);
    const index = cycle?.index ?? 0;
    const candidate = matches[index];
    const showCandidate = !!candidate && candidate.toLowerCase() !== input.value.slice(start).toLowerCase();
    preview.textContent = showCandidate ? candidate : usageHint(input.value);
    preview.title = preview.textContent;
    preview.classList.toggle('is-candidate', showCandidate);
    counter.textContent = showCandidate || matches.length > 1 ? (index + 1) + '/' + matches.length : '';
  }

  function animateClose() {
    if (!pagerIsOpen()) return;
    closeBook();
    pager.classList.add('is-closing');
    input.blur();
    closeTimer = setTimeout(finishCloseAnimation, 320);
  }

  function finishCloseAnimation() {
    clearTimeout(closeTimer);
    if (pager.classList.contains('is-closing')) pager.hidden = true;
  }

  function hidePager() {
    animateClose();
    cycle = undefined;
    session = undefined;
  }

  function showPager(newSession, value = '/') {
    closeBook();
    clearTimeout(closeTimer);
    session = newSession;
    cycle = undefined;
    historyOffset = 0;
    draft = value;
    input.value = value;
    pager.classList.remove('is-closing');
    pager.hidden = false;
    input.focus({ preventScroll: true });
    input.setSelectionRange(value.length, value.length);
    render();
  }

  function rememberCommand(message) {
    const command = message.trimEnd();
    if (!commandName.test(command.split(/\s+/, 1)[0]) || history.at(-1) === command) return;

    history.push(command);
    if (history.length > historyLimit) history.shift();
  }

  function browseHistory(step) {
    const next = Math.max(0, Math.min(history.length, historyOffset + step));
    if (next === historyOffset) return;

    if (historyOffset === 0) draft = input.value;
    historyOffset = next;
    cycle = undefined;
    input.value = next === 0 ? draft : history[history.length - next];
    input.setSelectionRange(input.value.length, input.value.length);
    render();
  }

  function clearBookTimer() {
    clearTimeout(bookTimer);
    bookTimer = undefined;
  }

  function closeBook() {
    clearBookTimer();
    bookHeldKey = undefined;
    adminBook.hidden = true;
    book.hidden = true;
  }

  function activeBookList() {
    return adminBook.hidden ? bookList : adminList;
  }

  function renderBookList(list, admin) {
    const entries = commandAccess ? [...commands.values()].filter((entry) => {
      const name = entry.name.toLowerCase();
      const access = commandAccess[name];
      return name.startsWith(bookFilter) && (admin ? access === 'admin' : !access);
    }) : [];
    entries.sort((left, right) => left.name.localeCompare(right.name));
    list.replaceChildren(...entries.map((entry) => {
      const row = document.createElement('li');
      const name = document.createElement('strong');
      const usage = document.createElement('span');
      row.dataset.command = entry.name;
      name.textContent = entry.name;
      usage.textContent = commandUsage(entry.name.toLowerCase(), entry);
      row.append(name, usage);
      return row;
    }));
    if (!entries.length) {
      const empty = document.createElement('li');
      empty.textContent = commandAccess ? '該当するコマンドがありません' : 'コマンドを読み込み中…';
      list.append(empty);
    }
  }

  function renderBook() {
    if (book.hidden) return;

    renderBookList(bookList, false);
    if (!adminBook.hidden) renderBookList(adminList, true);
    adminHint.hidden = !adminBook.hidden || !commandAccess || !Object.values(commandAccess).includes('admin');
    moveBookSelection(0);
  }

  function moveBookSelection(step) {
    const rows = activeBookList().children;
    if (!rows[0]?.dataset.command) {
      bookIndex = 0;
      return;
    }

    rows[bookIndex]?.classList.remove('is-selected');
    bookIndex = Math.max(0, Math.min(rows.length - 1, bookIndex + step));
    rows[bookIndex].classList.add('is-selected');
    rows[bookIndex].scrollIntoView({ block: 'nearest' });
  }

  function selectBookCommand() {
    const command = activeBookList().children[bookIndex]?.dataset.command;
    if (!command) return;

    closeBook();
    cycle = undefined;
    input.value = command;
    input.setSelectionRange(command.length, command.length);
    render();
  }

  function armBook(key, openBook) {
    clearBookTimer();
    const openingSession = session;
    bookTimer = setTimeout(() => {
      if (!pagerIsOpen() || session !== openingSession) return;

      bookHeldKey = key;
      bookIndex = 0;
      bookFilter = '';
      openBook.hidden = false;
      renderBook();
    }, 450);
  }

  async function finish(canceled) {
    if (!pagerIsOpen() || session === undefined) return;
    const pagerSession = session;
    const message = input.value;
    animateClose();
    cycle = undefined;

    try {
      const response = await fetch('https://' + GetParentResourceName() + '/chatResult', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify({ message, canceled, pagerSession }),
      });
      if (!response.ok) throw new Error('Chat callback failed');
      const result = await response.json();
      if (!canceled && result?.ok === true) rememberCommand(message);
    } catch {
      if (session === pagerSession) {
        showPager(pagerSession, message);
        preview.classList.remove('is-candidate');
        preview.textContent = '入力を送信できませんでした';
        preview.title = preview.textContent;
        counter.textContent = '';
      }
    } finally {
      if (!pagerIsOpen() && session === pagerSession) session = undefined;
    }
  }

  window.addEventListener('message', ({ data }) => {
    switch (data?.type) {
      case 'ON_NEXORY_PAGER_CLOSE':
        hidePager();
        return;
      case 'ON_NEXORY_PAGER_FOCUS':
        if (pagerIsOpen() && data.session === session) input.focus({ preventScroll: true });
        return;
      case 'ON_NEXORY_PAGER_OPEN':
        if (typeof data.session === 'string') {
          commandAccess = undefined;
          commands.clear();
          registerSuggestions(data.suggestions);
          showPager(data.session);
        }
        return;
      case 'ON_NEXORY_PAGER_ACCESS':
        if (data.session !== session || !pagerIsOpen() || !data.access) return;
        commandAccess = data.access;
        for (const [name, access] of Object.entries(commandAccess)) {
          if (access === 'admin' && !commands.has(name)) registerSuggestions({ name });
        }
        break;
      case 'ON_SUGGESTION_ADD':
        registerSuggestions(data.suggestion);
        break;
      case 'ON_SUGGESTION_REMOVE':
        commands.delete(String(data.name).toLowerCase());
        if (String(data.name).toLowerCase() === '/giveitem') targets = [];
        break;
      case 'ON_PTECH_GIVEITEM_TARGETS':
        targets = Array.isArray(data.players) ? data.players : [];
        break;
      case 'ON_PTECH_GIVEITEM_ITEMS':
        items = Array.isArray(data.items) ? data.items : [];
        break;
      default:
        return;
    }

    cycle = undefined;
    render();
    if (['ON_NEXORY_PAGER_ACCESS', 'ON_SUGGESTION_ADD', 'ON_SUGGESTION_REMOVE'].includes(data.type)) renderBook();
  });

  pager.addEventListener('submit', (event) => {
    event.preventDefault();
    void finish(!input.value.slice(1).trim());
  });

  pager.addEventListener('animationend', (event) => {
    if (event.target === pager && event.animationName === 'pager-slide-out') finishCloseAnimation();
  });

  function closeOnEscape(event) {
    if (pager.hidden || (event.key !== 'Escape' && event.code !== 'Escape')) return;

    event.preventDefault();
    if (!event.repeat) void finish(true);
  }

  window.addEventListener('keydown', closeOnEscape, true);
  window.addEventListener('keyup', closeOnEscape, true);
  window.addEventListener('keyup', (event) => {
    if (event.key !== 'ArrowDown' && event.key !== 'ArrowUp') return;
    clearBookTimer();
    if (event.key === bookHeldKey) bookHeldKey = undefined;
  }, true);
  input.addEventListener('blur', clearBookTimer);

  input.addEventListener('keydown', (event) => {
    if (event.isComposing || event.keyCode === 229) return;
    if (event.key === 'Enter') {
      event.preventDefault();
      if (event.repeat) return;
      if (book.hidden) void finish(!input.value.slice(1).trim());
      else selectBookCommand();
      return;
    }

    if (event.ctrlKey && !event.altKey && !event.metaKey && !event.shiftKey && (event.key === 'ArrowUp' || event.key === 'ArrowDown')) {
      event.preventDefault();
      clearBookTimer();
      const up = event.key === 'ArrowUp';
      if (book.hidden) browseHistory(up ? history.length : -history.length);
      else moveBookSelection(up ? -activeBookList().children.length : activeBookList().children.length);
      return;
    }

    if (event.ctrlKey || event.altKey || event.metaKey) return;
    if (!event.shiftKey && (event.key === 'ArrowUp' || event.key === 'ArrowDown')) {
      event.preventDefault();
      const up = event.key === 'ArrowUp';
      if (event.key === bookHeldKey) return;
      if (!event.repeat) clearBookTimer();
      if (!book.hidden) {
        if (adminBook.hidden && up && bookIndex === 0 && !adminHint.hidden) {
          if (!event.repeat) armBook(event.key, adminBook);
        } else if (!adminBook.hidden && !up && bookIndex === adminList.children.length - 1) {
          if (!event.repeat) {
            adminBook.hidden = true;
            bookIndex = 0;
            bookFilter = '';
            renderBook();
          }
        } else {
          moveBookSelection(up ? -1 : 1);
        }
      } else if (!up && historyOffset === 0) {
        if (!event.repeat) armBook(event.key, book);
      } else {
        browseHistory(up ? 1 : -1);
      }
      return;
    }

    if (event.key !== 'Tab') return;
    event.preventDefault();
    if (!book.hidden || event.repeat || input.selectionEnd !== input.value.length || input.selectionStart !== input.selectionEnd) return;

    if (cycle?.value === input.value) {
      const step = event.shiftKey ? -1 : 1;
      cycle.index = (cycle.index + step + cycle.matches.length) % cycle.matches.length;
    } else {
      const { start, matches } = findCandidates(input.value);
      if (!matches.length) return;
      cycle = { start, matches, index: event.shiftKey ? matches.length - 1 : 0 };
    }

    input.setRangeText(cycle.matches[cycle.index], cycle.start, input.value.length, 'end');
    cycle.value = input.value;
    render();
  });

  input.addEventListener('input', (event) => {
    if (event.isComposing) return;

    const slashCount = input.value.match(/^\/*/)[0].length;
    if (slashCount !== 1) {
      input.setRangeText('/', 0, slashCount, 'preserve');
      if (input.selectionEnd === 0) input.setSelectionRange(1, 1);
    }

    cycle = undefined;
    render();
    if (!book.hidden) {
      bookFilter = input.value.split(/\s+/, 1)[0].toLowerCase();
      bookIndex = 0;
      renderBook();
    }
  });

  fetch('https://' + GetParentResourceName() + '/pagerLoaded', { method: 'POST', body: '{}' });
})();
