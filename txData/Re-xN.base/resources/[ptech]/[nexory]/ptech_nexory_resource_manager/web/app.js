'use strict';

const byId = id => document.getElementById(id);
const manager = byId('manager');
const shortcutPreview = byId('shortcut-preview');
const search = byId('search');
const listScroll = byId('list-scroll');
const resourceRows = byId('resource-rows');
const folderRows = byId('folder-rows');
const folderTree = byId('folder-tree');
const directories = folderTree.closest('.directories');
const breadcrumbs = byId('breadcrumbs');
const confirmation = byId('confirm');
const detailPanel = byId('resource-detail');
const detailBody = detailPanel.querySelector('.detail-body');
const detailTitle = byId('detail-name');
const detailPlaceholder = byId('detail-placeholder');
const detailActions = byId('detail-actions');
const detailForm = byId('detail-form');
const detailInput = byId('detail-input');
const detailRefresh = byId('detail-refresh');
const resourceBrowser = byId('resource-browser');
const commandPage = byId('command-page');
const commandList = byId('command-list');
const commandDetail = byId('command-detail');
const commandResource = byId('command-resource');
const commandScope = byId('command-scope');
const commandSearch = byId('command-search');
const commandPlay = byId('command-play');
const commandEntry = byId('command-entry');
const commandArguments = byId('command-arguments');
const contextMenu = byId('context-menu');
const contextOption = byId('context-option');
const folderNameDialog = byId('folder-name-dialog');
const folderNameInput = byId('folder-name-input');
const folderLabelsKey = 'ptech_resource_manager.folder_labels';
const resourceViewKey = 'ptech_resource_manager.resource_view';
const resourceNameDialog = byId('resource-name-dialog');
const resourceNameInput = byId('resource-name-input');
const hiddenDialog = byId('hidden-dialog');

const runtimeLabels = { start: '起動', stop: '停止', restart: '再起動' };
const collator = new Intl.Collator('ja', { numeric: true, sensitivity: 'base' });
let listing, recentResource;
let session = 0, busy = false, nextRequest = 0;
let startupRevision, startupRefreshRequired = false, checkingStartup = false;
let requestQueue = Promise.resolve();
let folderHistory = [''], folderIndex = 0, folders = new Map();
const expandedFolders = new Set();
const folderLabels = readFolderLabels();
let resourceView = readResourceView();
let detailName, detailData, detailTicket = 0;
let contextAnchor, editingFolder, editingResource, newStamp;
let savedPosition;
let commandView;

function element(tag, text, className) {
  const el = document.createElement(tag);
  if (text != null) el.textContent = text;
  if (className) el.className = className;
  return el;
}

function rowButton(label, action, accessibleName, onClick = null, disabled = false) {
  const button = element('button', label);
  button.type = 'button';
  button.dataset.action = action;
  button.dataset.ptechUi = 'control';
  button.setAttribute('aria-label', accessibleName);
  button.onclick = onClick;
  button.disabled = disabled;
  return button;
}

function statusText(message, failed = false) {
  const status = byId('status');
  status.textContent = message;
  status.title = message;
  status.classList.toggle('error', failed);
}

async function nui(endpoint, payload = {}) {
  const response = await fetch('https://' + GetParentResourceName() + '/' + endpoint, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload)
  });
  return response.json();
}

function request(action, payload, current) {
  const job = requestQueue.then(async () => {
    const wait = nextRequest - performance.now();
    if (wait > 0) await new Promise(resolve => setTimeout(resolve, wait));
    if (session !== current || manager.hidden) throw new Error('画面を閉じました。');
    nextRequest = performance.now() + 180;
    const result = await nui('request', { action, payload });
    if (!result.ok) {
      const error = new Error(result.error || '操作に失敗しました。');
      error.code = result.code;
      throw error;
    }
    return result.data;
  });
  requestQueue = job.catch(() => {});
  return job;
}

function detectStartupChange(revision) {
  if (startupRevision === undefined || startupRevision === revision || startupRefreshRequired) return;
  startupRefreshRequired = true;
  return true;
}

setInterval(async () => {
  if (manager.hidden || !listing || busy || checkingStartup || startupRefreshRequired) return;
  const current = session;
  checkingStartup = true;
  try {
    const result = await request('startupStatus', {}, current);
    if (current === session && detectStartupChange(result.startupRevision)) render();
  } catch { /* An explicit refresh can still be requested. */ }
  finally { checkingStartup = false; }
}, 2500);

async function perform(work, { name, message, refreshOnError = false, stamp = false } = {}) {
  if (busy || manager.hidden) return;
  const current = session;
  busy = true;
  manager.setAttribute('aria-busy', 'true');
  statusText('処理中…');
  try {
    const result = await work(current);
    if (current !== session) return;
    if (result) {
      listing = result;
      recentResource = name;
      if (stamp) newStamp = name;
      detectStartupChange(result.startupRevision);
    }
    statusText(result && message ? message : '');
  } catch (error) {
    if (current !== session) return;
    statusText(error.message, true);
    if (error.code === 'startup_changed') {
      startupRefreshRequired = true;
      byId('refresh').focus();
    } else if (refreshOnError) {
      try {
        const result = await request('list', {}, current);
        if (current === session) {
          listing = result;
          detectStartupChange(result.startupRevision);
        }
      } catch { /* Leave the original operation error visible. */ }
    }
  } finally {
    if (current === session) {
      busy = false;
      manager.setAttribute('aria-busy', 'false');
      render();
    }
  }
}

function confirmRuntime(operation, name, plan) {
  const label = runtimeLabels[operation];
  byId('confirm-title').textContent = resourceLabel(name) + ' を' + label + 'しますか？';
  byId('confirm-submit').textContent = label;
  const planBody = byId('confirm-plan');
  planBody.replaceChildren();
  for (const [heading, resources] of [['停止する順番', plan.stop], ['起動する順番', plan.start]]) {
    if (!resources?.length) continue;
    const list = element('ul');
    for (const resource of resources) list.append(element('li', resourceLabel(resource)));
    planBody.append(element('p', heading), list);
  }
  confirmation.returnValue = 'cancel';
  return new Promise(resolve => {
    confirmation.addEventListener('close', () => resolve(confirmation.returnValue === 'confirm'), { once: true });
    confirmation.showModal();
  });
}

