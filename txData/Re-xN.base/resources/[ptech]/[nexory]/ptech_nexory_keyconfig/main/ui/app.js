'use strict';
const panel = document.getElementById('panel');
const groups = document.getElementById('groups');
const notice = document.getElementById('notice');
let busy = false;
let session = 0;
const options = [{ mapper: 'keyboard', key: '', label: '未設定' }];
const keyboard = ['BACK', 'TAB', 'RETURN', 'SPACE', 'PAGEUP', 'PAGEDOWN', 'END', 'HOME',
  'LEFT', 'UP', 'RIGHT', 'DOWN', 'INSERT', 'DELETE', 'LSHIFT', 'RSHIFT', 'LCONTROL',
  'RCONTROL', 'LMENU', 'RMENU', ...'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ',
  ...Array.from({ length: 12 }, (_, i) => `F${i + 1}`),
  ...Array.from({ length: 10 }, (_, i) => `NUMPAD${i}`)];
for (const key of keyboard) options.push({ mapper: 'keyboard', key, label: key });
for (const [mapper, key, label] of [
  ['mouse_button', 'MOUSE_LEFT', 'マウス左'], ['mouse_button', 'MOUSE_RIGHT', 'マウス右'],
  ['mouse_wheel', 'IOM_WHEEL_UP', 'ホイール上'], ['mouse_wheel', 'IOM_WHEEL_DOWN', 'ホイール下'],
]) options.push({ mapper, key, label });

async function post(route, data = {}) {
  const response = await fetch(`https://${GetParentResourceName()}/${route}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data),
  });
  if (!response.ok) throw new Error('応答を取得できませんでした。');
  return response.json();
}

function render(items) {
  groups.replaceChildren();
  if (!items.length) {
    const empty = document.createElement('p');
    empty.dataset.ptechUi = 'muted';
    empty.textContent = '利用できる連携機能がありません。';
    groups.append(empty);
  }
  for (const group of items) {
    const section = document.createElement('section');
    section.dataset.ptechUi = 'divider';
    const heading = document.createElement('h2');
    heading.textContent = group.title;
    section.append(heading);
    const data = group.data;
    if (data.error || !Array.isArray(data.actions) ||
      data.actions.some(action => typeof data.keys?.[action]?.key !== 'string')) {
      const error = document.createElement('p');
      error.dataset.ptechUi = 'muted';
      error.textContent = data.error || '連携先のキー設定を読み込めませんでした。';
      section.append(error);
      groups.append(section);
      continue;
    }
    const inputs = new Map();
    for (const action of data.actions) {
      const row = document.createElement('label');
      row.className = 'row';
      const label = document.createElement('span');
      label.textContent = data.labels?.[action] || action;
      const select = document.createElement('select');
      select.dataset.ptechUi = 'control';
      for (const [index, option] of options.entries()) {
        if (data.keyboardOnly && option.mapper !== 'keyboard') continue;
        select.add(new Option(option.label, String(index)));
      }
      const binding = data.keys[action];
      const index = options.findIndex(option => option.key === binding.key &&
        (binding.key === '' || option.mapper === binding.mapper));
      if (index < 0) {
        select.add(new Option(`現在の設定: ${binding.key}`, '-1'));
        select.value = '-1';
      } else select.value = String(index);
      inputs.set(action, { select, binding });
      row.append(label, select);
      section.append(row);
    }
    const actions = document.createElement('div');
    actions.className = 'actions';
    const save = document.createElement('button');
    save.dataset.ptechUi = 'control';
    save.textContent = '保存';
    const reset = document.createElement('button');
    reset.dataset.ptechUi = 'control';
    reset.textContent = '初期値に戻す';
    const status = document.createElement('p');
    status.className = 'status';
    status.dataset.ptechUi = 'accent';
    status.setAttribute('role', 'status');
    async function submit(isReset) {
      if (busy) return;
      const current = session;
      busy = true;
      const controls = [...panel.querySelectorAll('button:not(#close), select')];
      for (const control of controls) control.disabled = true;
      status.textContent = '保存中…';
      try {
        const keys = {};
        for (const [action, input] of inputs) {
          const selected = options[Number(input.select.value)] || input.binding;
          keys[action] = { mapper: selected.mapper, key: selected.key };
        }
        const result = await post('save', {
          id: group.id, token: group.token, revision: data.revision, keys, reset: isReset,
        });
        if (current !== session) return;
        if (result.error) { status.textContent = result.error; return; }
        data.revision = result.revision;
        data.keys = result.keys;
        for (const [action, input] of inputs) {
          input.binding = result.keys[action];
          input.select.value = String(options.findIndex(option => option.key === input.binding.key &&
            (option.key === '' || option.mapper === input.binding.mapper)));
        }
        status.textContent = isReset ? '初期値に戻しました。' : '保存しました。';
      } catch (error) {
        if (current === session) status.textContent = `${error.message} 再取得して設定を確認してください。`;
      } finally {
        if (current === session) {
          busy = false;
          for (const control of controls) control.disabled = false;
        }
      }
    }
    save.addEventListener('click', () => submit(false));
    reset.addEventListener('click', () => submit(true));
    actions.append(save, reset);
    section.append(actions, status);
    groups.append(section);
  }
}

async function close() {
  try { await post('close'); } catch (error) { notice.textContent = error.message; }
}
document.getElementById('close').addEventListener('click', close);
document.addEventListener('keydown', event => {
  if (!panel.hidden && event.key === 'Escape') { event.preventDefault(); close(); }
});
const refresh = document.getElementById('refresh');
refresh.addEventListener('click', async () => {
  if (busy) return;
  busy = true;
  const current = session;
  try {
    const result = await post('refresh');
    if (current !== session) return;
    if (result.error) throw new Error(result.error);
    render(result.groups);
    notice.textContent = '';
  } catch (error) {
    if (current === session) notice.textContent = error.message;
  } finally {
    if (current === session) busy = false;
  }
});
window.addEventListener('message', ({ data }) => {
  if (data.type === 'open') {
    session++;
    busy = false;
    refresh.disabled = false;
    panel.hidden = false;
    notice.textContent = '';
    render(data.groups);
  } else if (data.type === 'close') {
    session++;
    panel.hidden = true;
  } else if (data.type === 'changed') {
    notice.textContent = '連携状態・設定が変わりました。再取得すると編集中の内容が置き換わります。';
  }
});
