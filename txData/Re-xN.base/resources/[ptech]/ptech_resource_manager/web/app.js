'use strict';
const R = ResourceMap;
<<<<<<< HEAD
const covers = ['#294f53', '#5e3844', '#6b4931', '#394e70', '#4b465d', '#535b39'];
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
const byId = id => document.getElementById(id);
const manager = byId('manager');
const canvas = byId('canvas');
const world = byId('world');
const detail = byId('detail');
const settings = byId('settings');
const search = byId('search');
<<<<<<< HEAD
const listScroll = byId('list-scroll');
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
const picked = new Set();
const paths = {
  map: 'M3 3h7v7H3z M14 14h7v7h-7z M6.5 10v7.5H14 M14 3h7v7h-7z M10 6.5h4',
  close: 'M6 6l12 12M6 18L18 6',
  refresh: 'M21 4v6h-6M21 10a9 9 0 1 0-1 7',
  focus: 'M3 9V4h5m8 0h5v5m0 6v5h-5M8 20H3v-5M8 12a4 4 0 1 0 8 0 4 4 0 1 0-8 0',
  fit: 'M3 9V3h6m6 0h6v6m0 6v6h-6M9 21H3v-6M8 8h8v8H8z',
  filter: 'M3 6h18M6 12h12M10 18h4',
  group: 'M2 5h8l2 3h10v12H2z',
<<<<<<< HEAD
  chevron: 'M9 6l6 6-6 6',
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  search: 'M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0M15 15l6 6',
  align: 'M4 3v18M8 5h13v5H8zM8 14h9v5H8z',
  lock: 'M5 10h14v11H5zM8 10V7a4 4 0 1 1 8 0v3M12 14v3',
  power: 'M12 2v9M7 5a9 9 0 1 0 10 0',
  gear: 'M10 2h4l.7 2.6 2 .9 2.4-1.1 2.1 3.5-2 1.9v4.4l2 1.9-2.1 3.5-2.4-1.1-2 .9L14 22h-4l-.7-2.6-2-.9-2.4 1.1-2.1-3.5 2-1.9V9.8l-2-1.9 2.1-3.5 2.4 1.1 2-.9z M8.5 12a3.5 3.5 0 1 0 7 0 3.5 3.5 0 1 0-7 0'
};
function element(tag, cls, text) {
  const el = document.createElement(tag);
  if (cls) el.className = cls;
  if (text != null) el.textContent = text;
  return el;
}
function icon(name, title) {
  const el = element('span', 'icon');
  el.innerHTML = `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[name]}"/></svg>`;
  if (title) el.title = title;
  return el;
}
document.querySelectorAll('[data-icon]').forEach(el => el.prepend(icon(el.dataset.icon)));
function button(label, fn, disabled = false, cls = '', symbol) {
  const el = element('button', cls, symbol ? '' : label);
  el.type = 'button';
  el.disabled = disabled;
  el.title = label;
  el.setAttribute('aria-label', label);
  if (symbol) el.append(icon(symbol));
  el.onclick = event => { event.stopPropagation(); fn(el); };
  return el;
}
function line(...items) {
  const el = element('div', 'row');
  el.append(...items);
  return el;
}
function statusText(text = '', failed = false) {
  byId('status').textContent = text;
  byId('status').classList.toggle('error', failed);
}
const labels = {
  start: '起動', stop: '停止', restart: '再起動', unlock: 'ロック解除', lock: 'ロック',
  enable: '次回起動 ON', disable: '次回起動 OFF', require: '参加前必須 ON', optional: '参加前必須 OFF',
  skip: '次回のみスキップ', resume: 'スキップ解除', configSave: '設定保存', configReload: '設定反映'
};
let session = 0, busy = false, listing = {}, map = new Map(), activeConfig;
let selected, focus, previous, view, positions, groups, groupEdit, drag, key;
let camera = { x: 0, y: 0, z: 1 };
let queue = Promise.resolve(), nextRequest = 0;
let prefs, folded;
const filters = {};