function runRuntime(operation, name) {
  perform(async current => {
    const payload = { operation, names: [name] };
    const preview = await request('runtime', payload, current);
    if (!preview.confirm) return preview;
    if (current !== session || !await confirmRuntime(operation, name, preview.confirm)) return;
    return request('runtime', { ...payload, token: preview.token }, current);
  }, { name, message: resourceLabel(name) + ' を' + runtimeLabels[operation] + 'しました。', refreshOnError: true });
}

function setAutoStart(name, enabled) {
  if (startupRefreshRequired) return;
  perform(current => request('setting', {
    operation: enabled ? 'enable' : 'disable',
    names: [name],
    startupRevision
  }, current),
    { name, message: resourceLabel(name) + ' の自動起動を ' + (enabled ? 'ON' : 'OFF') + ' にしました。',
      refreshOnError: true, stamp: enabled });
}

function autoStartEnabled(row) {
  return row.autoStart === true && row.skipNext !== true;
}

function closeContextMenu(restoreFocus = false) {
  if (contextMenu.hidden) return;
  contextMenu.hidden = true;
  if (restoreFocus) contextAnchor?.focus({ preventScroll: true });
  contextAnchor = null;
}

function showContextMenu(event, trigger, label, option, action, more = []) {
  event.preventDefault();
  contextAnchor = trigger;
  contextMenu.setAttribute('aria-label', label);
  const options = [[option, action], ...more].map(([text, run], index) => {
    const button = index === 0 ? contextOption : rowButton(null, 'context', text);
    button.setAttribute('role', 'menuitem');
    button.textContent = text;
    button.disabled = !run;
    button.onclick = run && (() => {
      closeContextMenu(true);
      run();
    });
    return button;
  });
  contextMenu.replaceChildren(...options);
  contextMenu.hidden = false;
  const bounds = manager.getBoundingClientRect();
  const anchor = trigger.getBoundingClientRect();
  const x = event.type === 'keydown' ? anchor.left : event.clientX;
  const y = event.type === 'keydown' ? anchor.bottom : event.clientY;
  contextMenu.style.left = Math.max(bounds.left + 4, Math.min(x, bounds.right - contextMenu.offsetWidth - 4)) + 'px';
  contextMenu.style.top = Math.max(bounds.top + 4, Math.min(y, bounds.bottom - contextMenu.offsetHeight - 4)) + 'px';
  (options.find(button => !button.disabled) || contextMenu).focus({ preventScroll: true });
}

contextMenu.onkeydown = event => {
  if (event.key !== 'ArrowDown' && event.key !== 'ArrowUp') return;
  const buttons = [...contextMenu.querySelectorAll('button:not(:disabled)')];
  if (!buttons.length) return;
  event.preventDefault();
  const index = buttons.indexOf(document.activeElement) + (event.key === 'ArrowDown' ? 1 : -1);
  buttons[(index + buttons.length) % buttons.length].focus();
};

function openStartupMenu(event, row) {
  const enabled = autoStartEnabled(row);
  const unavailable = row.fixedStartup ? '固定起動' : row.required ? '参加前の起動が必須'
    : row.startupLocked ? '設定がロック中' : startupRefreshRequired ? '右上の「更新」を押してください'
    : listing.startupUnavailable ? '起動設定を読み込めません' : !row.permissions?.startup ? '設定権限がありません' : '';
  const trigger = event.currentTarget.querySelector('.resource-name, .power-button:not(:disabled)') ||
    detailTitle;
  const option = unavailable || (enabled ? '次回から非起動' : '次回から起動');
  showContextMenu(event, trigger, 'リソースの操作', option, unavailable ? null : () => {
    if (detailName !== row.name && detailForm.hidden) openDetail(row.name, false);
    setAutoStart(row.name, !enabled);
  }, [
    ['表示名を編集', () => editResourceName(row.name)],
    ['非表示にする', () => {
      if (!saveResourceView(row.name, { hidden: true })) return;
      statusText(resourceLabel(row.name) + ' を非表示にしました。');
      render();
    }]
  ]);
}

document.addEventListener('pointerdown', event => {
  if (!contextMenu.contains(event.target)) closeContextMenu();
});
listScroll.addEventListener('scroll', () => closeContextMenu());
directories.addEventListener('scroll', () => closeContextMenu());

function detailStatus(message, failed = false) {
  const status = byId('detail-status');
  status.textContent = message;
  status.classList.toggle('error', failed);
}

function showDetail(data) {
  detailData = data;
  byId('detail-description').textContent = data.description || '説明はまだ登録されていません。';
  byId('detail-description').hidden = false;
  byId('detail-edit').hidden = !data.canEditDescription;
  byId('detail-reload').hidden = !data.descriptionError;
  detailForm.hidden = true;
  detailRefresh.disabled = false;
  detailStatus(data.descriptionError || '', !!data.descriptionError);
  renderMapPoints(data.map);
}

function renderMapPoints(map) {
  const section = byId('map-locations');
  section.hidden = !map;
  byId('map-feedback').textContent = '';
  byId('map-feedback').classList.remove('error');
  if (!map) {
    byId('map-points').replaceChildren();
    return;
  }
  const points = Array.isArray(map.locations) ? map.locations : [];
  const notice = [map.warning, !points.length &&
    '座標を取得できませんでした。map-locations.json で登録できます。'].filter(Boolean).join(' ');
  byId('map-notice').textContent = notice;
  byId('map-notice').hidden = !notice;
  byId('map-points').replaceChildren(...points.map(point => {
    const row = element('li');
    const text = element('div', null, 'map-point-text');
    const approximate = point.kind === 'nearby';
    const label = point.label + (approximate ? '（付近）' : '');
    const heading = element('strong', label);
    heading.title = label;
    const coords = [point.x, point.y, point.z].map(value => value.toFixed(2)).join(', ');
    text.append(heading, element('small', coords));
    const buttons = element('div', null, 'map-point-actions');
    const mark = rowButton('マーク', 'map-mark', label + ' を地図にマーク', () => useMapPoint(point, 'mark'));
    const teleport = rowButton('テレポート', 'map-teleport', label + ' へテレポート', () => useMapPoint(point, 'teleport'),
      !map.canTeleport || !map.running);
    if (!map.canTeleport) teleport.title = 'テレポート権限がありません。';
    else if (!map.running) teleport.title = 'マップを起動してからテレポートできます。';
    buttons.append(mark, teleport);
    row.append(text, buttons);
    return row;
  }));
}

