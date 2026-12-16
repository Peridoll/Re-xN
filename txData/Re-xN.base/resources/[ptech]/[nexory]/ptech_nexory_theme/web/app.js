'use strict';

const editor = document.querySelector('#editor');
const form = document.querySelector('#theme-form');
const list = document.querySelector('#theme-list');
const customize = document.querySelector('#customize');
const create = document.querySelector('#create');
const apply = document.querySelector('#apply');
const save = document.querySelector('#save');
const remove = document.querySelector('#delete');
const close = document.querySelector('#close');
const nameField = document.querySelector('#name');
const deleteDialog = document.querySelector('#delete-dialog');
const status = document.querySelector('#status');
const sample = document.querySelector('#sample');
const colorFields = {};
const opacity = document.querySelector('#opacity');
const radius = document.querySelector('#radius');

let state;
let source;
let busy = false;
let lastSession = 0;

for (const [key, title] of Object.entries({
  background: '背景', surface: '部品の背景', text: '文字', muted: '補助文字', border: '枠線', accent: 'アクセント',
})) {
  const label = document.createElement('label');
  label.className = 'color';
  const controls = document.createElement('span');
  const hex = document.createElement('input');
  hex.type = 'text';
  hex.maxLength = 7;
  hex.pattern = '#[0-9A-Fa-f]{6}';
  hex.required = true;
  hex.spellcheck = false;
  hex.setAttribute('aria-label', title + 'のカラーコード');
  const field = document.createElement('input');
  field.type = 'color';
  field.setAttribute('aria-label', title + 'のカラーピッカー');
  field.addEventListener('input', () => { hex.value = field.value; });
  hex.addEventListener('input', () => { if (hex.validity.valid) field.value = hex.value; });
  controls.append(field, hex);
  label.append(title);
  const group = document.createElement('div');
  group.className = 'color-group';
  hex.id = 'color-' + key;
  label.htmlFor = hex.id;
  group.append(label, controls);
  document.querySelector('#colors').append(group);
  colorFields[key] = { field, hex };
}

