(() => {
  'use strict';

  const byId = id => document.getElementById(id);
  const notebook = byId('function-notes');
  const listView = byId('function-list-view');
  const editView = byId('function-edit-view');
  const list = byId('function-list');
  const title = byId('function-title');
  const source = byId('function-source');
  const status = byId('function-status');
  const deleteCheck = byId('function-delete-check');
  const runButton = byId('function-run');
  const editButton = byId('function-edit');
  const deleteButton = byId('function-delete');
  let notes = [];
  let selected;
  let editing;
  let generation = 0;
  let busy = false;

  async function post(action, data = {}) {
    const response = await fetch('https://' + GetParentResourceName() + '/functionNotes' + action, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data),
    });
    if (!response.ok) throw new Error('NUI callback failed');
    return response.json();
  }

  function setStatus(message = '', error = false) {
    status.textContent = message;
    status.classList.toggle('is-error', error);
  }

  function selectedNote() {
    return notes.find(note => note.id === selected);
  }

  function renderList() {
    list.replaceChildren(...notes.map(note => {
      const row = document.createElement('li');
      const button = document.createElement('button');
      const name = document.createElement('span');
      button.type = 'button';
      button.className = 'function-note-select';
      button.setAttribute('aria-pressed', String(note.id === selected));
      name.textContent = note.title;
      button.append(name);
      if (note.key) {
        const key = document.createElement('kbd');
        key.textContent = note.key;
        button.append(key);
      }
      button.addEventListener('click', () => {
        if (busy) return;
        selected = note.id;
        deleteCheck.hidden = true;
        for (const entry of list.querySelectorAll('.function-note-select')) entry.setAttribute('aria-pressed', String(entry === button));
        updateActions();
        setStatus();
      });
      row.append(button);
      if (note.key) {
        const enabled = note.bindingEnabled !== false;
        const toggle = document.createElement('button');
        const toggleId = 'function-binding-' + note.id;
        toggle.type = 'button';
        toggle.id = toggleId;
        toggle.className = 'function-binding-toggle';
        toggle.setAttribute('role', 'switch');
        toggle.setAttribute('aria-checked', String(enabled));
        toggle.setAttribute('aria-label', note.title + 'のキー実行 (' + note.key + ')');
        toggle.textContent = enabled ? '有効' : '無効';
        toggle.addEventListener('click', () => {
          const scrollTop = list.scrollTop;
          void operate('Binding', { id: note.id, enabled: !enabled }, (response) => {
            showList(response);
            list.scrollTop = scrollTop;
            byId(toggleId)?.focus({ preventScroll: true });
            setStatus('キー ' + note.key + ' の実行を' + (enabled ? '無効' : '有効') + 'にしました。');
          });
        });
        row.append(toggle);
      }
      return row;
    }));
    if (!notes.length) {
      const empty = document.createElement('li');
      empty.className = 'function-empty';
      empty.textContent = '保存したメモはありません。';
      list.append(empty);
    }
    updateActions();
  }

  function updateActions() {
    const noSelection = !selectedNote();
    runButton.disabled = editButton.disabled = deleteButton.disabled = noSelection;
  }

  function showList(data) {
    if (data) {
      notes = Array.isArray(data.notes) ? data.notes : [];
      selected = data.selected ?? selected;
      if (!selectedNote()) selected = notes[0]?.id;
    }
    listView.hidden = false;
    editView.hidden = true;
    deleteCheck.hidden = true;
    renderList();
    setStatus(data?.error, !!data?.error);
  }

  function showEdit(note) {
    editing = note?.id;
    title.value = note?.title ?? '';
    source.value = note?.source ?? '';
    listView.hidden = true;
    editView.hidden = false;
    setStatus();
    title.focus();
  }

  async function operate(action, data, applied) {
    if (busy || notebook.hidden) return;
    const current = generation;
    busy = true;
    notebook.setAttribute('aria-busy', 'true');
    setStatus();
    try {
      const response = await post(action, data);
      if (generation !== current) return;
      if (response.ok) applied?.(response);
      else setStatus(response.error || 'メモを処理できませんでした。', true);
    } catch {
      if (generation === current) setStatus('ゲームに接続できませんでした。', true);
    } finally {
      if (generation === current) {
        busy = false;
        notebook.removeAttribute('aria-busy');
      }
    }
  }

  function requestClose() {
    void post('Close').catch(() => setStatus('メモ帳を閉じられませんでした。', true));
  }

  window.addEventListener('message', ({ data }) => {
    if (data?.type === 'ON_NEXORY_FUNCTION_CLOSE') {
      generation += 1;
      busy = false;
      notebook.removeAttribute('aria-busy');
      notebook.hidden = true;
    } else if (data?.type === 'ON_NEXORY_FUNCTION_OPEN') {
      generation += 1;
      notebook.hidden = false;
      showList(data.data);
      byId('function-new').focus();
    }
  });

  byId('function-close').addEventListener('click', requestClose);
  byId('function-new').addEventListener('click', () => { if (!busy) showEdit(); });
  byId('function-back').addEventListener('click', () => { if (!busy) showList(); });
  editButton.addEventListener('click', () => { if (!busy && selectedNote()) showEdit(selectedNote()); });
  runButton.addEventListener('click', () => {
    void operate('Run', { id: selected }, (response) => setStatus(response.message));
  });
  deleteButton.addEventListener('click', () => {
    if (busy || !selectedNote()) return;
    byId('function-delete-label').textContent = '「' + selectedNote().title + '」を削除しますか？';
    deleteCheck.hidden = false;
    byId('function-delete-cancel').focus();
  });
  byId('function-delete-cancel').addEventListener('click', () => {
    deleteCheck.hidden = true;
    deleteButton.focus();
  });
  byId('function-delete-confirm').addEventListener('click', () => {
    void operate('Delete', { id: selected }, showList);
  });

  editView.addEventListener('submit', (event) => {
    event.preventDefault();
    void operate('Save', { id: editing, title: title.value, source: source.value }, (response) => {
      showList(response);
      const unavailableKey = selectedNote()?.key && response.rawKeysAvailable === false;
      setStatus(unavailableKey ? '保存しました。この環境ではキー割り当てを使用できません。' : '保存しました。');
    });
  });

  source.addEventListener('keydown', (event) => {
    if (event.key !== 'Tab' || event.shiftKey || event.ctrlKey || event.altKey || event.metaKey || event.isComposing) return;
    event.preventDefault();
    source.setRangeText('  ', source.selectionStart, source.selectionEnd, 'end');
  });

  window.addEventListener('keydown', (event) => {
    if (notebook.hidden) return;
    if (event.key === 'Escape' && !event.isComposing) {
      event.preventDefault();
      if (event.repeat) return;
      if (!deleteCheck.hidden) {
        deleteCheck.hidden = true;
        deleteButton.focus();
      } else {
        requestClose();
      }
    } else if (!editView.hidden && event.ctrlKey && event.key.toLowerCase() === 's') {
      event.preventDefault();
      editView.requestSubmit();
    }
  }, true);

  void post('Ready').catch(() => {});
})();