let mapActionPending = false;
async function useMapPoint(point, operation) {
  if (mapActionPending) return;
  const current = session;
  const ticket = detailTicket;
  const feedback = byId('map-feedback');
  mapActionPending = true;
  feedback.classList.remove('error');
  feedback.textContent = '処理中…';
  try {
    await request('mapAction', { name: detailName, point: point.id, operation }, current);
    if (current !== session) return;
    if (operation === 'teleport') byId('close').click();
    else if (ticket === detailTicket) feedback.textContent = '地図にマークを付けました。';
  } catch (error) {
    if (current !== session || ticket !== detailTicket) return;
    feedback.textContent = error.message;
    feedback.classList.add('error');
  } finally {
    mapActionPending = false;
  }
}

function renderDetailName(name) {
  detailTitle.textContent = resourceLabel(name);
  detailTitle.title = name;
  const original = byId('detail-original');
  original.textContent = name;
  original.hidden = !resourceView.get(name)?.label;
}

function markResourceSelection() {
  for (const row of resourceRows.rows) {
    const selected = row.dataset.resource === detailName;
    row.toggleAttribute('data-selected', selected);
    const button = row.querySelector('.resource-name');
    if (selected) button.setAttribute('aria-current', 'true');
    else button.removeAttribute('aria-current');
  }
}

async function openDetail(name, focus = true, scrollTop = 0, refresh = false) {
  if (!detailPanel.hidden && detailName === name && !detailForm.hidden) return;
  const current = session;
  const ticket = ++detailTicket;
  detailName = name;
  detailData = null;
  detailRefresh.disabled = true;
  renderDetailName(name);
  renderMapPoints(null);
  byId('detail-description').textContent = '';
  byId('detail-description').hidden = false;
  byId('detail-edit').hidden = byId('detail-reload').hidden = detailForm.hidden = true;
  byId('detail-save').disabled = byId('detail-cancel').disabled = false;
  detailInput.readOnly = false;
  detailStatus('詳細を読み込んでいます…');
  detailPlaceholder.hidden = true;
  detailPanel.hidden = false;
  markResourceSelection();
  renderDetailActions(listing.resources.find(row => row.name === name));
  if (focus) detailTitle.focus({ preventScroll: true });
  try {
    const data = await request('details', refresh ? { name, refresh: true } : { name }, current);
    if (current === session && ticket === detailTicket) {
      showDetail(data);
      detailBody.scrollTop = scrollTop;
      if (refresh && !data.descriptionError) {
        const resource = listing.resources.find(row => row.name === name);
        if (resource) resource.description = data.description;
        if (search.value.trim()) render();
        detailStatus('詳細を再読み込みしました。');
      }
    }
  } catch (error) {
    if (current !== session || ticket !== detailTicket) return;
    detailStatus(error.message, true);
    byId('detail-reload').hidden = false;
  } finally {
    if (current === session && ticket === detailTicket) detailRefresh.disabled = false;
  }
}

function clearDetail() {
  detailTicket++;
  detailName = detailData = null;
  detailPanel.hidden = true;
  detailForm.hidden = true;
  detailPlaceholder.hidden = true;
}

byId('detail-reload').onclick = () => {
  detailForm.hidden = true;
  openDetail(detailName, true, detailBody.scrollTop, true);
};
detailRefresh.onclick = () => openDetail(detailName, false, detailBody.scrollTop, true);
byId('detail-edit').onclick = () => {
  detailInput.value = detailData.description;
  byId('detail-description').hidden = byId('detail-edit').hidden = true;
  detailForm.hidden = false;
  detailRefresh.disabled = true;
  detailInput.focus();
};
byId('detail-cancel').onclick = () => showDetail(detailData);

detailForm.onsubmit = async event => {
  event.preventDefault();
  const save = byId('detail-save');
  if (!detailData?.canEditDescription || save.disabled) return;
  const name = detailName;
  const current = session;
  const ticket = detailTicket;
  save.disabled = byId('detail-cancel').disabled = true;
  detailInput.readOnly = true;
  detailStatus('保存しています…');
  try {
    const data = await request('descriptionSave', {
      name, description: detailInput.value, expectedDescription: detailData.description
    }, current);
    if (current !== session) return;
    const row = listing?.resources?.find(resource => resource.name === name);
    if (row) {
      row.description = data.description;
      render();
    }
    if (ticket === detailTicket) {
      showDetail(data);
      detailStatus('説明を保存しました。');
      byId('detail-edit').focus();
    }
  } catch (error) {
    if (current !== session || ticket !== detailTicket) return;
    detailStatus(error.message, true);
    if (error.code === 'description_changed') byId('detail-reload').hidden = false;
  } finally {
    if (current === session && ticket === detailTicket) {
      save.disabled = byId('detail-cancel').disabled = false;
      detailInput.readOnly = false;
    }
  }
};

function stateLabel(row) {
  if (row.state === 'stopping') return '停止処理中';
  if (row.state === 'starting') return '起動処理中';
  if (row.state === 'started') return row.ready === false ? '起動済み・準備中' : '稼働中';
  if (['stopped', 'uninitialized'].includes(row.state)) return '停止中';
  return '状態不明';
}

function startupStateLabel(row) {
  if (row.fixedStartup) return '固定起動';
  if (row.skipNext) return '次回だけOFF';
  return autoStartEnabled(row) ? '自動起動ON' : '自動起動OFF';
}

