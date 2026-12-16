(() => {
  const send = window.pokitInventoryFetch;
  const resource = window.GetParentResourceName?.();
  if (!send || !resource) return;

  async function request(action, data) {
    const response = await send(`https://${resource}/${action}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify(data),
    });
    return response.ok ? response.json() : false;
  }

  function element(tag, text) {
    const node = document.createElement(tag);
    if (text) node.textContent = text;
    return node;
  }

  const dialog = element('dialog');
  dialog.className = 'pokit-grid-settings';
  const title = element('h2');
  title.id = 'pokit-grid-settings-title';
  dialog.setAttribute('aria-labelledby', title.id);
  const form = element('form');
  const grid = element('div');
  grid.className = 'pokit-grid-settings-cells';
  const cells = Array.from({ length: 9 }, (_, index) => {
    const button = element('button');
    button.type = 'button';
    button.setAttribute('aria-label', `${Math.floor(index / 3) + 1}行 ${index % 3 + 1}列`);
    button.addEventListener('click', () => button.setAttribute('aria-pressed', String(!occupied(button))));
    return button;
  });
  grid.append(...cells);

  const limitLabel = element('label', '最大スタック数');
  const limit = element('input');
  limit.type = 'number';
  limit.min = '1';
  limit.step = '1';
  limit.required = true;
  limitLabel.append(limit);
  const unlimitedLabel = element('label');
  const unlimited = element('input');
  unlimited.type = 'checkbox';
  unlimitedLabel.append(unlimited, '上限なし');
  const status = element('p');
  status.setAttribute('role', 'status');
  const footer = element('footer');
  const close = element('button', '閉じる');
  close.type = 'button';
  close.addEventListener('click', () => dialog.close());
  const save = element('button', '保存');
  save.type = 'submit';
  footer.append(close, save);
  form.append(title, grid, limitLabel, unlimitedLabel, status, footer);
  dialog.append(form);
  document.body.append(dialog);

  let current;
  let opening = false;
  let saving = false;
  let session = 0;
  const occupied = cell => cell.getAttribute('aria-pressed') === 'true';
  unlimited.addEventListener('change', () => { limit.disabled = unlimited.checked; });

  window.pokitOpenGridItemSettings = async item => {
    if (opening || saving || dialog.open) return;
    opening = true;
    const requestSession = session;
    try {
      const settings = await request('pockitGridItemSettings', { name: item.name });
      if (requestSession !== session || !settings || !Array.isArray(settings.shape)) return;
      current = { name: item.name, revision: settings.revision };
      title.textContent = `${item.label}の設定`;
      status.textContent = '';
      cells.forEach((cell, index) => cell.setAttribute('aria-pressed',
        String(settings.shape[Math.floor(index / 3)]?.[index % 3] === '#')));
      unlimited.checked = settings.maxStack === 'unlimited';
      unlimited.disabled = !settings.stackable;
      limit.disabled = unlimited.checked || !settings.stackable;
      limit.value = unlimited.checked ? '' : String(settings.maxStack);
      save.disabled = false;
      dialog.showModal();
    } finally {
      opening = false;
    }
  };

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (saving || !current) return;
    const uses = cells.flatMap((cell, index) => occupied(cell) ? [{ x: index % 3, y: Math.floor(index / 3) }] : []);
    const maxStack = unlimited.checked ? 'unlimited' : limit.valueAsNumber;
    if (!uses.length || maxStack !== 'unlimited' && (!Number.isSafeInteger(maxStack) || maxStack < 1)) {
      status.textContent = '形と最大スタック数を指定してください';
      return;
    }
    const left = Math.min(...uses.map(cell => cell.x));
    const right = Math.max(...uses.map(cell => cell.x));
    const top = Math.min(...uses.map(cell => cell.y));
    const bottom = Math.max(...uses.map(cell => cell.y));
    const shape = [];
    for (let y = top; y <= bottom; y++) {
      let row = '';
      for (let x = left; x <= right; x++) row += occupied(cells[y * 3 + x]) ? '#' : '.';
      shape.push(row);
    }

    saving = true;
    save.disabled = true;
    try {
      const result = await request('pockitGridSaveItemSettings', { ...current, shape, maxStack });
      if (result?.ok) dialog.close();
      else if (result?.stale) status.textContent = '設定が更新されました。閉じて開き直してください';
      else if (result?.invalid) status.textContent = '塗ったマスを上下左右でつなげてください';
      else status.textContent = '設定を保存できませんでした';
    } catch {
      status.textContent = '設定を保存できませんでした';
    } finally {
      saving = false;
      save.disabled = false;
    }
  });

  window.addEventListener('keydown', event => {
    if (!dialog.open || event.key !== 'Escape') return;
    event.preventDefault();
    event.stopImmediatePropagation();
    if (!saving) dialog.close();
  }, true);
  window.addEventListener('message', ({ data }) => {
    if (data?.action !== 'closeInventory' && data?.action !== 'init' &&
        !(data?.action === 'setInventoryVisible' && data.data === false)) return;
    session++;
    dialog.close();
  });
})();
