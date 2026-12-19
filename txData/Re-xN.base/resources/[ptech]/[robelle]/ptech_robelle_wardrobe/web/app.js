'use strict';

const inGame = typeof GetParentResourceName === 'function';
const el = id => document.getElementById(id);
const slots = { head: '帽子', torso: '上着', legs: 'パンツ', feet: '靴' };
const torsoTypes = { 3: '腕・手袋', 8: 'インナー', 10: 'ワッペン', 11: 'アウター' };
const models = { mp_m_freemode_01: '男性', mp_f_freemode_01: '女性' };
const drafts = new Map(Object.keys(models).map(model => [model, new Map()]));
const draft = () => drafts.get(el('model').value);
let slot = 'torso';
let token = '';
let linked = false;
let catalogRun = 0;
let sessionRun = 0;
let next;
let filters;
let page = 'atelier';
let initializedModel = false;
let savePending = false;

function status(message = '', failed = false) {
  el('status').textContent = message;
  el('status').classList.toggle('error', failed);
  el('status').hidden = !message;
}

function node(tag, text, className) {
  const result = document.createElement(tag);
  if (text) result.textContent = text;
  if (className) result.className = className;
  return result;
}

function handle(element, event, handler) {
  element.addEventListener(event, async value => {
    value.preventDefault();
    const control = element.id !== 'save' && (value.submitter || (element.matches('button') && element));
    if (control?.disabled) return;
    if (control) control.disabled = true;
    try {
      await handler(value);
    } catch (error) {
      status(error.message, true);
    } finally {
      if (control) control.disabled = false;
    }
  });
}

function button(label, handler, style = 'secondary') {
  const result = node('button', label, style);
  result.type = 'button';
  handle(result, 'click', handler);
  return result;
}

function fields(form) {
  return Object.fromEntries(new FormData(form));
}

async function web(path, method = 'GET', body) {
  const headers = token ? { Authorization: 'Bearer ' + token } : {};
  if (body) headers['Content-Type'] = 'application/json';
  const response = await fetch('./api' + path, {
    method, headers, body: body ? JSON.stringify(body) : undefined,
  });
  const data = await response.json();
  if (response.status === 401 && token && path !== '/login') resetWebSession();
  if (!response.ok) throw new Error(data.error || '通信に失敗しました。');
  return data;
}