function isContextMenuKey(event) {
  return event.key === 'ContextMenu' || (event.shiftKey && event.key === 'F10');
}

function renderRow(row, showFolder) {
  const tr = element('tr');
  tr.dataset.resource = row.name;
  tr.toggleAttribute('data-recent', row.name === recentResource);
  tr.onclick = () => openDetail(row.name);
  tr.oncontextmenu = event => openStartupMenu(event, row);
  tr.onkeydown = event => { if (isContextMenuKey(event)) openStartupMenu(event, row); };

  const name = element('td');
  const label = element('div', null, 'resource-label');
  const displayName = resourceLabel(row.name);
  const nameButton = rowButton(displayName, 'details', displayName + ' の詳細を開く');
  nameButton.className = 'resource-name';
  label.append(nameButton);
  if (row.problem || row.failed) {
    const warning = element('span', '要確認', 'warning');
    warning.title = row.problem || '直前の操作に失敗しました。';
    label.append(warning);
  }
  name.append(label);
  if (resourceView.get(row.name)?.label) name.append(element('small', row.name, 'original-name'));
  if (showFolder && row.folder) name.append(element('span', displayFolderPath(folderPath(row.folder)), 'resource-folder'));

  const state = element('td', null, 'resource-state');
  const badge = element('span', null, 'state-dot');
  badge.dataset.state = row.state;
  badge.setAttribute('aria-hidden', 'true');
  state.append(badge, element('span', stateLabel(row), 'state-label'));
  state.title = stateLabel(row) + ' · ' + startupStateLabel(row);
  tr.append(name, state);
  return tr;
}

function renderDetailActions(row) {
  const running = row.state === 'started';
  const stopping = row.state === 'stopping';
  const stopped = row.state === 'stopped' || row.state === 'uninitialized';
  const actions = element('div', null, 'resource-actions');
  const protectedResource = row.fixed || row.locked || row.self;
  const displayName = resourceLabel(row.name);
  const disabled = listing.startupUnavailable;
  const powerOperation = running || stopping ? 'stop' : 'start';
  const state = stateLabel(row);
  const startupState = startupStateLabel(row);
  const powerArea = element('div', null, 'power-area');
  const icon = element('span', null, 'power-icon');
  icon.setAttribute('aria-hidden', 'true');
  const powerState = running ? 'on' : 'off';
  if (row.fixedStartup) {
    const mark = element('span', null, 'power-mark');
    mark.dataset.power = powerState;
    mark.setAttribute('role', 'img');
    mark.setAttribute('aria-label', state + ' · ' + startupState);
    mark.title = state + ' · ' + startupState;
    mark.append(icon);
    powerArea.append(mark);
  } else {
    const powerLabel = displayName + ' を' + runtimeLabels[powerOperation];
    const power = rowButton(null, 'power', powerLabel, () => runRuntime(powerOperation, row.name),
      protectedResource || disabled || !row.permissions?.[powerOperation] || (!running && !stopped));
    power.className = 'power-button';
    power.dataset.power = powerState;
    power.title = (power.disabled ? state : runtimeLabels[powerOperation] + ' · ' + state) + ' · ' + startupState;
    powerArea.title = power.title;
    power.append(icon);
    powerArea.append(power);
    if (autoStartEnabled(row)) {
      const indicator = element('span', null, 'startup-indicator');
      indicator.setAttribute('role', 'img');
      indicator.setAttribute('aria-label', startupState);
      powerArea.append(indicator);
      if (row.name === newStamp) {
        const stamp = element('span', '次回から起動', 'startup-stamp');
        stamp.addEventListener('animationend', () => stamp.remove(), { once: true });
        powerArea.append(stamp);
      }
    }
  }
  actions.append(powerArea);
  if (!row.fixedStartup) {
    if (protectedResource) {
      const locked = element('span', '保護中', 'fixed-label');
      locked.title = '稼働中の操作から保護されています。';
      actions.append(locked);
    } else {
      const restart = rowButton(null, 'restart', displayName + ' を再起動',
        () => runRuntime('restart', row.name), disabled || !row.permissions?.restart || !running || row.ready === false);
      restart.className = 'restart-button pencil-button';
      restart.title = runtimeLabels.restart;
      const restartIcon = element('span', null, 'toolbar-icon refresh-icon');
      restartIcon.setAttribute('aria-hidden', 'true');
      restart.append(restartIcon);
      actions.append(restart);
    }
  }
  const focused = detailActions.contains(document.activeElement) ? document.activeElement.dataset.action : null;
  const chat = rowButton(null, 'commands', 'コマンドを開く', () => openCommands(row.name));
  chat.className = 'icon-button pencil-button command-link';
  const chatIcon = element('span', null, 'chat-icon');
  chatIcon.setAttribute('aria-hidden', 'true');
  chat.append(chatIcon);
  detailActions.replaceChildren(actions, chat);
  detailActions.oncontextmenu = event => openStartupMenu(event, row);
  detailActions.onkeydown = event => { if (isContextMenuKey(event)) openStartupMenu(event, row); };
  if (focused) {
    const buttons = [...detailActions.querySelectorAll('button:not(:disabled)')];
    (buttons.find(button => button.dataset.action === focused) || detailTitle).focus({ preventScroll: true });
  }
}

function closeCommands(restoreFocus = true) {
  if (!commandView) return;
  commandView = undefined;
  commandPage.hidden = true;
  resourceBrowser.hidden = false;
  byId('page-controls').hidden = false;
  byId('count').hidden = false;
  if (restoreFocus) (detailActions.querySelector('.command-link') || search).focus({ preventScroll: true });
}

function commandFeedback(message = '', isError = false) {
  const feedback = byId('command-feedback');
  feedback.textContent = message;
  feedback.classList.toggle('error', isError);
}