async function request(route, data = {}) {
  const response = await fetch(`https://${GetParentResourceName()}/${route}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(data),
  });
  if (!response.ok) throw new Error(route);
  return response.json();
}

function showStatus(text, error = false) {
  status.textContent = text;
  status.toggleAttribute('data-error', error);
}

function readColors() {
  const values = {};
  for (const [key, { field }] of Object.entries(colorFields)) values[key] = field.value;
  return { ...values, opacity: opacity.valueAsNumber, radius: radius.valueAsNumber };
}

function colorsEdited() {
  return source && Object.entries(readColors()).some(([key, value]) => value !== source.values[key]);
}

function setControls() {
  const custom = Boolean(state.profiles[list.value]);
  const invalid = source && Object.values(colorFields).some(({ hex }) => !hex.validity.valid);
  list.disabled = busy;
  customize.disabled = busy;
  close.disabled = busy;
  create.disabled = busy;
  apply.disabled = busy || list.value === state.active || Boolean(invalid || colorsEdited());
  save.disabled = busy || Boolean(invalid);
  remove.disabled = busy;
  create.hidden = Boolean(source);
  save.hidden = !source;
  remove.hidden = !custom;
}

function renderPreview() {
  sample.removeAttribute('style');
  sample.toggleAttribute('data-ptech-themed', Boolean(source));
  document.querySelector('#default-note').hidden = Boolean(source);
  document.querySelector('#preview-note').textContent = source ? '対応画面への適用イメージ' : '標準スタイルの表示例';
  if (source) {
    const { opacity, radius, ...colors } = readColors();
    const rgb = colors.background.slice(1).match(/../g).map(hex => parseInt(hex, 16));
    for (const [key, color] of Object.entries(colors)) sample.style.setProperty('--ptech-theme-' + key, color);
    sample.style.setProperty('--ptech-theme-panel', `rgba(${rgb.join(', ')}, ${opacity / 100})`);
    sample.style.setProperty('--ptech-theme-radius', radius + 'px');
    document.querySelector('#opacity-value').value = opacity + '%';
    document.querySelector('#radius-value').value = radius + 'px';
  }
  setControls();
}

function selectSource() {
  const custom = state.profiles[list.value];
  source = custom || state.presets.find(preset => preset.id === list.value);
  customize.hidden = !source;
  if (source) {
    for (const [key, { field, hex }] of Object.entries(colorFields)) {
      field.value = source.values[key];
      hex.value = field.value;
    }
    opacity.value = source.values.opacity;
    radius.value = source.values.radius;
  }
  nameField.value = custom ? custom.name : '';
  renderPreview();
}

function render(nextState) {
  state = nextState;
  list.replaceChildren(new Option('各画面のデフォルト', 'default'));
  const presets = document.createElement('optgroup');
  presets.label = 'プリセット';
  for (const preset of state.presets) presets.append(new Option(preset.name, preset.id));
  list.append(presets);
  if (Object.keys(state.profiles).length) {
    const profiles = document.createElement('optgroup');
    profiles.label = '保存したテーマ';
    for (const [id, profile] of Object.entries(state.profiles).sort(([a], [b]) => a.localeCompare(b, 'ja', { numeric: true }))) {
      profiles.append(new Option(profile.name, id));
    }
    list.append(profiles);
  }
  list.value = state.active;
  selectSource();
}

function open(nextState) {
  if (nextState.session <= lastSession) return;
  lastSession = nextState.session;
  busy = false;
  render(nextState);
  showStatus('');
  editor.hidden = false;
  list.focus();
}

async function change(data, message) {
  if (busy) return;
  const currentSession = state.session;
  busy = true;
  setControls();
  try {
    const result = await request('changeTheme', { ...data, session: currentSession });
    if (state.session !== currentSession) return;
    if (result.error) showStatus(result.error, true);
    else {
      render(result.state);
      showStatus(message);
    }
  } catch {
    if (state.session === currentSession) showStatus('テーマ設定との通信に失敗しました。', true);
  } finally {
    if (state.session === currentSession) {
      busy = false;
      setControls();
    }
  }
}

async function closeEditor() {
  if (busy) return;
  try {
    await request('close');
  } catch {
    showStatus('テーマ設定との通信に失敗しました。', true);
  }
}

list.addEventListener('change', () => {
  selectSource();
  showStatus(list.value === state.active ? '' : 'プレビュー中');
});
create.addEventListener('click', () => {
  list.value = state.presets[0].id;
  selectSource();
  showStatus('テーマ名を付けて保存できます。');
  nameField.focus();
});
customize.addEventListener('input', () => {
  renderPreview();
  if (Object.values(colorFields).some(({ hex }) => !hex.validity.valid)) {
    showStatus('色は #RRGGBB 形式で入力してください。', true);
  } else {
    showStatus('編集内容をプレビュー中');
  }
});
apply.addEventListener('click', () => {
  void change({ action: 'select', id: list.value }, 'テーマを適用しました。');
});
form.addEventListener('submit', event => {
  event.preventDefault();
  if (!source || busy) return;
  const id = state.profiles[list.value] ? list.value : undefined;
  void change({ action: 'save', id, name: nameField.value, values: readColors() }, 'テーマを保存して適用しました。');
});
remove.addEventListener('click', () => {
  document.querySelector('#delete-name').textContent = state.profiles[list.value].name;
  deleteDialog.returnValue = '';
  deleteDialog.showModal();
});
deleteDialog.addEventListener('close', () => {
  if (deleteDialog.returnValue === 'delete') {
    void change({ action: 'delete', id: list.value }, 'テーマを削除しました。');
  }
});
close.addEventListener('click', closeEditor);
document.addEventListener('keydown', event => {
  if (!editor.hidden && !deleteDialog.open && event.key === 'Escape') {
    event.preventDefault();
    void closeEditor();
  }
});
window.addEventListener('message', ({ data }) => {
  if (data?.action === 'open') open(data.state);
  if (data?.action === 'close') {
    lastSession = Math.max(lastSession, data.session);
    if (deleteDialog.open) {
      deleteDialog.returnValue = '';
      deleteDialog.close();
    }
    editor.hidden = true;
  }
});
if (typeof GetParentResourceName === 'function') {
  request('ready').then(result => { if (result.state) open(result.state); }).catch(() => {});
}