async function nui(route, body = {}) {
  const response = await fetch('https://' + GetParentResourceName() + '/' + route, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
  const data = await response.json();
  if (data.error) throw new Error(data.error);
  return data;
}

const game = (action, payload) => nui('request', { action, payload });
const canSave = () => inGame ? linked : Boolean(token);

function showPage(name) {
  page = name;
  for (const panel of document.querySelectorAll('.page')) panel.hidden = panel.id !== name;
  for (const tab of document.querySelectorAll('nav [data-page]')) {
    if (tab.dataset.page === name) tab.setAttribute('aria-current', 'page');
    else tab.removeAttribute('aria-current');
  }
}

function setAccount() {
  el('login').hidden = inGame || Boolean(token);
  el('web-link').hidden = inGame || !token || linked;
  el('game-link').hidden = !inGame || linked;
  el('logout').hidden = inGame || !token;
  el('account-status').textContent = linked ? 'ゲームとWebで同じコーデを使用できます。'
    : inGame ? 'Webアカウントと連携すると、両方の画面でコーデを保存できます。'
      : token ? 'ゲームと連携すると、保存したコーデを街で呼び出せます。' : '';
  el('collection-actions').hidden = !canSave();
  el('worn').hidden = !inGame;
  el('save-hint').hidden = !inGame || linked;
  renderDraft();
}

function resetWebSession() {
  token = '';
  linked = false;
  sessionRun++;
  for (const look of drafts.values()) look.clear();
  el('save').reset();
  el('catalog').replaceChildren();
  el('catalog-note').textContent = '服を選ぶにはログインしてください。';
  el('more').hidden = true;
  el('link-code').hidden = true;
  el('link-code').value = '';
  renderSaved([]);
  setAccount();
  showPage('account');
}

function renderDraft() {
  const current = draft();
  const rows = Object.entries(slots).map(([key, label]) => {
    const pick = current.get(key);
    const details = node('div');
    details.append(node('small', label));
    if (pick) details.append(node('strong', pick.label), node('small', '色柄 ' + (pick.texture + 1)));
    const row = node('li');
    row.append(details);
    if (pick) row.append(button('外す', () => { current.delete(key); renderDraft(); }));
    return row;
  });
  el('draft').replaceChildren(...rows);
  for (const card of el('catalog').children) {
    card.classList.toggle('chosen', String(current.get(slot)?.id) === card.dataset.id);
  }
  el('save-button').disabled = savePending || !canSave() || !current.size;
}

function photo(item) {
  const sample = node('div', '', 'sample ' + item.slot);
  if (!item.image_url) return sample;
  try {
    const url = new URL(item.image_url, location.href);
    if ((url.protocol !== 'https:' && url.origin !== location.origin) || url.username || url.password) return sample;
    const image = node('img');
    image.alt = '';
    image.loading = 'lazy';
    image.referrerPolicy = 'no-referrer';
    image.addEventListener('load', () => sample.classList.add('has-image'), { once: true });
    image.addEventListener('error', () => image.remove(), { once: true });
    image.src = url.href;
    sample.append(image);
  } catch {}
  return sample;
}

function clothingCard(item) {
  const row = node('li', '', 'clothing');
  row.dataset.id = String(item.id);
  const details = node('div', '', 'clothing-body');
  const type = item.slot === 'torso' ? torsoTypes[item.component] : slots[item.slot];
  const tag = [type, item.category].filter(Boolean).join(' · ');
  details.append(node('strong', item.label), node('small', tag || '服番号 ' + item.drawable));
  const controls = node('div', '', 'clothing-controls');
  const color = node('input');
  color.type = 'number';
  color.min = '1';
  color.max = String(item.textures);
  color.required = true;
  const selected = draft().get(item.slot);
  color.value = String(Number(item.id) === selected?.id ? selected.texture + 1 : 1);
  color.setAttribute('aria-label', item.label + 'の色柄番号');
  const colorLabel = node('label', '色柄 / ' + item.textures);
  colorLabel.append(color);
  const choose = button('選ぶ', () => {
    if (!color.reportValidity()) return;
    draft().set(item.slot, { id: Number(item.id), texture: Number(color.value) - 1, label: item.label });
    renderDraft();
  });
  choose.setAttribute('aria-label', item.label + 'を選ぶ');
  controls.append(colorLabel, choose);
  details.append(controls);
  row.append(photo(item), details);
  return row;
}

async function loadCatalog(append = false) {
  if (append && !next) return;
  const run = ++catalogRun;
  if (!append) {
    filters = { model: el('model').value, slot, q: fields(el('search')).q };
    el('catalog').replaceChildren();
    el('catalog-note').textContent = '読み込み中…';
  }
  el('more').hidden = true;
  if (!inGame && !token) {
    el('catalog-note').textContent = '服を選ぶにはログインしてください。';
    return;
  }
  const request = { ...filters, after: append ? next : 0 };
  try {
    const data = inGame ? await game('catalog', request) : await web('/catalog?' + new URLSearchParams(request));
    if (run !== catalogRun || (!inGame && !token)) return;
    const items = Array.isArray(data.items) ? data.items : [];
    el('catalog').append(...items.map(clothingCard));
    el('catalog-note').textContent = !append && !items.length ? '該当する服がありません。' : '';
    next = data.next || null;
    el('more').hidden = !next;
    renderDraft();
  } catch (error) {
    if (run !== catalogRun) return;
    el('catalog-note').textContent = error.message;
    el('more').hidden = !append;
  }
}

function showDialog(title, description, { code = '', confirm = false } = {}) {
  const dialog = el('dialog');
  el('dialog-title').textContent = title;
  el('dialog-description').textContent = description;
  el('dialog-confirm').hidden = !confirm;
  el('dialog-cancel').textContent = confirm ? 'キャンセル' : '閉じる';
  el('share-code').hidden = !code;
  el('share-code').value = code;
  dialog.returnValue = 'cancel';
  dialog.showModal();
  if (code) el('share-code').select();
  return new Promise(resolve => {
    dialog.addEventListener('close', () => resolve(dialog.returnValue === 'confirm'), { once: true });
  });
}

function renderSaved(outfits) {
  const rows = Array.isArray(outfits) ? outfits : [];
  el('saved-note').textContent = rows.length ? '' : canSave() ? '保存したコーデはありません。'
    : inGame ? 'アカウントを連携すると、保存したコーデをここで確認できます。' : 'ログインすると、保存したコーデを確認できます。';
  el('saved').replaceChildren(...rows.map(outfit => {
    const pieces = Array.isArray(outfit.pieces) ? outfit.pieces : [];
    const line = pieces.map(piece => {
      const texture = piece?.variations?.[0]?.texture;
      return piece?.label ? piece.label + (Number.isInteger(texture) ? ' · 色柄 ' + (texture + 1) : '') : '';
    }).filter(Boolean).join(' / ');
    const row = node('li');
    row.append(node('h3', outfit.label), node('p', [models[outfit.model], line].filter(Boolean).join(' ｜ '), 'muted'));
    const actions = node('div', '', 'actions');
    if (inGame) {
      actions.append(button('着替える', () => game('apply', outfit.id), 'primary'));
      if (pieces.length >= 2) actions.append(button('キットにまとめる', async () => {
        const result = await game('pack', outfit.id);
        status(result.message);
      }));
    } else {
      actions.append(button('コードを発行', async () => {
        const { code } = await web('/outfits/' + outfit.id + '/code', 'POST');
        await showDialog('コーデコード', '有効期間は7日間です。再発行すると前のコードは無効になります。', { code });
      }));
    }
    actions.append(button('削除', async () => {
      if (!await showDialog('コーデを削除', '「' + outfit.label + '」を削除しますか？', { confirm: true })) return;
      if (inGame) await game('delete', outfit.id);
      else await web('/outfits/' + outfit.id, 'DELETE');
      await refresh();
      status('コーデを削除しました。');
    }));
    row.append(actions);
    return row;
  }));
}

async function refresh() {
  const run = ++sessionRun;
  if (!inGame && !token) {
    renderSaved([]);
    return;
  }
  let state;
  let outfits;
  if (inGame) {
    state = await game('state');
    outfits = state.outfits;
  } else {
    const [account, saved] = await Promise.all([web('/state'), web('/outfits')]);
    state = account;
    outfits = saved.outfits;
  }
  if (run !== sessionRun) return;
  linked = state.linked === true;
  if (inGame && !initializedModel && models[state.model]) {
    el('model').value = state.model;
    initializedModel = true;
  }
  setAccount();
  renderSaved(outfits);
}

for (const tab of document.querySelectorAll('[data-page]')) {
  handle(tab, 'click', async () => {
    status();
    showPage(tab.dataset.page);
    if (page !== 'atelier') await refresh();
    else if (!inGame && !token) await loadCatalog();
  });
}
for (const control of document.querySelectorAll('[data-slot]')) {
  handle(control, 'click', async () => {
    slot = control.dataset.slot;
    for (const other of document.querySelectorAll('[data-slot]')) {
      other.setAttribute('aria-pressed', String(other === control));
    }
    await loadCatalog();
  });
}
handle(el('model'), 'change', () => { renderDraft(); return loadCatalog(); });
handle(el('search'), 'submit', () => loadCatalog());
handle(el('more'), 'click', () => loadCatalog(true));
handle(el('close'), 'click', () => nui('close'));

handle(el('login'), 'submit', async event => {
  const credentials = fields(el('login'));
  if (event.submitter?.value === 'register') {
    await web('/register', 'POST', credentials);
    status('登録しました。同じIDとパスワードでログインしてください。');
    return;
  }
  const result = await web('/login', 'POST', credentials);
  token = result.token;
  el('login').reset();
  status();
  await Promise.all([refresh(), loadCatalog()]);
  showPage('atelier');
});

handle(el('logout'), 'click', async () => {
  try { await web('/logout', 'POST'); }
  finally { resetWebSession(); }
});

handle(el('issue-link'), 'click', async () => {
  const { code } = await web('/link', 'POST');
  el('link-code').value = code;
  el('link-code').hidden = false;
  el('link-code').select();
});

handle(el('game-link'), 'submit', async () => {
  const result = await game('link', fields(el('game-link')).code);
  el('game-link').reset();
  await refresh();
  status(result.message || 'アカウントを連携しました。');
});

handle(el('save'), 'submit', async () => {
  if (savePending || !canSave() || !draft().size) return;
  const current = draft();
  const sent = [...current];
  const label = fields(el('save')).label;
  const payload = { label, model: el('model').value, picks: sent.map(([, pick]) => ({ id: pick.id, texture: pick.texture })) };
  savePending = true;
  renderDraft();
  try {
    if (inGame) await game('save', payload);
    else await web('/outfits', 'POST', payload);
    for (const [key, pick] of sent) if (current.get(key) === pick) current.delete(key);
    if (fields(el('save')).label === label) el('save').reset();
    await refresh();
    status('コーデを保存しました。');
  } finally {
    savePending = false;
    renderDraft();
  }
});

handle(el('import'), 'submit', async () => {
  const payload = fields(el('import'));
  if (inGame) await game('import', payload);
  else await web('/outfits/import', 'POST', payload);
  el('import').reset();
  await refresh();
  status('コーデを取り込みました。');
});

handle(el('worn'), 'submit', async () => {
  const result = await game('saveWorn', fields(el('worn')).label);
  el('worn').reset();
  await refresh();
  status(result.message || '着用中のコーデを保存しました。');
});

if (inGame) {
  document.body.classList.add('in-game');
  el('close').hidden = false;
  async function open() {
    if (!el('app').hidden) return;
    el('app').hidden = false;
    status();
    try { await refresh(); }
    catch (error) { status(error.message, true); }
    await loadCatalog();
  }
  window.addEventListener('message', event => {
    if (event.data?.type === 'open') open();
    if (event.data?.type === 'close') {
      if (el('dialog').open) el('dialog').close('cancel');
      el('app').hidden = true;
    }
  });
  window.addEventListener('keydown', event => {
    if (event.key === 'Escape' && !el('app').hidden && !el('dialog').open) {
      event.preventDefault();
      nui('close').catch(error => status(error.message, true));
    }
  });
  nui('ready').then(state => { if (state.opened) open(); }).catch(error => status(error.message, true));
} else {
  document.body.classList.add('web');
  el('app').hidden = false;
  showPage('account');
}
setAccount();