function selectCommand(view, command, args = '') {
  view.selected = command;
  for (const button of commandList.querySelectorAll('button')) {
    if (button.dataset.command === command.name) button.setAttribute('aria-current', 'true');
    else button.removeAttribute('aria-current');
  }
  const params = Array.isArray(command.help?.params)
    ? command.help.params.filter(param => typeof param?.name === 'string')
    : undefined;
  view.needsArgs = params ? params.some(param => !param.optional) : command.arity > 0;
  commandEntry.hidden = params ? params.length === 0 : command.arity === 0;
  commandArguments.value = args;
  commandArguments.placeholder = params?.map(param => param.name).join(' ') || '引数を入力';
  commandArguments.setAttribute('aria-required', String(view.needsArgs));
  byId('command-prefix').textContent = '/' + command.name;
  const title = byId('command-name');
  title.textContent = '/' + command.name;
  title.title = view.all ? '/' + command.name + ' · ' + command.resource : title.textContent;
  byId('command-description').textContent = command.help?.description || 'コマンドの説明は登録されていません。';
  const parameters = byId('command-parameters');
  parameters.replaceChildren();
  for (const param of params || []) {
    parameters.append(element('dt', param.name + (param.optional ? '（任意）' : '')),
      element('dd', param.help));
  }
  parameters.hidden = !params?.length;
  commandPlay.disabled = view.running || !command.allowed;
  commandArguments.disabled = view.running || !command.allowed;
  commandFeedback(command.allowed ? '' : command.help?.consoleOnly
    ? 'サーバーコンソール専用です。' : '実行権限がありません。');
  commandDetail.hidden = false;
}

function saveCommandView() {
  return {
    all: commandView.all, search: commandSearch.value,
    command: commandView.selected?.name, args: commandArguments.value
  };
}

function renderCommands(view, previous = {}) {
  const term = normalize(commandSearch.value).trim();
  const matches = view.commands.filter(command =>
    normalize(command.name + ' ' + (command.resource || view.name)).includes(term));
  const status = byId('command-list-status');
  status.textContent = matches.length ? '' : view.all
    ? '該当するコマンドがありません。'
    : 'このリソースに直接登録されたコマンドはありません。';
  commandList.replaceChildren();
  for (const command of matches) {
    const entry = element('li');
    const label = '/' + command.name;
    const button = rowButton(label, 'select-command', label, () => selectCommand(view, command));
    button.dataset.command = command.name;
    if (view.all && command.resource) {
      button.append(element('span', command.resource, 'command-owner'));
      button.title = label + ' · ' + command.resource;
    }
    entry.append(button);
    commandList.append(entry);
  }
  const saved = matches.find(command => command.name === previous.command);
  if (matches.length) selectCommand(view, saved || matches[0], saved ? previous.args : '');
  else {
    view.selected = undefined;
    commandDetail.hidden = true;
  }
}

async function openCommands(name, previous) {
  const view = { name, all: previous?.all === true, selected: undefined, running: false };
  commandView = view;
  commandPage.hidden = false;
  resourceBrowser.hidden = true;
  byId('page-controls').hidden = true;
  byId('count').hidden = true;
  commandDetail.hidden = true;
  commandResource.textContent = view.all ? '全コマンド' : resourceLabel(name) + ' のコマンド';
  commandResource.title = commandResource.textContent;
  commandScope.textContent = view.all ? 'このリソース' : '全コマンド';
  commandSearch.hidden = !view.all;
  commandSearch.value = previous?.search || '';
  if (!previous) commandResource.focus({ preventScroll: true });
  commandList.replaceChildren();
  const status = byId('command-list-status');
  status.textContent = 'コマンドを読み込んでいます…';
  try {
    const data = await request('commands', { name, all: view.all }, session);
    if (view !== commandView) return;
    view.commands = Object.values(data || {}).filter(entry => typeof entry?.name === 'string'
      && !resourceView.get(entry.resource)?.hidden).sort((a, b) => collator.compare(a.name, b.name));
    renderCommands(view, previous);
  } catch (error) {
    if (view === commandView) status.textContent = error.message;
  }
}

byId('command-back').onclick = () => closeCommands();
commandScope.onclick = () => {
  if (!commandView) return;
  openCommands(commandView.name, { all: !commandView.all });
  if (commandView.all) commandSearch.focus({ preventScroll: true });
};
commandSearch.oninput = () => {
  if (commandView?.commands) renderCommands(commandView, saveCommandView());
};
byId('command-form').onsubmit = async event => {
  event.preventDefault();
  const view = commandView;
  const selected = view?.selected;
  if (!selected?.allowed || view.running) return;
  const args = commandEntry.hidden ? '' : commandArguments.value.trim();
  if (view.needsArgs && !args) {
    commandFeedback('引数を入力してください。', true);
    commandArguments.focus();
    return;
  }
  view.running = commandPlay.disabled = commandArguments.disabled = true;
  commandFeedback('送信中…');
  try {
    await request('commandRun', {
      name: selected.resource || view.name, command: selected.name, scope: selected.scope, arguments: args
    }, session);
    if (view === commandView && selected === view.selected) commandFeedback('コマンドを送信しました。');
  } catch (error) {
    if (view === commandView && selected === view.selected) commandFeedback(error.message, true);
  } finally {
    view.running = false;
    if (view === commandView) commandPlay.disabled = commandArguments.disabled = !view.selected?.allowed;
  }
};

function defaultResourceLabel(name) {
  return name.replace(/_+/g, ' ').trim().replace(/(^| )(\p{L})/gu, (_, prefix, initial) =>
    prefix + initial.toUpperCase()) || name;
}

function resourceLabel(name) {
  return resourceView.get(name)?.label || defaultResourceLabel(name);
}

function readResourceView() {
  try {
    const entries = JSON.parse(localStorage.getItem(resourceViewKey) || '[]');
    return new Map(entries.filter(entry => Array.isArray(entry) && typeof entry[0] === 'string'
      && entry[1] && typeof entry[1] === 'object').map(([name, view]) => [name, {
      label: typeof view.label === 'string' ? view.label.trim().slice(0, 64) : '',
      hidden: view.hidden === true
    }]));
  } catch {
    return new Map();
  }
}