async function nui(endpoint, data = {}) {
  const response = await fetch(`https://${GetParentResourceName()}/${endpoint}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data)
  });
  return response.json();
}
function request(action, payload = {}) {
  const current = session;
  const job = queue.then(async () => {
    const delay = nextRequest - performance.now();
    if (delay > 0) await new Promise(resolve => setTimeout(resolve, delay));
    if (current !== session || manager.hidden) throw Error('画面を閉じました。');
    nextRequest = performance.now() + 190;
    const result = await nui('request', { action, payload });
    if (session !== current) throw Error('画面を閉じました。');
    if (!result.ok) throw Error(result.error || '操作に失敗しました。');
    return result.data;
  });
  queue = job.catch(() => {});
  return job;
}
async function perform(work, apply, message = '') {
  if (busy) return;
  const current = session;
  busy = true;
  hidePopup();
  statusText('処理中…');
  try {
    const result = await work();
    if (current !== session) return;
    if (result) apply(result);
    statusText(result ? message : '');
  } catch (error) {
    if (current !== session) return;
    statusText(error.message, true);
    if (settings.open) byId('config-info').textContent = error.message;
    if (apply === setListing) {
      try {
        const result = await request('list');
        if (current === session) setListing(result);
      } catch { /* Keep the original error visible. */ }
    }
  } finally {
    if (current === session) busy = false;
  }
}
function confirmAction(title, message) {
  const dialog = byId('confirm');
  byId('confirmTitle').textContent = title;
  byId('confirm-message').textContent = message;
  dialog.returnValue = 'cancel';
  dialog.showModal();
  return new Promise(resolve => dialog.addEventListener('close', () => resolve(dialog.returnValue === 'confirm'), { once: true }));
}
function runtime(operation, names) {
  perform(async () => {
    const payload = { names, operation };
    const result = await request('runtime', payload);
    if (!result.confirm) return result;
    const stopped = R.list(result.confirm.stop);
    const title = `${stopped.length} 件を${labels[operation]}しますか？`;
    const extra = operation === 'restart' ? '\n\n復帰順\n' + R.list(result.confirm.start).join('\n') : '';
    const ok = await confirmAction(title, '依存元と非表示の対象も含む停止順\n\n' + stopped.join('\n') + extra);
    if (ok) return request('runtime', { ...payload, token: result.token });
  }, setListing, labels[operation] + 'しました。');
}
function setting(operation, names) {
  perform(async () => {
    if (names.length > 1 && !await confirmAction(labels[operation] + ' を一括設定しますか？', names.join('\n'))) return;
    return request('setting', { operation, names });
  }, setListing, labels[operation] + ' を保存しました。');
}
function loadPrefs() {
<<<<<<< HEAD
  const resource = GetParentResourceName();
  key = resource + ':shelves:v1';
  let saved;
  try { saved = JSON.parse(localStorage.getItem(key) ?? localStorage.getItem(resource + ':map:v1')); } catch {}
  prefs = { custom: R.list(saved?.custom), shelfSlots: saved?.shelfSlots || {}, folded: saved?.folded };
=======
  key = GetParentResourceName() + ':map:v1';
  let saved;
  try { saved = JSON.parse(localStorage.getItem(key)); } catch {}
  prefs = { custom: R.list(saved?.custom), positions: saved?.positions || {}, folded: saved?.folded };
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  folded = new Set(R.list(prefs.folded));
}
function savePrefs() {
  prefs.folded = [...folded];
  try { localStorage.setItem(key, JSON.stringify(prefs)); }
  catch { statusText('配置を端末に保存できませんでした。', true); }
}
<<<<<<< HEAD
const allShelves = ':all';
let shelf = null, shelfChoices = new Map(), pickingShelf = true, viewSaveTimer;
const bookshelfEnabled = false;
let displayMode = 'list', listTop = 0;
const collapsedFolders = new Set();
function countShelves(rows) {
  const counts = new Map([[allShelves, rows.length]]);
  for (const row of rows) {
    const parts = row.folder.split('/').filter(Boolean);
    if (!parts.length) counts.set('', (counts.get('') || 0) + 1);
    parts.forEach((_, index) => {
      const folder = parts.slice(0, index + 1).join('/');
      counts.set(folder, (counts.get(folder) || 0) + 1);
    });
  }
  return counts;
}
function shelfTitle(folder) {
  if (folder === allShelves) return 'すべてのリソース';
  return folder || 'フォルダなし';
}
function scopedFolder() {
  return shelf === allShelves ? null : shelf;
}
function shelfLayoutKey() {
  if (focus) return focus;
  return shelf === allShelves ? allShelves : ':folder:' + shelf;
}
function saveView() {
  clearTimeout(viewSaveTimer);
  if (manager.hidden || !listing.resources) return;
  const snapshot = {
    shelf, pickingShelf, selected, focus, previous, camera, displayMode, listTop,
    collapsedFolders: [...collapsedFolders],
    search: search.value, filters, mode: byId('mode').value
  };
  try { localStorage.setItem(key + ':view', JSON.stringify(snapshot)); } catch {}
}
function scheduleViewSave() {
  clearTimeout(viewSaveTimer);
  viewSaveTimer = setTimeout(saveView, 180);
}
function validCamera(value) {
  return Number.isFinite(value?.x) && Number.isFinite(value?.y) &&
    Number.isFinite(value?.z) && value.z >= .06 && value.z <= 2;
}
function restoreView() {
  let saved;
  try { saved = JSON.parse(localStorage.getItem(key + ':view')); } catch {}
  for (const folder of R.list(saved?.collapsedFolders)) {
    if (shelfChoices.has(folder)) collapsedFolders.add(folder);
  }
  if (!shelfChoices.has(saved?.shelf)) return false;
  shelf = saved.shelf;
  displayMode = bookshelfEnabled && saved.displayMode === 'shelf' ? 'shelf' : 'list';
  pickingShelf = displayMode === 'shelf' && saved.pickingShelf === true;
  listTop = Number.isFinite(saved.listTop) && saved.listTop > 0 ? saved.listTop : 0;
  const focused = map.has(saved.focus) && validCamera(saved.previous?.camera);
  focus = focused ? saved.focus : null;
  previous = focused ? saved.previous : null;
  const selectedRow = map.get(saved.selected);
  selected = selectedRow && (focus || R.folderContains(scopedFolder(), selectedRow.folder)) ? saved.selected : null;
  search.value = typeof saved.search === 'string' ? saved.search : '';
  for (const name of ['owner', 'state', 'folder', 'series', 'next', 'lock', 'deps']) {
    if (typeof saved.filters?.[name] === 'string') filters[name] = saved.filters[name];
  }
  byId('mode').value = ['deps', 'only', 'fade'].includes(saved.mode) ? saved.mode : 'deps';
  if (!validCamera(saved.camera)) return false;
  camera = { ...saved.camera };
  return true;
}
function showShelfScreen() {
  const useList = displayMode === 'list';
  manager.dataset.display = displayMode;
  byId('display-mode').hidden = !bookshelfEnabled;
  for (const id of ['list-folders', 'list-panel']) byId(id).hidden = !useList;
  for (const el of manager.querySelectorAll('[data-shelf-only]')) el.hidden = useList;
  for (const mode of ['list', 'shelf']) {
    const tab = byId('display-' + mode);
    tab.classList.toggle('active', displayMode === mode);
    tab.setAttribute('aria-pressed', String(displayMode === mode));
  }
  canvas.hidden = useList;
  byId('shelf-picker').hidden = !pickingShelf;
  byId('shelf-nav').hidden = byId('workspace').hidden = pickingShelf;
  byId('shelf-return').hidden = shelf === null;
  const caption = shelf === null ? '本棚一覧' : shelfTitle(shelf);
  byId('shelf-label').textContent = caption;
  byId('shelf-button').title = caption + ' · 本棚を変更';
}
function showShelfChoices() {
  const folders = [...shelfChoices.keys()].filter(id => id !== allShelves).sort();
  const useList = displayMode === 'list';
  const parents = new Set();
  if (useList) {
    for (const folder of folders) {
      const separator = folder.lastIndexOf('/');
      if (separator > 0) parents.add(folder.slice(0, separator));
    }
  }
  const collapsed = useList ? [...collapsedFolders] : [];
  const visible = folders.filter(folder => !collapsed.some(parent => folder.startsWith(parent + '/')));
  const panel = byId(useList ? 'list-folder-choices' : 'shelf-list');
  const focusedFolder = panel.contains(document.activeElement) ? document.activeElement.dataset.shelf : undefined;
  const scroll = panel.scrollTop;
  const entries = [allShelves, ...visible].map(folder => {
    const canCollapse = parents.has(folder);
    const entry = button('', () => {
      if (canCollapse) {
        if (!collapsedFolders.delete(folder)) collapsedFolders.add(folder);
        if (folder === shelf) {
          showShelfChoices();
          scheduleViewSave();
          return;
        }
      }
      openShelf(folder);
    }, false, 'shelf-choice' + (folder === shelf ? ' active' : ''));
    const name = shelfTitle(folder);
    const depth = folder === allShelves || !folder ? 0 : folder.split('/').length - 1;
    entry.dataset.shelf = folder;
    entry.style.setProperty('--folder-depth', depth);
    entry.title = name;
    entry.setAttribute('aria-label', name);
    if (folder === shelf) entry.setAttribute('aria-current', 'true');
    const label = useList && depth ? name.split('/').pop() : name;
    entry.append(icon('group'), element('span', 'shelf-name', label),
      element('span', 'shelf-count', shelfChoices.get(folder) + ' 件'));
    if (canCollapse) {
      entry.setAttribute('aria-expanded', String(!collapsedFolders.has(folder)));
      const chevron = icon('chevron');
      chevron.classList.add('folder-chevron');
      entry.append(chevron);
    }
    return entry;
  });
  panel.replaceChildren(...entries);
  panel.scrollTop = scroll;
  entries.find(entry => entry.dataset.shelf === focusedFolder)?.focus({ preventScroll: true });
}
function openShelf(folder) {
  if (!shelfChoices.has(folder)) return;
  shelf = folder;
  pickingShelf = false;
  listTop = 0;
  focus = selected = previous = null;
  picked.clear();
  resetFilters();
  hidePopup();
  showShelfScreen();
  showDetail();
  render(true);
}
function toggleShelfPicker(open) {
  if (!listing.resources || (!open && shelf === null)) return;
  hidePopup();
  endDrag();
  pickingShelf = open;
  if (open) showShelfChoices();
  showShelfScreen();
  if (!open) render();
  scheduleViewSave();
}
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
function setListing(result) {
  const first = !listing.resources;
  hidePopup();
  listing = result;
  map = R.index(R.list(result.resources));
<<<<<<< HEAD
  const rows = [...map.values()];
  shelfChoices = countShelves(rows);
  const restored = first && restoreView();
  if (shelf !== null && !shelfChoices.has(shelf)) {
    shelf = focus = selected = previous = null;
    pickingShelf = true;
    picked.clear();
    resetFilters();
  }
  if (displayMode === 'list' && shelf === null) {
    shelf = allShelves;
    pickingShelf = false;
  }
  if (!map.has(selected)) selected = null;
  if (!map.has(focus)) focus = null;
  for (const name of picked) if (!map.has(name)) picked.delete(name);
  groups = bookshelfEnabled ? R.groups(map, prefs.custom) : [];
=======
  if (!map.has(selected)) selected = null;
  if (!map.has(focus)) focus = null;
  for (const name of picked) if (!map.has(name)) picked.delete(name);
  groups = R.groups(map, prefs.custom);
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  if (first && !prefs.folded) {
    for (const g of groups) if (!g.custom && g.members.length >= 10 && g.members.every(n => map.get(n).folder === g.folder)) folded.add(g.id);
  }
  byId('boot-error').textContent = result.startupError || '';
  byId('boot-error').hidden = !result.startupError;
<<<<<<< HEAD
=======
  const rows = [...map.values()];
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  const running = rows.filter(R.started).length;
  byId('counts').replaceChildren(
    element('span', 'badge on', `稼働 ${running}`),
    element('span', 'badge', `未稼働 ${rows.length - running}`),
    element('span', 'badge fail', `要確認 ${rows.filter(R.fault).length}`)
  );
  buildFilters(rows);
<<<<<<< HEAD
  showShelfScreen();
  showDetail();
  if (pickingShelf) {
    showShelfChoices();
    scheduleViewSave();
  } else render(first && !restored);
=======
  render(first);
  showDetail();
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
}
function buildFilters(rows) {
  const folders = new Set(), series = new Set();
  rows.forEach(row => {
    const parts = row.folder.split('/').filter(Boolean);
    parts.forEach((_, i) => folders.add(parts.slice(0, i + 1).join('/')));
    if (R.series(row)) series.add(R.series(row));
  });
  const options = values => [...values].sort().map(v => [v, v]);
  const definitions = [
    ['owner', '開発元', [['own', '自製'], ['other', '外部']]],
    ['state', '稼働状態', [['started', '稼働中'], ['stopped', '停止中'], ['failed', '要確認']]],
    ['folder', 'フォルダ', options(folders)], ['series', 'シリーズ', options(series)],
    ['next', '次回起動', [['on', 'ON'], ['off', 'OFF']]],
    ['lock', '操作ロック', [['on', 'ロック中'], ['off', '解除中']]],
    ['deps', '依存関係', [['yes', '依存あり'], ['no', '依存なし'], ['missing', '依存不足']]]
  ];
  byId('filterFields').replaceChildren(...definitions.map(([name, title, values]) => {
    const label = element('label', '', title), select = element('select');
    select.name = name;
    select.add(new Option('すべて', ''));
    values.forEach(([value, text]) => select.add(new Option(text, value)));
    select.value = filters[name] || '';
    filters[name] = select.value;
    select.onchange = () => { filters[name] = select.value; render(true); };
    label.append(select);
    return label;
  }));
}
function resetFilters() {
  search.value = '';
  for (const name of Object.keys(filters)) filters[name] = '';
  for (const el of byId('filterFields').querySelectorAll('select')) el.value = '';
}
function hidePopup() {
  document.querySelectorAll('.popup').forEach(el => { el.hidden = true; });
}
function popup(id, anchor) {
  const el = byId(id), open = el.hidden;
  hidePopup();
  if (!open) return;
  el.hidden = false;
  const box = manager.getBoundingClientRect(), rect = anchor.getBoundingClientRect();
  el.style.left = Math.max(8, Math.min(rect.right - box.left - el.offsetWidth, box.width - el.offsetWidth - 12)) + 'px';
  el.style.top = Math.max(8, Math.min(rect.bottom - box.top + 6, box.height - el.offsetHeight - 10)) + 'px';
}
document.addEventListener('pointerdown', e => {
  if (!e.target.closest('.popup, #filterButton, #groupsButton, .gear')) hidePopup();
});
function quickMenu(names, title, anchor) {
  const panel = byId('quick');
  panel.hidden = true;
  const rows = names.map(n => map.get(n));
  const blocked = !listing.canConfigure || rows.some(r => r.fixed);
  const locked = rows.some(r => r.locked);
  const buttons = (label, on, off, read, disable) => line(element('span', '', label),
    button('ON', () => setting(on, names), disable, rows.every(read) ? 'active' : ''),
    button('OFF', () => setting(off, names), disable, rows.every(r => !read(r)) ? 'active' : ''));
  panel.replaceChildren(element('h2', '', title),
    buttons('次回起動', 'enable', 'disable', R.next, blocked || locked),
    buttons('操作ロック', 'lock', 'unlock', r => r.locked, blocked));
  if (names.length > 1) {
    panel.append(element('p', 'note', `非表示分を含む全 ${names.length} 件が対象です。`),
      line(...['start', 'stop', 'restart'].map(op => button(labels[op], () => runtime(op, names), !listing.canOperate))));
  } else {
    panel.append(line(button('名前をコピー', () => {
      const input = element('textarea');
      input.value = names[0];
      panel.append(input);
      input.select();
      const ok = document.execCommand('copy');
      input.remove();
      statusText(ok ? 'コピーしました。' : 'コピーできませんでした。', !ok);
    })));
  }
  if (rows.some(r => r.fixed)) panel.append(element('p', 'note', '固定リソースを含むため設定を変更できません。'));
  panel.append(element('p', 'note', '次回起動は管理ツールの設定です。server.cfg の起動指定は維持されます。'));
  popup('quick', anchor);
}

function showDetail() {
  const row = map.get(selected);
  detail.hidden = !row;
<<<<<<< HEAD
  byId('workspace').classList.toggle('with-detail', !!row);
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  detail.replaceChildren();
  if (!row) return;
  const name = row.name;
  detail.scrollTop = 0;
  const heading = element('div', 'line');
  heading.append(element('b', '', 'リソース詳細'), button('閉じる', () => select(null), false, 'flat', 'close'));
  const text = value => element('p', '', value);
  const info = (k, v) => line(element('span', 'note', k), element('span', '', v || '—'));
  detail.append(heading, element('h2', '', name), text(row.description || '説明なし'),
    info('稼働状態', R.started(row) ? row.ready ? '稼働中' : '準備中' : '停止中'), info('作者', row.author), info('バージョン', row.version), info('配置', row.folder || '/'),
    info('ロック', row.fixed ? '固定' : row.locked ? 'ON' : 'OFF'),
    info('次回起動', row.skipNext ? '今回のみスキップ予定' : row.autoStart ? 'ON' : 'OFF'));
  if (R.fault(row)) detail.append(element('div', 'error', row.problem || (row.cycle ? '循環依存あり' : row.missing ? '依存不足' : '操作失敗')));
<<<<<<< HEAD
  detail.append(line(button(displayMode === 'list' ? '関連リソース' : '個別マップ', () => enterFocus(name), false, 'primary'),
    button('簡易設定', el => quickMenu([name], name, el), false, 'gear', 'gear')));
  if (displayMode === 'list') {
    detail.append(line(button('再起動', () => runtime('restart', [name]),
      !listing.canOperate || row.fixed || row.locked || !R.started(row))));
  }
=======
  detail.append(line(button('個別マップ', () => enterFocus(name), false, 'primary'),
    button('簡易設定', el => quickMenu([name], name, el), false, 'gear', 'gear')));
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  for (const [title, names] of [['依存先', row.dependencies], ['依存元', row.dependents]]) {
    detail.append(element('h3', '', `${title}  ·  ${names.length}`));
    for (const other of names) {
      const missing = !map.has(other);
      detail.append(line(button(other + (missing ? '（不足）' : ''), () => reveal(other), missing)));
    }
  }
  detail.append(element('h3', '', '起動設定'));
  const disabled = row.fixed || row.locked || !listing.canConfigure;
  detail.append(line(button('参加前必須　' + (row.required ? 'ON' : 'OFF'),
    () => setting(row.required ? 'optional' : 'require', [name]), disabled)),
    line(button(row.skipNext ? 'スキップを解除' : '次回だけ起動をスキップ',
      () => setting(row.skipNext ? 'resume' : 'skip', [name]), disabled || row.required || !row.autoStart)));
  if (row.hasConfig && listing.canConfigure) {
    detail.append(line(button('リソース設定を編集', () =>
      perform(() => request('configGet', { name }), data => showConfig(name, data)))));
  }
  const more = element('div');
  detail.append(more, line(button('ファイル・操作履歴を見る', async el => {
    el.disabled = true;
    try {
      const data = await request('details', { name });
      for (const [type, files] of Object.entries(data.files || {})) {
        more.append(element('h3', '', type), text(files.join('\n')));
      }
      more.append(element('h3', '', 'この管理画面の操作履歴（最大20件）'));
      const history = R.list(data.history);
      if (!history.length) more.append(text('記録なし'));
      for (const entry of history) {
        const time = new Date(entry.time * 1000).toLocaleString('ja-JP');
        more.append(text(`${time} · ID ${entry.player}　${labels[entry.action] || entry.action}${entry.ok ? '' : ' 失敗'}`));
      }
      el.remove();
    } catch (e) { el.disabled = false; statusText(e.message, true); }
  })));
}
function select(name) {
  selected = name;
  hidePopup();
  showDetail();
<<<<<<< HEAD
  if (displayMode === 'list') {
    for (const row of byId('resource-rows').children) {
      row.classList.toggle('selected', row.dataset.resource === name);
    }
    scheduleViewSave();
    return;
  }
  render();
  if (name && positions?.has(name)) {
    const p = positions.get(name);
    const right = camera.x + (p.x + R.shelf.bookWidth) * camera.z;
=======
  render();
  if (name && positions.has(name)) {
    const p = positions.get(name);
    const right = camera.x + (p.x + R.size) * camera.z;
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
    camera.x -= Math.max(0, right - canvas.clientWidth + 20);
    transform();
  }
}
function reveal(name) {
  if (focus) return enterFocus(name);
<<<<<<< HEAD
  const target = map.get(name);
  if (!target) return;
  if (!R.folderContains(scopedFolder(), target.folder)) openShelf(target.folder);
  resetFilters();
  let unfolded = false;
  for (const g of groups) if (g.members.includes(name) && folded.delete(g.id)) unfolded = true;
  if (unfolded) savePrefs();
=======
  resetFilters();
  for (const g of groups) if (g.members.includes(name)) folded.delete(g.id);
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  select(name);
  center(name);
}
function enterFocus(name) {
  if (!name) {
<<<<<<< HEAD
    statusText('リソースを選んでください。');
    return;
  }
  if (!focus) previous = {
    camera: { ...camera }, filters: { ...filters }, search: search.value, mode: byId('mode').value, selected, listTop
  };
=======
    statusText('個別表示するカードを選んでください。');
    return;
  }
  if (!focus) previous = { camera: { ...camera }, filters: { ...filters }, search: search.value, mode: byId('mode').value };
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  focus = selected = name;
  resetFilters();
  showDetail();
  render(true);
  center(name);
}
function leaveFocus() {
  if (!focus) return;
  focus = null;
  Object.assign(filters, previous.filters);
  search.value = previous.search;
  byId('mode').value = previous.mode;
  buildFilters([...map.values()]);
<<<<<<< HEAD
  const row = map.get(previous.selected);
  selected = row && R.folderContains(scopedFolder(), row.folder) ? row.name : null;
  camera = previous.camera;
  listTop = previous.listTop || 0;
  previous = null;
  showDetail();
=======
  camera = previous.camera;
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  render();
}
function groupPanel() {
  const el = byId('groups');
  const expand = () => { folded.clear(); updateGroups(); };
  const collapse = () => { folded = new Set(groups.map(g => g.id)); updateGroups(); };
  el.replaceChildren(element('h2', '', 'グループ'),
    line(button('新規作成', () => editGroup(), false, 'primary'), button('全展開', expand), button('折りたたむ', collapse)),
    element('p', 'note', '名前で展開・折りたたみ。歯車からグループ全体を操作できます。'));
<<<<<<< HEAD
  if (focus || Object.values(filters).some(Boolean)) el.append(element('p', 'note', '個別表示・絞り込み中は本を展開します。'));
=======
  if (focus || Object.values(filters).some(Boolean)) el.append(element('p', 'note', '個別表示・絞り込み中はカードを展開します。'));
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  for (const custom of [true, false]) {
    el.append(element('h3', '', custom ? '手動グループ' : 'フォルダ'));
    for (const g of groups.filter(g => !!g.custom === custom)) {
      const toggle = button((folded.has(g.id) ? '▸ ' : '▾ ') + (g.folder || g.title) + '  ' + g.members.length, () => {
        folded.has(g.id) ? folded.delete(g.id) : folded.add(g.id);
        updateGroups();
      });
      toggle.style.color = g.color;
      const row = line(toggle);
      if (custom) row.append(button('編集', () => editGroup(g)));
      row.append(button('一括操作', anchor => quickMenu(g.members, g.title, anchor), false, 'gear', 'gear'));
      el.append(row);
    }
  }
}
function updateGroups() {
  savePrefs();
  groups = R.groups(map, prefs.custom);
  render(true);
  if (!byId('groups').hidden) groupPanel();
}
function editGroup(group) {
  hidePopup();
  groupEdit = group;
  byId('groupTitle').value = group?.title || '';
  byId('groupColor').value = group?.color || '#85cbff';
  const members = new Set(group?.members || picked);
  const list = byId('members');
  list.replaceChildren();
  if (group) list.append(button('グループを解除', async () => {
    if (!await confirmAction('グループを解除しますか？', 'リソース自体には影響しません。')) return;
    prefs.custom = prefs.custom.filter(g => g.id !== group.id);
    folded.delete(group.id);
    byId('editGroup').close();
    updateGroups();
  }, false, 'danger'));
  for (const name of map.keys()) {
    const label = element('label');
    const input = element('input');
    input.type = 'checkbox';
    input.value = name;
    input.checked = members.has(name);
    label.append(input, name);
    list.append(label);
  }
  byId('editGroup').showModal();
}
byId('groupCancel').onclick = () => byId('editGroup').close();
byId('groupForm').onsubmit = event => {
  event.preventDefault();
  const inputs = [...byId('members').querySelectorAll('input')];
  const members = inputs.filter(el => el.checked).map(el => el.value);
  if (!members.length) {
    inputs[0]?.setCustomValidity('リソースを選択してください。');
    inputs[0]?.reportValidity();
    inputs[0]?.setCustomValidity('');
    return;
  }
  const id = groupEdit?.id || 'custom:' + Date.now();
  const title = byId('groupTitle').value.trim() || 'グループ';
  const group = { id, title, color: byId('groupColor').value, members };
  prefs.custom = [group, ...prefs.custom.filter(g => g.id !== id)];
  folded.add(id);
  picked.clear();
  byId('editGroup').close();
  updateGroups();
};
<<<<<<< HEAD
function resourceToggle(on, names, disabled, mixed = false) {
  const toggle = button(on ? '停止' : '起動', () => runtime(on ? 'stop' : 'start', names), disabled, 'toggle' + (on ? ' on' : ''));
  toggle.textContent = '';
  toggle.setAttribute('role', 'switch');
  toggle.setAttribute('aria-checked', mixed ? 'mixed' : String(on));
  return toggle;
}
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
function card(node) {
  const rows = node.members.map(k => map.get(k));
  const group = node.group;
  const row = rows[0];
  const names = node.members;
  const running = rows.filter(R.started).length;
  const issues = rows.filter(R.fault).length;
  const on = running === rows.length;
  const title = group?.title || row.name;
  const el = element('article', 'card');
  el.dataset.key = node.id;
  el.tabIndex = 0;
  el.title = title;
  el.setAttribute('aria-label', title);
<<<<<<< HEAD
  const spine = [...title].reduce((hash, char) => (hash * 31 + char.codePointAt(0)) % 60, 0);
  el.style.setProperty('--cover', covers[spine % covers.length]);
  el.style.setProperty('--lean', [-2, -1, 0, 1, 2][spine % 5] + 'deg');
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  if (group) el.style.setProperty('--accent', group.color);
  el.classList.toggle('group', !!group);
  el.classList.toggle('issue', !!issues);
  el.classList.toggle('related', node.related);
  el.classList.toggle('picked', node.members.every(k => picked.has(k)));
  el.classList.toggle('selected', node.members.includes(selected));
  el.classList.toggle('fade', !node.highlight && byId('mode').value === 'fade');
  const head = element('div', 'line');
  const wait = !group && ((on && !row.ready) || ['starting', 'stopping'].includes(row.state));
  const state = group ? `稼働 ${running}/${names.length}` : wait ? '準備中' : on ? '稼働中' : '停止中';
  head.append(element('span', 'badge ' + (issues ? 'fail' : wait ? 'wait' : on ? 'on' : ''), state), element('span', 'grow'));
  if (group) head.append(icon('group'));
  else if (R.next(row)) head.append(icon('power', '次回起動 ON'));
  if (rows.some(r => r.locked)) head.append(icon('lock', 'ロック中'));
  const subtitle = group ? `要確認 ${issues} 件　クリックで展開`
    : [row.version && (/^v/i.test(row.version) ? row.version : 'v' + row.version), issues ? '要確認' : row.fixed ? '固定' : row.folder.split('/').pop()].filter(Boolean).join(' · ');
  const controls = element('div', 'line controls');
  const disabled = !listing.canOperate || (!group && (row.locked || wait && !on));
<<<<<<< HEAD
  const toggle = resourceToggle(on, names, disabled, running > 0 && !on);
=======
  const toggle = button(on ? '停止' : '起動', () => runtime(on ? 'stop' : 'start', names), disabled, 'toggle' + (on ? ' on' : ''));
  toggle.textContent = '';
  toggle.setAttribute('role', 'switch');
  toggle.setAttribute('aria-checked', running && !on ? 'mixed' : String(on));
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  controls.append(toggle, element('span', 'grow'),
    button('再起動', () => runtime('restart', names), disabled || !running, 'flat', 'refresh'),
    button('簡易設定', anchor => quickMenu(names, title, anchor), false, 'flat gear', 'gear'));
  el.append(head, element('div', 'title', title.replaceAll('_', '_\u200b')), element('div', 'sub', subtitle), controls);
  const activate = multi => {
    if (multi) {
      const remove = node.members.every(k => picked.has(k));
      for (const k of node.members) remove ? picked.delete(k) : picked.add(k);
      render();
    } else if (group) {
      folded.delete(group.id);
      updateGroups();
    } else select(row.name);
  };
  el.onkeydown = event => {
    if (event.target === el && event.key === 'Enter') activate(event.ctrlKey);
  };
  el.onclick = event => {
    if (!event.target.closest('button') && !suppressClick) activate(event.ctrlKey || event.metaKey);
  };
  placeCard(el, positions.get(node.id));
  return el;
}
function placeCard(el, p) {
<<<<<<< HEAD
  el.style.transform = `translate(${p.x}px, ${p.y}px) rotate(var(--angle, var(--lean, 0deg)))`;
}
function shelfWidth() {
  return R.shelf.left * 2 + (R.shelf.columns - 1) * R.shelf.stepX + R.shelf.bookWidth;
}
function drawShelves() {
  const rows = positions.size ? R.shelfRows(positions.size) : 0;
  const shelves = Array.from({ length: rows }, (_, i) => {
    const shelf = element('div', 'shelf');
    shelf.style.top = i * R.shelf.stepY + 'px';
    return shelf;
  });
  byId('shelves').style.height = rows * R.shelf.stepY + 'px';
  byId('shelves').replaceChildren(...shelves);
=======
  el.style.transform = `translate(${p.x}px, ${p.y}px)`;
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
}
function drawEdges() {
  const svg = byId('edges');
  const edges = document.createDocumentFragment();
<<<<<<< HEAD
  if (selected) {
    let lane = 0;
    for (const node of view.nodes.values()) {
      if (!node.related) continue;
      const end = positions.get(node.id);
      for (const dep of node.deps) {
        if (!view.nodes.get(dep).related) continue;
        const start = positions.get(dep);
        const sx = start.x + R.shelf.bookWidth / 2;
        const sy = start.y + R.shelf.bookHeight;
        const ex = end.x + R.shelf.bookWidth / 2;
        const ey = end.y + R.shelf.bookHeight;
        const gap = 12 + lane++ % 4 * 5;
        const side = start.x + R.shelf.bookWidth + 9;
        const path = document.createElementNS(svg.namespaceURI, 'path');
        const route = sy === ey ? 'H' + ex : 'H' + side + ' V' + (ey + gap) + ' H' + ex;
        path.setAttribute('d', 'M' + sx + ' ' + sy + ' V' + (sy + gap) + ' ' + route +
          ' V' + ey + ' m-4 6 l4 -6 4 6');
        edges.append(path);
      }
=======
  for (const node of view.nodes.values()) {
    const end = positions.get(node.id);
    for (const dep of node.deps) {
      const parent = view.nodes.get(dep);
      const start = positions.get(dep);
      const x = start.x + R.size, y = start.y + R.size / 2, y2 = end.y + R.size / 2;
      const dx = Math.max(44, (end.x - x) / 2);
      const path = document.createElementNS(svg.namespaceURI, 'path');
      path.setAttribute('d', `M${x} ${y} C${x + dx} ${y} ${end.x - dx} ${y2} ${end.x} ${y2} M${end.x - 8} ${y2 - 5} l7 5 -7 5`);
      if (node.related && parent.related) path.classList.add('hot');
      else if ((selected && (node.related || parent.related)) || (byId('mode').value === 'fade' && (!node.highlight || !parent.highlight))) path.classList.add('fade');
      edges.append(path);
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
    }
  }
  svg.replaceChildren(edges);
}
<<<<<<< HEAD
function renderResourceList({ rows, scope }) {
  const list = byId('resource-rows');
  rows.sort((a, b) => a.name.localeCompare(b.name));
  byId('list-title').textContent = focus || shelfTitle(shelf);
  const filtered = rows.length < scope.size;
  byId('list-count').textContent = (filtered ? rows.length + ' / ' + scope.size : rows.length) + ' 件';
  byId('list-return').hidden = !focus;
  byId('list-empty').hidden = rows.length !== 0;
  byId('list-empty-message').textContent = filtered
    ? '絞り込みに一致するリソースがありません。'
    : 'このフォルダにリソースがありません。';
  byId('list-clear-filters').hidden = !filtered;
  const contents = document.createDocumentFragment();
  for (const row of rows) {
    const on = R.started(row);
    const waiting = on && !row.ready || ['starting', 'stopping'].includes(row.state);
    const state = R.fault(row) ? ['要確認', 'fail'] : waiting ? ['準備中', 'wait']
      : on ? ['稼働中', 'on'] : ['停止中', ''];
    const tr = element('div', 'resource-row');
    tr.setAttribute('role', 'row');
    tr.dataset.resource = row.name;
    tr.classList.toggle('selected', row.name === selected);
    tr.onclick = event => { if (!event.target.closest('button')) select(row.name); };

    const name = element('div', 'resource-info');
    name.setAttribute('role', 'cell');
    const title = button(row.name, () => select(row.name), false, 'resource-name');
    title.title = row.name;
    name.append(title);
    if (row.folder && (focus || row.folder !== scopedFolder())) {
      name.append(element('span', 'resource-folder', row.folder));
    }

    const status = element('div', 'resource-state');
    status.setAttribute('role', 'cell');
    status.append(element('span', 'badge ' + state[1], state[0]));
    const controls = element('div', 'resource-operation');
    controls.setAttribute('role', 'cell');
    const disabled = !listing.canOperate || row.fixed || row.locked || waiting && !on;
    const toggle = resourceToggle(on, [row.name], disabled);
    toggle.setAttribute('aria-label', row.name + (on ? ' を停止' : ' を起動'));
    controls.append(toggle);
    tr.append(name, status, controls);
    contents.append(tr);
  }
  list.replaceChildren(contents);
  listScroll.scrollTop = listTop;
}
function setDisplayMode(mode) {
  if (!bookshelfEnabled || !listing.resources || mode === displayMode) return;
  hidePopup();
  endDrag();
  displayMode = mode;
  pickingShelf = mode === 'shelf' && shelf === null;
  if (mode === 'list' && shelf === null) shelf = allShelves;
  showShelfScreen();
  showDetail();
  if (pickingShelf) showShelfChoices();
  else render(mode === 'shelf');
  scheduleViewSave();
}
function render(reframe = false) {
  if (!listing.resources || pickingShelf) return;
  endDrag();
=======
function render(reframe = false) {
  if (!listing.resources) return;
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  filters.search = search.value;
  const filtered = Object.values(filters).some(Boolean);
  byId('filterButton').classList.toggle('active', filtered);
  byId('all').classList.toggle('active', !focus);
  byId('focus').classList.toggle('active', !!focus);
  byId('focus').disabled = !selected && !focus;
<<<<<<< HEAD
  const useList = displayMode === 'list';
  if (useList) {
    showShelfChoices();
    if (reframe) listTop = 0;
    renderResourceList(R.catalog(map, filters, focus, scopedFolder()));
    scheduleViewSave();
    return;
  }
  view = R.view(map, filters, byId('mode').value, focus, selected, groups, folded, scopedFolder());
  positions = R.layout(view.nodes, prefs.shelfSlots[shelfLayoutKey()]);
  drawShelves();
=======
  view = R.view(map, filters, byId('mode').value, focus, selected, groups, folded);
  positions = R.layout(view.nodes, prefs.positions[focus || ':all']);
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  byId('total').textContent = `${view.hits.size} / ${view.scope.size} 件${filtered ? ' 一致' : ''}`;
  byId('empty').hidden = !!view.nodes.size;
  byId('cards').replaceChildren(...[...view.nodes.values()].map(card));
  byId('context').hidden = !focus;
  if (focus) byId('context').replaceChildren(focus, button('全体へ戻る', leaveFocus));
  byId('selection').hidden = !picked.size;
  if (picked.size) byId('selection').replaceChildren(`${picked.size}件`, button('グループ化', () => editGroup()),
    button('解除', () => { picked.clear(); render(); }));
  drawEdges();
  if (reframe) fit(true);
  else transform();
<<<<<<< HEAD
  scheduleViewSave();
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
}

function transform() {
  const { x, y, z } = camera;
<<<<<<< HEAD
  world.style.transform = 'translate(' + x + 'px,' + y + 'px) scale(' + z + ')';
  world.classList.toggle('tiny', z < .53);
  byId('ratio').textContent = Math.round(z * 100) + '%';
  scheduleViewSave();
}
function center(id) {
  if (displayMode === 'list') {
    const row = [...byId('resource-rows').children].find(el => el.dataset.resource === id);
    row?.scrollIntoView({ block: 'nearest' });
    return;
  }
  const pos = positions.get(id);
  if (!pos) return;
  camera.x = canvas.clientWidth / 2 - (pos.x + R.shelf.bookWidth / 2) * camera.z;
  camera.y = canvas.clientHeight / 2 - (pos.y + R.shelf.bookHeight / 2) * camera.z;
=======
  world.style.transform = `translate(${x}px,${y}px) scale(${z})`;
  world.classList.toggle('tiny', z < .53);
  canvas.style.backgroundPosition = `${x}px ${y}px`;
  byId('ratio').textContent = Math.round(z * 100) + '%';
}
function center(id) {
  const pos = positions.get(id);
  if (!pos) return;
  camera.x = canvas.clientWidth / 2 - (pos.x + R.size / 2) * camera.z;
  camera.y = canvas.clientHeight / 2 - (pos.y + R.size / 2) * camera.z;
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  transform();
}
function fit(readable = false) {
  if (!positions?.size) return;
<<<<<<< HEAD
  const rows = Math.max(2, ...[...positions.values()].map(p => Math.floor(p.slot / R.shelf.columns) + 1));
  const width = shelfWidth();
  const height = rows * R.shelf.stepY;
  const w = canvas.clientWidth, h = canvas.clientHeight;
  const z = Math.max(readable ? .72 : .06, Math.min(1, (w - 52) / width, (h - 84) / height));
  camera = {
    x: Math.max(24, (w - width * z) / 2),
    y: Math.max(focus ? 54 : 24, (h - height * z) / 2),
    z
  };
  transform();
}
function zoom(factor, x = canvas.clientWidth / 2, y = canvas.clientHeight / 2) {
  const z = Math.min(2, Math.max(.06, camera.z * factor));
  camera = { x: x - (x - camera.x) * z / camera.z, y: y - (y - camera.y) * z / camera.z, z };
  transform();
}

const holdToMove = 350;
const dropTarget = byId('drop-target');
world.style.setProperty('--shelf-width', shelfWidth() + 'px');
world.style.setProperty('--book-width', R.shelf.bookWidth + 'px');
world.style.setProperty('--book-height', R.shelf.bookHeight + 'px');
world.style.setProperty('--shelf-step', R.shelf.stepY + 'px');
world.style.setProperty('--books-top', R.shelf.top + 'px');
let suppressClick = false;

function startGesture(mode) {
  clearTimeout(drag.timer);
  drag.mode = mode;
  suppressClick = true;
  canvas.setPointerCapture(drag.id);
  canvas.classList.add('moving');
  drag.el?.classList.remove('holding');
  if (mode === 'book') drag.el.classList.add('lifted');
}

function dropSlot(x, y) {
  const rect = canvas.getBoundingClientRect();
  if (x < rect.left || x >= rect.right || y < rect.top || y >= rect.bottom) return -1;
  const wx = (x - rect.left - camera.x) / camera.z;
  const wy = (y - rect.top - camera.y) / camera.z;
  return R.slotAt(wx, wy, R.shelfRows(positions.size));
}

function endDrag(commit = false) {
  if (!drag) return;
  const gesture = drag;
  drag = null;
  clearTimeout(gesture.timer);
  gesture.el?.classList.remove('holding', 'lifted');
  canvas.classList.remove('moving');
  dropTarget.hidden = true;
  if (canvas.hasPointerCapture(gesture.id)) canvas.releasePointerCapture(gesture.id);
  if (gesture.mode !== 'book') return;
  placeCard(gesture.el, gesture.origin);
  if (!commit) return;

  const scope = shelfLayoutKey();
  const slots = R.moveBook(positions, prefs.shelfSlots[scope], gesture.key, gesture.target);
  if (!slots) return;
  prefs.shelfSlots = { ...prefs.shelfSlots, [scope]: slots };
  savePrefs();
  render();
}

canvas.addEventListener('wheel', event => {
  event.preventDefault();
  if (drag) return;
  const unit = event.deltaMode;
  const delta = event.deltaY;
  if (!delta) return;
  hidePopup();
  if (event.ctrlKey) {
    const rect = canvas.getBoundingClientRect();
    zoom(Math.exp(-Math.sign(delta) * .13), event.clientX - rect.left, event.clientY - rect.top);
    return;
  }
  const pixelsPerUnit = unit === WheelEvent.DOM_DELTA_LINE ? 16
    : unit === WheelEvent.DOM_DELTA_PAGE ? canvas.clientHeight : 1;
  camera.y -= delta * pixelsPerUnit;
  transform();
}, { passive: false });
canvas.onpointerdown = event => {
  if (drag || !event.isPrimary || event.button !== 0 || event.target.closest('button, .float')) return;
  const el = event.target.closest('.card');
  const key = el?.dataset.key;
  suppressClick = false;
  drag = {
    id: event.pointerId, x: event.clientX, y: event.clientY,
    mode: 'pending', target: -1, el, key, origin: positions?.get(key), camera: { ...camera }
  };
  if (el && !event.ctrlKey && !event.metaKey) {
    el.classList.add('holding');
    drag.timer = setTimeout(() => startGesture('book'), holdToMove);
  }
=======
  const points = [...positions.values()];
  const xs = points.map(p => p.x), ys = points.map(p => p.y);
  const left = Math.min(...xs), top = Math.min(...ys);
  const width = Math.max(...xs) - left + R.size, height = Math.max(...ys) - top + R.size;
  const w = canvas.clientWidth, h = canvas.clientHeight;
  const z = Math.max(readable ? .82 : .015, Math.min(1, (w - 84) / width, (h - 130) / height));
  const candidates = [...view.nodes.values()].filter(n => n.highlight);
  const first = candidates.sort((a, b) => b.children.size - a.children.size)[0];
  const anchor = first && positions.get(first.id);
  const offset = (len, available, min, coord) => {
    const size = len * z;
    if (size <= available - 40) return (available - size) / 2 - min * z;
    const start = 32 - min * z;
    return Math.min(start, Math.max(available - size - 32 - min * z, available / 2 - (coord + R.size / 2) * z));
  };
  camera = { x: offset(width, w, left, !filters.search && !focus ? left : anchor?.x ?? left), y: offset(height, h, top, anchor?.y ?? top), z };
  transform();
}
function zoom(factor, x = canvas.clientWidth / 2, y = canvas.clientHeight / 2) {
  const z = Math.min(2, Math.max(.015, camera.z * factor));
  camera = { x: x - (x - camera.x) * z / camera.z, y: y - (y - camera.y) * z / camera.z, z };
  transform();
}
let suppressClick = false;
canvas.addEventListener('wheel', event => {
  event.preventDefault();
  hidePopup();
  const rect = canvas.getBoundingClientRect();
  zoom(Math.exp(-Math.sign(event.deltaY) * .13), event.clientX - rect.left, event.clientY - rect.top);
}, { passive: false });
canvas.onpointerdown = event => {
  if (event.button !== 0 || event.target.closest('button, .float')) return;
  const el = event.target.closest('.card');
  const key = el?.dataset.key;
  suppressClick = false;
  drag = { id: event.pointerId, x: event.clientX, y: event.clientY, el, key, origin: key ? positions.get(key) : { ...camera } };
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
};
canvas.onpointermove = event => {
  if (!drag || drag.id !== event.pointerId || !event.buttons) return;
  const dx = event.clientX - drag.x, dy = event.clientY - drag.y;
<<<<<<< HEAD
  if (drag.mode === 'pending') {
    if (Math.hypot(dx, dy) < 6) return;
    startGesture('pan');
  }
  if (drag.mode === 'pan') {
    camera.x = drag.camera.x + dx;
    camera.y = drag.camera.y + dy;
    transform();
    return;
  }
  placeCard(drag.el, { x: drag.origin.x + dx / camera.z, y: drag.origin.y + dy / camera.z });
  drag.target = dropSlot(event.clientX, event.clientY);
  dropTarget.hidden = drag.target < 0 || drag.target === drag.origin.slot;
  if (!dropTarget.hidden) placeCard(dropTarget, R.position(drag.target));
};
window.addEventListener('pointerup', event => {
  if (drag?.id === event.pointerId) endDrag(true);
});
window.addEventListener('pointercancel', event => {
  if (drag?.id === event.pointerId) endDrag();
});
canvas.addEventListener('lostpointercapture', event => {
  if (drag?.id === event.pointerId) endDrag();
});
window.addEventListener('blur', () => endDrag());
=======
  if (!drag.moved && Math.hypot(dx, dy) < 5) return;
  if (!drag.moved) {
    canvas.setPointerCapture(event.pointerId);
    canvas.classList.add('moving');
    drag.moved = true;
    suppressClick = true;
  }
  if (drag.el) {
    const pos = { x: drag.origin.x + dx / camera.z, y: drag.origin.y + dy / camera.z };
    positions.set(drag.key, pos);
    placeCard(drag.el, pos);
    drawEdges();
  } else {
    camera.x = drag.origin.x + dx;
    camera.y = drag.origin.y + dy;
    transform();
  }
};
function endDrag() {
  if (drag?.moved && drag.el) {
    const id = focus || ':all';
    prefs.positions[id] = { ...(Object.hasOwn(prefs.positions, id) ? prefs.positions[id] : {}), [drag.key]: positions.get(drag.key) };
    savePrefs();
  }
  drag = null;
  canvas.classList.remove('moving');
}
window.addEventListener('pointerup', endDrag);
window.addEventListener('pointercancel', endDrag);
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
byId('fit').onclick = () => fit();
byId('ratio').onclick = () => zoom(1 / camera.z);
byId('plus').onclick = () => zoom(1.2);
byId('minus').onclick = () => zoom(1 / 1.2);
byId('all').onclick = leaveFocus;
byId('focus').onclick = () => enterFocus(selected || focus);
byId('filterButton').onclick = e => popup('filters', e.currentTarget);
byId('groupsButton').onclick = e => { groupPanel(); popup('groups', e.currentTarget); };
byId('reset').onclick = () => { resetFilters(); render(true); };
byId('mode').onchange = () => render(true);
search.oninput = () => render(true);
byId('arrange').onclick = async () => {
<<<<<<< HEAD
  const id = shelfLayoutKey();
  if (prefs.shelfSlots[id] && !await confirmAction('再整列しますか？', 'この本棚に保存した並び替えを解除します。')) return;
  delete prefs.shelfSlots[id];
  savePrefs();
  render(true);
};
byId('display-list').onclick = () => setDisplayMode('list');
byId('display-shelf').onclick = () => setDisplayMode('shelf');
byId('list-return').onclick = leaveFocus;
byId('list-clear-filters').onclick = () => { resetFilters(); render(true); };
listScroll.onscroll = () => {
  if (displayMode !== 'list' || manager.hidden) return;
  listTop = listScroll.scrollTop;
  scheduleViewSave();
};
byId('shelf-button').onclick = () => toggleShelfPicker(true);
byId('shelf-return').onclick = () => toggleShelfPicker(false);
=======
  const id = focus || ':all';
  if (prefs.positions[id] && !await confirmAction('再整列しますか？', 'このマップに保存した手動配置を解除します。')) return;
  delete prefs.positions[id];
  savePrefs();
  render(true);
};
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
byId('refresh').onclick = () => perform(() => request(listing.canOperate ? 'refresh' : 'list'), setListing, '一覧を更新しました。');
byId('config-close').onclick = () => { if (!busy) settings.close(); };
settings.oncancel = event => { if (busy) event.preventDefault(); };
settings.onclose = () => { activeConfig = null; };
function hide() {
<<<<<<< HEAD
  saveView();
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  session++;
  manager.hidden = true;
  for (const dialog of document.querySelectorAll('dialog[open]')) dialog.close('cancel');
  hidePopup();
<<<<<<< HEAD
  endDrag();
=======
  drag = null;
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
}
function closeManager() {
  if (manager.hidden || document.querySelector('dialog[open]')) return;
  hide();
  nui('close').catch(() => { manager.hidden = false; busy = false; });
}
byId('close').onclick = closeManager;
<<<<<<< HEAD
const shortcutDialog = byId('shortcut-settings');
const shortcutButton = byId('shortcut-key');
const shortcutClear = byId('shortcut-clear');
const shortcutSave = byId('shortcut-save');
const shortcutCancel = byId('shortcut-cancel');
let shortcut, draftShortcut, waitingForShortcut = false, savingShortcut = false;

function setShortcutError(message) {
  const error = byId('shortcut-error');
  error.textContent = message;
  error.hidden = !message;
}
function renderShortcut() {
  const available = shortcut?.available === true;
  shortcutButton.textContent = waitingForShortcut ? 'キーを押してください…' : draftShortcut || 'キーを入力';
  shortcutButton.setAttribute('aria-pressed', String(waitingForShortcut));
  shortcutButton.disabled = !available || savingShortcut;
  shortcutClear.disabled = !available || savingShortcut || !draftShortcut;
  shortcutSave.disabled = !available || savingShortcut || waitingForShortcut || draftShortcut === shortcut.key;
  shortcutCancel.disabled = savingShortcut;
  byId('shortcut-hint').textContent = waitingForShortcut
    ? 'Esc で入力待ちをキャンセル'
    : 'ゲーム内で使っていないキーを選ぶと、操作の重複を避けられます。';
}


byId('shortcut-button').onclick = () => {
  if (busy || savingShortcut) return;
  hidePopup();
  draftShortcut = shortcut?.key || '';
  capturedModifier = null;
  waitingForShortcut = false;
  setShortcutError(shortcut?.available ? '' : 'このFiveMクライアントではショートカットを使えません。');
  renderShortcut();
  shortcutDialog.showModal();
};
shortcutButton.onclick = () => {
  waitingForShortcut = !waitingForShortcut;
  capturedModifier = null;
  setShortcutError('');
  renderShortcut();
};
shortcutClear.onclick = () => {
  draftShortcut = '';
  capturedModifier = null;
  waitingForShortcut = false;
  setShortcutError('');
  renderShortcut();
};
const shortcutModifierCodes = {
  ShiftLeft: 0xA0, ShiftRight: 0xA1,
  ControlLeft: 0xA2, ControlRight: 0xA3,
  AltLeft: 0xA4, AltRight: 0xA5
};
let capturedModifier;

function acceptShortcut(key) {
  draftShortcut = key;
  capturedModifier = null;
  waitingForShortcut = false;
  setShortcutError('');
  renderShortcut();
}

document.addEventListener('keydown', event => {
  if (!shortcutDialog.open || !waitingForShortcut) return;
  event.preventDefault();
  event.stopImmediatePropagation();
  if (event.repeat || event.isComposing) return;
  if (event.key === 'Escape') {
    capturedModifier = null;
    waitingForShortcut = false;
    setShortcutError('');
    renderShortcut();
    return;
  }

  const modifierCode = shortcutModifierCodes[event.code];
  const key = shortcut.keys?.[modifierCode || event.keyCode];
  const otherModifier = event.metaKey ||
    (event.ctrlKey && !event.code.startsWith('Control')) ||
    (event.altKey && !event.code.startsWith('Alt')) ||
    (event.shiftKey && !event.code.startsWith('Shift'));

  if (!key || otherModifier || capturedModifier) {
    capturedModifier = null;
    setShortcutError('割り当て可能なキーを1つだけ押してください。');
  } else if (modifierCode) {
    capturedModifier = event.code;
    setShortcutError('');
  } else {
    acceptShortcut(key);
  }
}, true);

document.addEventListener('keyup', event => {
  if (!shortcutDialog.open || !waitingForShortcut || event.code !== capturedModifier) return;
  event.preventDefault();
  event.stopImmediatePropagation();
  acceptShortcut(shortcut.keys[shortcutModifierCodes[event.code]]);
}, true);
shortcutDialog.addEventListener('close', () => { capturedModifier = null; });

shortcutCancel.onclick = () => shortcutDialog.close();
shortcutDialog.oncancel = event => { if (savingShortcut) event.preventDefault(); };
byId('shortcut-form').onsubmit = async event => {
  event.preventDefault();
  if (shortcutSave.disabled) return;
  const current = session;
  savingShortcut = true;
  setShortcutError('');
  renderShortcut();
  try {
    const result = await nui('saveShortcut', { key: draftShortcut });
    if (session !== current) return;
    if (!result.ok) throw Error(result.error || 'キー設定を保存できませんでした。');
    shortcut.key = result.key;
    shortcutDialog.close();
    statusText(result.key ? 'クイックアクセスキーを ' + result.key + ' に設定しました。' : 'クイックアクセスキーを解除しました。');
  } catch (error) {
    if (session === current) setShortcutError(error.message);
  } finally {
    savingShortcut = false;
    if (shortcutDialog.open) renderShortcut();
  }
};

document.addEventListener('keydown', e => {
  if (e.key !== 'Escape' || manager.hidden || document.querySelector('dialog[open]')) return;
  if (drag) endDrag();
  else if (document.querySelector('.popup:not([hidden])')) hidePopup();
  else if (pickingShelf && shelf !== null) toggleShelfPicker(false);
=======
document.addEventListener('keydown', e => {
  if (e.key !== 'Escape' || manager.hidden || document.querySelector('dialog[open]')) return;
  if (document.querySelector('.popup:not([hidden])')) hidePopup();
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  else if (selected) select(null);
  else if (focus) leaveFocus();
  else closeManager();
});
<<<<<<< HEAD
window.addEventListener('pagehide', saveView);
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
window.addEventListener('message', event => {
  if (event.data?.type === 'close') return hide();
  if (event.data?.type !== 'open' || !manager.hidden) return;
  session++;
  busy = false;
<<<<<<< HEAD
  shortcut = event.data.shortcut;
=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  listing = {};
  map = new Map();
  groups = [];
  picked.clear();
<<<<<<< HEAD
  focus = selected = previous = shelf = null;
  pickingShelf = true;
  displayMode = 'list';
  listTop = 0;
  collapsedFolders.clear();
  camera = { x: 0, y: 0, z: 1 };
  byId('mode').value = 'deps';
  resetFilters();
  loadPrefs();
  for (const id of ['shelf-picker', 'shelf-nav', 'workspace']) byId(id).hidden = true;
  detail.hidden = true;
  byId('boot-error').hidden = true;
  byId('selection').hidden = byId('context').hidden = true;
  for (const id of ['shelves', 'cards', 'edges', 'counts', 'total']) byId(id).replaceChildren();
  manager.hidden = false;
=======
  focus = selected = null;
  resetFilters();
  loadPrefs();
  detail.hidden = true;
  byId('boot-error').hidden = true;
  byId('selection').hidden = byId('context').hidden = true;
  for (const id of ['cards', 'edges', 'counts', 'total']) byId(id).replaceChildren();
  manager.hidden = false;
  search.focus();
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
  perform(() => request('list'), setListing);
});

function showConfig(name, snapshot) {
  activeConfig = { name, snapshot };
  byId('settings-title').textContent = name;
  byId('config-info').textContent = snapshot.schema.apply === 'server'
    ? '設定の反映にはサーバーの再起動が必要です。'
    : `保存版 ${snapshot.revision} / 適用版 ${snapshot.activeRevision ?? '未報告'}`;
  const container = byId('fields');
  container.replaceChildren();
  for (const field of snapshot.schema.fields) {
    const label = document.createElement('label');
    label.textContent = field.label || field.key;
    const input = document.createElement('input');
    input.name = field.key;
    const value = snapshot.values[field.key];
    if (field.type === 'boolean') {
      input.type = 'checkbox';
      input.checked = value;
    } else if (field.type === 'string') {
      input.maxLength = 4096;
      input.value = value;
    } else {
      input.type = 'number';
      input.required = true;
      input.step = field.type === 'integer' ? '1' : 'any';
      if (typeof field.min === 'number') input.min = field.min;
      if (typeof field.max === 'number') input.max = field.max;
      input.value = value;
    }
    label.append(input);
    container.append(label);
  }
  byId('config-reload').disabled = snapshot.schema.apply !== 'reload';
  if (!settings.open) settings.showModal();
}

byId('config-form').addEventListener('submit', event => {
  event.preventDefault();
  if (!activeConfig || busy) return;
  const { name, snapshot } = activeConfig;
  const values = Object.fromEntries(snapshot.schema.fields.map(field => {
    const input = event.currentTarget.elements.namedItem(field.key);
    const value = input.type === 'checkbox' ? input.checked : input.type === 'number' ? input.valueAsNumber : input.value;
    return [field.key, value];
  }));
  perform(() => request('configSave', { name, revision: snapshot.revision, values }),
    result => showConfig(name, result), '設定を保存しました。');
});
byId('config-reload').addEventListener('click', () => {
  if (!activeConfig || busy) return;
  const { name } = activeConfig;
  perform(() => request('configReload', { name }), result => showConfig(name, result), '保存済みの設定を反映しました。');
});