function saveResourceView(name, patch) {
  const next = new Map(resourceView);
  const value = { ...next.get(name), ...patch };
  if (value.label || value.hidden) next.set(name, value);
  else next.delete(name);
  try {
    localStorage.setItem(resourceViewKey, JSON.stringify([...next]));
    resourceView = next;
    return true;
  } catch {
    statusText('リソースの表示設定を保存できませんでした。', true);
    return false;
  }
}

function editResourceName(name) {
  editingResource = name;
  resourceNameInput.value = resourceLabel(name);
  resourceNameDialog.showModal();
  resourceNameInput.select();
}

byId('resource-name-cancel').onclick = () => resourceNameDialog.close();
byId('resource-name-reset').onclick = () => {
  resourceNameInput.value = defaultResourceLabel(editingResource);
  resourceNameInput.focus();
};
byId('resource-name-form').onsubmit = event => {
  event.preventDefault();
  const label = resourceNameInput.value.trim();
  if (saveResourceView(editingResource, { label: label === defaultResourceLabel(editingResource) ? '' : label })) {
    statusText('リソースの表示名を保存しました。');
    render();
  }
  resourceNameDialog.close();
};

function renderHiddenResources() {
  const hidden = [...resourceView].filter(([, view]) => view.hidden)
    .map(([name]) => name).sort((a, b) => collator.compare(resourceLabel(a), resourceLabel(b)));
  byId('hidden-empty').hidden = hidden.length > 0;
  byId('hidden-list').replaceChildren(...hidden.map(name => {
    const row = element('li');
    const info = element('div', null, 'hidden-resource-name');
    info.append(element('strong', resourceLabel(name)));
    if (resourceView.get(name).label) info.append(element('small', name, 'original-name'));
    const restore = rowButton('再表示', 'restore-resource', resourceLabel(name) + ' を再表示', () => {
      if (!saveResourceView(name, { hidden: false })) {
        byId('hidden-status').textContent = 'リソースの表示設定を保存できませんでした。';
        return;
      }
      byId('hidden-status').textContent = resourceLabel(name) + ' を再表示しました。';
      renderHiddenResources();
      render();
      (byId('hidden-list').querySelector('button') || byId('hidden-close')).focus();
    });
    row.append(info, restore);
    return row;
  }));
}

byId('hidden-resources').onclick = () => {
  byId('hidden-status').textContent = '';
  renderHiddenResources();
  hiddenDialog.showModal();
};

function normalize(value) {
  return value.normalize('NFKC').toLowerCase();
}

function folderPath(value) {
  return (value || '').replace(/\\/g, '/').split('/').filter(Boolean).join('/');
}

function parentFolder(path) {
  return path.slice(0, Math.max(0, path.lastIndexOf('/')));
}

function readFolderLabels() {
  try {
    const entries = JSON.parse(localStorage.getItem(folderLabelsKey) || '[]');
    return new Map(entries.filter(entry =>
      Array.isArray(entry) && typeof entry[0] === 'string' && typeof entry[1] === 'string' && entry[1]));
  } catch {
    return new Map();
  }
}

function defaultFolderLabel(path) {
  const name = path.slice(path.lastIndexOf('/') + 1);
  return name ? name.replace(/[\[\]]/g, '') || 'フォルダ' : 'resources';
}

function folderLabel(path) {
  return folderLabels.get(path) || defaultFolderLabel(path);
}

function displayFolderPath(path) {
  return path.split('/').map((_, index, segments) => folderLabel(segments.slice(0, index + 1).join('/'))).join('/');
}

function openFolderMenu(event, path) {
  showContextMenu(event, event.currentTarget, 'フォルダの操作', '表示名を編集', () => {
    editingFolder = path;
    folderNameInput.value = folderLabel(path);
    folderNameDialog.showModal();
    folderNameInput.select();
  });
}

byId('folder-name-cancel').onclick = () => folderNameDialog.close();
byId('folder-name-reset').onclick = () => {
  folderNameInput.value = defaultFolderLabel(editingFolder);
  folderNameInput.focus();
};
byId('folder-name-form').onsubmit = event => {
  event.preventDefault();
  const label = folderNameInput.value.replace(/[\[\]]/g, '').trim();
  if (label && label !== defaultFolderLabel(editingFolder)) folderLabels.set(editingFolder, label);
  else folderLabels.delete(editingFolder);
  try {
    localStorage.setItem(folderLabelsKey, JSON.stringify([...folderLabels]));
    statusText('フォルダの表示名を更新しました。');
  } catch {
    statusText('表示名を保存できませんでした。この画面では変更が反映されます。', true);
  }
  folderNameDialog.close();
  render();
};

function indexFolders(rows) {
  const index = new Map([['', { name: 'resources', children: new Set() }]]);
  for (const row of rows) {
    let parent = '';
    for (const name of folderPath(row.folder).split('/').filter(Boolean)) {
      const path = parent ? parent + '/' + name : name;
      if (!index.has(path)) {
        index.set(path, { name, children: new Set() });
        index.get(parent).children.add(path);
      }
      parent = path;
    }
  }
  return index;
}

function openFolder(path) {
  if (path !== null && !folders.has(path)) return;
  if (path !== folderHistory[folderIndex]) {
    folderHistory.splice(folderIndex + 1, folderHistory.length, path);
    folderIndex++;
  }
  renderFolderLocation();
}

function renderFolderLocation() {
  closeCommands(false);
  const path = folderHistory[folderIndex];
  if (path) {
    for (let parent = parentFolder(path); parent; parent = parentFolder(parent)) expandedFolders.add(parent);
  }
  savedPosition = undefined;
  search.value = '';
  listScroll.scrollTop = 0;
  render();
}

function orderedChildren(path) {
  return [...folders.get(path).children].sort((a, b) =>
    collator.compare(folders.get(a).name, folders.get(b).name));
}

function folderButton(label, path, className) {
  const button = element('button', label, className);
  button.type = 'button';
  button.onclick = () => openFolder(path);
  return button;
}

function folderTab(path, className) {
  const button = folderButton(folderLabel(path), path, className);
  button.oncontextmenu = event => openFolderMenu(event, path);
  button.onkeydown = event => { if (isContextMenuKey(event)) openFolderMenu(event, path); };
  return button;
}

function treeEntry(path, current) {
  const node = folders.get(path);
  const item = element('li');
  const line = element('div', null, 'tree-line');
  const button = folderTab(path, 'tree-folder folder-icon');
  button.dataset.treeKey = 'folder:' + path;
  if (path === current) button.setAttribute('aria-current', 'location');
  button.title = displayFolderPath(path);
  if (node.children.size) {
    const expanded = expandedFolders.has(path);
    const toggle = element('button', expanded ? '▾' : '▸', 'tree-toggle');
    toggle.type = 'button';
    toggle.dataset.treeKey = 'toggle:' + path;
    toggle.setAttribute('aria-label', folderLabel(path) + (expanded ? ' を折りたたむ' : ' を展開'));
    toggle.setAttribute('aria-expanded', String(expanded));
    toggle.onclick = () => {
      if (expanded) expandedFolders.delete(path);
      else expandedFolders.add(path);
      renderFolders(current);
    };
    line.append(toggle);
    if (expanded) {
      const children = element('ul');
      for (const child of orderedChildren(path)) children.append(treeEntry(child, current));
      item.append(children);
    }
  } else {
    line.append(element('span', null, 'tree-toggle-space'));
  }
  line.append(button);
  item.prepend(line);
  return item;
}

function renderFolders(current) {
  const focused = folderTree.contains(document.activeElement) ? document.activeElement.dataset.treeKey : null;
  const flat = folderButton('全リソース', null, 'tree-root');
  flat.dataset.treeKey = 'all';
  if (current === null) flat.setAttribute('aria-current', 'location');
  const root = folderTab('', 'tree-root folder-icon');
  root.dataset.treeKey = 'root';
  if (current === '') root.setAttribute('aria-current', 'location');
  const children = element('ul');
  for (const child of orderedChildren('')) children.append(treeEntry(child, current));
  folderTree.replaceChildren(flat, root, children);
  if (focused) [...folderTree.querySelectorAll('button')].find(button => button.dataset.treeKey === focused)?.focus();
}

function renderLocation(current, searching) {
  const segments = current ? current.split('/') : [];
  const links = [];
  if (current === null || searching) {
    const label = element('span', searching ? '全リソースの検索結果' : '全リソース', 'current-location');
    label.setAttribute('aria-current', 'location');
    links.push(label);
  } else {
    const parts = ['', ...segments.map((_, index) => segments.slice(0, index + 1).join('/'))];
    for (const path of parts) {
      const label = folderLabel(path);
      if (path === current) {
        const item = element('span', label, 'current-location');
        item.setAttribute('aria-current', 'location');
        links.push(item);
      } else {
        links.push(folderButton(label, path), element('span', '›', 'path-separator'));
      }
    }
  }
  const locationFocused = breadcrumbs.contains(document.activeElement);
  breadcrumbs.replaceChildren(...links);
  breadcrumbs.scrollLeft = breadcrumbs.scrollWidth;
  if (locationFocused) {
    const label = breadcrumbs.querySelector('[aria-current]');
    label.tabIndex = -1;
    label.focus({ preventScroll: true });
  }
  byId('back').disabled = folderIndex === 0;
  byId('forward').disabled = folderIndex >= folderHistory.length - 1;
  byId('up').disabled = !current;
}

function renderFolderRow(path) {
  const tr = element('tr');
  const cell = element('td');
  cell.colSpan = 2;
  const name = folderLabel(path);
  const button = folderTab(path, 'open-folder folder-icon');
  button.setAttribute('aria-label', name + ' を開く');
  cell.append(button);
  tr.append(cell);
  return tr;
}

function compareResources(a, b) {
  return collator.compare(resourceLabel(a.name), resourceLabel(b.name)) || collator.compare(a.name, b.name);
}

function render() {
  closeContextMenu(true);
  const rows = (listing?.resources || []).filter(row => !resourceView.get(row.name)?.hidden);
  const terms = normalize(search.value).trim().split(/\s+/).filter(Boolean);
  const searching = terms.length > 0;
  folders = indexFolders(rows);
  let current = folderHistory[folderIndex];
  while (listing && current && !folders.has(current)) current = parentFolder(current);
  folderHistory[folderIndex] = current;
  const flat = searching || current === null;
  const inFolder = flat ? rows : rows.filter(row => folderPath(row.folder) === current);
  const children = !listing || flat ? [] : orderedChildren(current);
  const matches = inFolder.filter(row => {
    if (!searching) return true;
    const text = normalize([row.name, resourceLabel(row.name), row.folder, displayFolderPath(folderPath(row.folder)),
      row.description].filter(Boolean).join(' '));
    return terms.every(term => text.includes(term));
  }).sort(compareResources);

  const focused = document.activeElement;
  const folderFocused = folderRows.contains(focused);
  const focusedRow = resourceRows.contains(focused) ? focused.closest('tr') : null;
  const output = document.createDocumentFragment();
  let replacement;
  for (const row of matches) {
    const tr = renderRow(row, flat);
    if (focusedRow?.dataset.resource === row.name) {
      const controls = [...tr.querySelectorAll('button:not(:disabled)')];
      replacement = controls.find(control => control.dataset.action === focused.dataset.action) || controls[0];
    }
    output.append(tr);
  }
  renderFolders(current);
  renderLocation(current, searching);
  folderRows.replaceChildren(...children.map(renderFolderRow));
  resourceRows.replaceChildren(output);
  const selected = rows.find(row => row.name === detailName);
  if (selected) {
    renderDetailName(selected.name);
    renderDetailActions(selected);
    if (detailData?.map && detailData.map.running !== (selected.state === 'started')) {
      detailData.map.running = selected.state === 'started';
      renderMapPoints(detailData.map);
    }
  }
  else if (detailName) clearDetail();
  if (commandView && !rows.some(row => row.name === commandView.name)) closeCommands(false);
  markResourceSelection();
  newStamp = null;
  if (focusedRow) (replacement || search).focus({ preventScroll: true });
  if (folderFocused) (folderRows.querySelector('button') || resourceRows.querySelector('button:not(:disabled)') ||
    listScroll).focus({ preventScroll: true });

  const empty = byId('empty');
  empty.hidden = !listing || matches.length > 0 || children.length > 0;
  empty.textContent = searching
    ? '条件に一致するリソースがありません。' : '表示できるリソースがありません。';
  const resourceCount = matches.length + ' / ' + inFolder.length + ' 件';
  byId('count').textContent = listing ? (children.length ? children.length + ' フォルダ ・ ' : '') + resourceCount : '';
  const error = byId('boot-error');
  error.textContent = listing?.startupError || '';
  error.hidden = !error.textContent;
  byId('startup-notice').hidden = !startupRefreshRequired;
  byId('refresh').classList.toggle('needs-update', startupRefreshRequired);

  if (!listing) return;
  const position = savedPosition;
  savedPosition = undefined;
  if (position) {
    listScroll.scrollTop = position.listTop;
    directories.scrollTop = position.foldersTop;
  }
  if (!selected) {
    const previous = rows.find(row => row.name === position?.selectedName);
    const first = previous || matches[0] || [...rows].sort(compareResources)[0];
    if (first) openDetail(first.name, false, previous ? position.detailTop : 0);
    else detailPlaceholder.hidden = false;
    if (previous && position.commandPage) openCommands(previous.name, position.commandPage);
  }
}

async function readListing(refresh = false) {
  if (busy || manager.hidden) return;
  const current = session;
  const selected = detailName;
  let updated = false;
  await perform(async current => {
    const result = await request(refresh && listing?.canRefresh ? 'refresh' : 'list', {}, current);
    if (current === session) {
      startupRevision = result.startupRevision;
      startupRefreshRequired = false;
      updated = true;
    }
    return result;
  }, { message: refresh ? '一覧を更新しました。' : '' });
  if (refresh && updated && session === current && !manager.hidden && selected && detailName === selected) {
    openDetail(selected, false, detailBody.scrollTop);
  }
}

function resetView() {
  if (manager.hidden) return;
  if (listing) {
    savedPosition = {
      listTop: listScroll.scrollTop,
      foldersTop: directories.scrollTop,
      selectedName: detailName,
      detailTop: detailBody.scrollTop,
      commandPage: commandView ? saveCommandView() : undefined
    };
  }
  session++;
  busy = false;
  if (confirmation.open) confirmation.close('cancel');
  if (shortcutDialog.open) shortcutDialog.close('cancel');
  if (folderNameDialog.open) folderNameDialog.close();
  if (resourceNameDialog.open) resourceNameDialog.close();
  if (hiddenDialog.open) hiddenDialog.close();
  closeContextMenu();
  closeCommands(false);
  clearDetail();
  manager.hidden = true;
}

byId('refresh').onclick = () => {
  if (commandView) openCommands(commandView.name, saveCommandView());
  else readListing(true);
};
byId('back').onclick = () => { folderIndex--; renderFolderLocation(); };
byId('forward').onclick = () => { folderIndex++; renderFolderLocation(); };
byId('up').onclick = () => openFolder(parentFolder(folderHistory[folderIndex]));
byId('close').onclick = async () => {
  const current = session;
  try {
    await nui('close');
    if (current === session) resetView();
  } catch (error) {
    if (current === session) statusText(error.message, true);
  }
};
search.oninput = () => {
  savedPosition = undefined;
  listScroll.scrollTop = 0;
  render();
};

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
    : '押している間は表紙を表示し、離すと開きます。もう一度押すと閉じます。';
}


byId('shortcut-button').onclick = () => {
  if (busy || savingShortcut) return;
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
let closingModifier;

function shortcutHasOtherModifier(event) {
  return event.metaKey ||
    (event.ctrlKey && !event.code.startsWith('Control')) ||
    (event.altKey && !event.code.startsWith('Alt')) ||
    (event.shiftKey && !event.code.startsWith('Shift'));
}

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
  if (!key || shortcutHasOtherModifier(event) || capturedModifier) {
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

function shortcutCanClose() {
  return !manager.hidden && shortcut?.key && !document.querySelector('dialog[open]');
}

document.addEventListener('keydown', event => {
  if (closingModifier && closingModifier !== event.code) closingModifier = null;
  if (!shortcutCanClose() || event.defaultPrevented || event.repeat || event.isComposing || shortcutHasOtherModifier(event)) return;
  const modifier = shortcutModifierCodes[event.code];
  if (shortcut.keys?.[modifier || event.keyCode] !== shortcut.key) return;
  if (modifier) {
    closingModifier = event.code;
    return;
  }
  const editing = event.target.closest?.('input, textarea, [contenteditable="true"]');
  if (editing && !/^F\d+$/.test(event.key)) return;
  event.preventDefault();
  byId('close').click();
});

document.addEventListener('keyup', event => {
  if (event.code !== closingModifier) return;
  closingModifier = null;
  if (!shortcutCanClose() || event.defaultPrevented || shortcutHasOtherModifier(event)) return;
  event.preventDefault();
  byId('close').click();
});
document.addEventListener('pointerdown', () => { closingModifier = null; });
window.addEventListener('blur', () => { closingModifier = null; });

document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && !manager.hidden && !document.querySelector('dialog[open]')) {
    event.preventDefault();
    if (!contextMenu.hidden) closeContextMenu(true);
    else if (commandView) closeCommands();
    else byId('close').click();
  }
});

window.addEventListener('message', event => {
  if (event.data?.type === 'shortcutPreview') {
    shortcutPreview.hidden = !event.data.visible || !manager.hidden;
    return;
  }
  if (event.data?.type === 'close') {
    shortcutPreview.hidden = true;
    closingModifier = null;
    resetView();
    return;
  }
  if (event.data?.type !== 'open' || !manager.hidden) return;
  shortcutPreview.hidden = true;
  session++;
  shortcut = event.data.shortcut;
  listing = recentResource = undefined;
  startupRevision = undefined;
  startupRefreshRequired = false;
  manager.hidden = false;
  render();
  (event.data.viaShortcut ? manager : search).focus({ preventScroll: true });
  readListing();
});
