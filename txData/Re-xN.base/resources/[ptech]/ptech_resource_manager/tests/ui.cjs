const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const R = require('../web/graph.js');

async function test(browser) {
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  page.setDefaultTimeout(3200);
  const errors = [];
  page.on('pageerror', error => { console.error(error); errors.push(error.message); });
  await page.addInitScript(() => {
    const data = { resources: [], canOperate: true, canConfigure: true };
    const add = (name, dependencies, folder, state = 'started') => data.resources.push({
      name, dependencies, folder, state, ready: state === 'started', version: '1.2.3', author: 'P-Tech'
    });
    add('ox_lib', [], '[ox]');
    add('ptech_demo_core', ['ox_lib'], '[ptech]/[demo]');
    add('ptech_demo_grid', ['ptech_demo_core'], '[ptech]/[demo]');
    add('ptech_demo_window', ['ptech_demo_core'], '[ptech]/[demo]', 'stopped');
    add('ptech_demo_extra', ['ptech_demo_grid'], '[ptech]/[addon]');
    add('monitor', [], '[other]');
    add('unresolved', ['absent'], '[other]', 'stopped');
<<<<<<< HEAD
    add('ptech_pokit_storage_equipment', [], '[ptech]/[pokit]/[storage]');
    add('ptech_pokit_storage_grid', [], '[ptech]/[pokit]/[storage]');
    add('ptech_pokit_storage_window', [], '[ptech]\\[pokit]\\[storage]');
    const previous = 'ptech_resource_manager:shelves:v1:view';
    if (!localStorage.getItem(previous)) localStorage.setItem(previous, JSON.stringify({
      shelf: '[ptech]/[pokit]/[storage]', displayMode: 'shelf', pickingShelf: true,
      camera: { x: 0, y: 0, z: 1 }
    }));
    window.GetParentResourceName = () => 'ptech_resource_manager';
    window.calls = [];
    let shortcutKey = '';
    window.shortcutState = () => ({
      key: shortcutKey, keys: { 9: 'TAB', 32: 'SPACE', 65: 'A', 120: 'F9', 121: 'F10', 164: '左Alt', 186: 'OEM 1' },
      available: true
    });
    window.fetch = async (url, req) => {
      if (url.endsWith('/saveShortcut')) {
        shortcutKey = JSON.parse(req.body).key;
        return { json: async () => ({ ok: true, key: shortcutKey }) };
      }
=======
    window.GetParentResourceName = () => 'ptech_resource_manager';
    window.calls = [];
    window.fetch = async (url, req) => {
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
      const { action, payload } = JSON.parse(req.body);
      window.calls.push({ action, payload });
      let result = data;
      if (action === 'runtime' && payload.operation !== 'start' && !payload.token) {
        result = { confirm: { stop: ['ptech_demo_extra', 'ptech_demo_grid', 'ptech_demo_core'], start: [] }, token: 42 };
      }
      if (action === 'setting' && payload.operation === 'enable') data.resources[1].autoStart = true;
      if (action === 'details') result = { files: { client_script: ['client.lua'] }, history: [] };
      return { json: async () => ({ ok: true, data: result }) };
    };
  });
  const open = async () => {
    await page.goto(pathToFileURL(path.resolve(__dirname, '../web/index.html')).href);
    assert.equal(await page.locator('main').isVisible(), false);
    assert.equal(await page.evaluate(() => getComputedStyle(document.body).backgroundColor), 'rgba(0, 0, 0, 0)');
<<<<<<< HEAD
    await page.evaluate(() => window.postMessage({ type: 'open', shortcut: window.shortcutState() }, '*'));
  };
  await open();
  await page.waitForSelector('#resource-rows [role="row"]');
  assert.equal(await page.locator('#resource-rows [role="row"]').count(), 3);
  assert.equal(await page.locator('#list-title').textContent(), '[ptech]/[pokit]/[storage]');
  assert.equal(await page.locator('#display-mode').isVisible(), false);
  assert.equal(await page.locator('#shelf-picker').isVisible(), false);
  assert.equal(await page.locator('#canvas').isVisible(), false);
  if (process.env.RM_LIST_SHOT) await page.screenshot({ path: process.env.RM_LIST_SHOT });
  await page.locator('#list-folders').getByRole('button', { name: '[ptech]/[demo]', exact: true }).click();
  assert.equal(await page.locator('#resource-rows [role="row"]').count(), 3);
  const row = page.locator('[data-resource="ptech_demo_core"]');
  await row.getByRole('button', { name: 'ptech_demo_core' }).click();
  assert.equal(await page.locator('#detail h2').textContent(), 'ptech_demo_core');
  await row.getByRole('switch').click();
  await page.waitForSelector('#confirm[open]');
  assert.match(await page.innerText('#confirm-message'), /demo_extra/);
  await page.click('#confirm button[value=cancel]');
  await page.waitForFunction(() => !busy);
  await page.click('header #close');
  await page.evaluate(() => window.postMessage({ type: 'open', shortcut: window.shortcutState() }, '*'));
  await page.waitForSelector('#resource-rows [role="row"]');
  assert.equal(await page.locator('#list-title').textContent(), '[ptech]/[demo]');
  assert.equal(await page.locator('#detail h2').textContent(), 'ptech_demo_core');
  await page.getByRole('button', { name: 'すべてのリソース', exact: true }).click();
  await page.waitForSelector('#resource-rows [role="row"]');

  const gear = page.getByRole('button', { name: 'クイックアクセスキーの設定', exact: true });
  const keyDialog = page.getByRole('dialog', { name: 'クイックアクセスキー', exact: true });
  const capture = keyDialog.getByRole('button', { name: 'キーを入力', exact: true });
  await gear.click();
  await capture.click();
  await page.keyboard.press('F8');
  assert(await keyDialog.getByRole('alert').isVisible());
  await page.keyboard.press('Escape');
  assert(await keyDialog.isVisible());
  assert.equal(await capture.getAttribute('aria-pressed'), 'false');
  await capture.click();
  await page.keyboard.press('Tab');
  assert.equal(await capture.textContent(), 'TAB');
  await capture.click();
  await page.keyboard.press('Space');
  assert.equal(await capture.textContent(), 'SPACE');
  await capture.click();
  await page.keyboard.press('Semicolon');
  assert.equal(await capture.textContent(), 'OEM 1');
  await capture.click();
  await page.keyboard.down('AltLeft');
  assert.equal(await capture.getAttribute('aria-pressed'), 'true');
  await page.keyboard.press('KeyA');
  await page.keyboard.up('AltLeft');
  assert(await keyDialog.getByRole('alert').isVisible());
  assert.equal(await capture.getAttribute('aria-pressed'), 'true');
  await page.keyboard.press('AltLeft');
  assert.equal(await capture.textContent(), '左Alt');
  assert.equal(await page.evaluate(() => window.shortcutState().key), '');
  await keyDialog.getByRole('button', { name: '保存', exact: true }).click();
  await keyDialog.waitFor({ state: 'hidden' });
  assert.equal(await page.evaluate(() => window.shortcutState().key), '左Alt');
  await gear.click();
  assert.equal(await capture.textContent(), '左Alt');
  await keyDialog.getByRole('button', { name: '解除', exact: true }).click();
  await keyDialog.getByRole('button', { name: '保存', exact: true }).click();
  await keyDialog.waitFor({ state: 'hidden' });
  assert.equal(await page.evaluate(() => window.shortcutState().key), '');
  const list = page.locator('#resource-rows [role="row"]');
  assert.equal(await list.count(), 10);
  await page.getByRole('button', { name: '[ptech]/[pokit]', exact: true }).click();
  assert.equal(await list.count(), 3);
  for (const name of ['equipment', 'grid', 'window']) {
    assert(await page.getByRole('button', { name: 'ptech_pokit_storage_' + name, exact: true }).isVisible());
  }
  await page.getByRole('button', { name: '[ptech]/[demo]', exact: true }).click();
  await page.fill('#search', 'demo_grid');
  assert.equal(await list.count(), 1);
  await page.click('#filterButton');
  await page.selectOption('[name=state]', 'stopped');
  assert.equal(await list.count(), 0);
  assert.match(await page.innerText('#list-empty-message'), /絞り込み/);
  await page.getByRole('button', { name: '絞り込みを解除', exact: true }).click();
  assert.equal(await list.count(), 3);

  const grid = page.locator('#resource-rows').getByRole('button', { name: 'ptech_demo_grid', exact: true });
  await grid.click();
  await page.getByRole('button', { name: 'ファイル・操作履歴を見る', exact: true }).click();
  await page.getByText('client.lua').waitFor();
  await page.getByRole('button', { name: '関連リソース', exact: true }).click();
  assert.equal(await page.locator('[data-resource="ox_lib"]').count(), 1);
  await page.getByRole('button', { name: 'フォルダに戻る', exact: true }).click();
  assert.equal(await list.count(), 3);
  await page.locator('[data-resource="ptech_demo_core"]').getByRole('switch').click();
  await page.waitForSelector('#confirm[open]');
  await page.click('#confirm button[value=confirm]');
  await page.waitForFunction(() => calls.some(c => c.payload?.token === 42));
  await page.waitForFunction(() => !busy);

  await page.setViewportSize({ width: 1024, height: 640 });
  await page.locator('[data-resource="ptech_demo_core"] .resource-name').click();
  assert(await page.locator('#detail').isVisible());
  assert(await page.locator('#list-panel').evaluate(el => el.clientWidth > 400 && el.clientHeight > 150));
  assert(await grid.evaluate(el => {
    const box = el.getBoundingClientRect();
    return document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2) === el;
  }));
  assert(await page.locator('main').evaluate(el => el.scrollWidth === el.clientWidth));
  await page.keyboard.press('Escape');
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('main').isVisible(), false);
  assert.deepEqual(errors, []);
  console.log('PASS: real Storage folder, prior shelf restore, resource list, filters, dependencies, controls and key capture');
=======
    await page.evaluate(() => window.postMessage({ type: 'open' }, '*'));
    await page.waitForSelector('.card');
  };
  await open();
  const card = name => page.locator('[data-key="' + name + '"]');
  const core = card('ptech_demo_core');
  const grid = card('ptech_demo_grid');
  const count = () => page.locator('.card').count();
  assert.equal(await count(), 7);
  assert.equal(await page.locator('#edges path').count(), 4);
  if (process.env.RM_SHOT) await page.screenshot({path: process.env.RM_SHOT});
  await core.locator('.title').click();
  assert(await page.locator('#detail').isVisible());
  await page.getByText('ファイル・操作履歴を見る').click();
  await page.getByText('client.lua').waitFor();
  await page.click('#focus');
  assert.equal(await count(), 5);
  await page.click('#all');
  await page.click('#detail button[aria-label="閉じる"]');
  await page.fill('#search', 'demo_grid');
  assert.equal(await count(), 3);
  await page.selectOption('#mode', 'fade');
  assert.equal(await page.locator('.fade.card').count(), 6);
  await page.selectOption('#mode', 'only');
  assert.equal(await count(), 1);
  await page.click('#filterButton');
  await page.selectOption('[name=state]', 'stopped');
  assert.equal(await count(), 0);
  await page.click('#reset');
  await page.click('#filterButton');
  await page.fill('#search', 'demo_core');
  await core.locator('.toggle').click();
  await page.waitForSelector('#confirm[open]');
  assert.match(await page.innerText('#confirm-message'), /demo_extra/);
  await page.click('#confirm button[value=cancel]');
  assert.equal(await page.evaluate(() => calls.filter(c => c.payload?.token).length), 0);
  await core.locator('.toggle').click();
  await page.click('#confirm button[value=confirm]');
  await page.waitForFunction(() => calls.some(c => c.payload?.token === 42));
  await core.locator('.gear').click();
  await page.locator('#quick .row').first().getByText('ON').click();
  await core.locator('[title="次回起動 ON"]').waitFor();
  await page.fill('#search', '');
  const box = await core.locator('.title').boundingBox();
  const pos = await core.evaluate(el => el.style.transform);
  await page.mouse.move(box.x+10,box.y+10);
  await page.mouse.down();
  await page.mouse.move(box.x+65,box.y+45,{steps:4});
  await page.mouse.up();
  const moved = await core.evaluate(el => el.style.transform);
  assert.notEqual(moved, pos);
  await open();
  assert.equal(await core.evaluate(el => el.style.transform), moved);
  await page.click('#arrange');
  await page.click('#confirm button[value=confirm]');
  await page.waitForFunction(p => document.querySelector('[data-key=ptech_demo_core]').style.transform === p, pos);
  await core.locator('.title').click({modifiers:['Control']});
  await grid.locator('.title').click({modifiers:['Control']});
  await page.getByText('グループ化',{exact:true}).click();
  await page.fill('#groupTitle','Custom');
  await page.click('#groupForm .primary');
  assert.equal(await count(),6);
  await page.locator('.group .gear').click();
  await page.locator('#quick').getByText('再起動').click();
  await page.click('#confirm button[value=cancel]');
  assert.deepEqual(await page.evaluate(() => calls.at(-1).payload.names), ['ptech_demo_core','ptech_demo_grid']);
  await page.waitForFunction(() => !busy);
  await page.locator('.group .title').click();
  assert.equal(await count(),7);
  await page.click('#groupsButton');
  await page.getByText('折りたたむ').click();
  assert.equal(await count(),4);
  await page.click('#groupsButton');
  await page.selectOption('#mode','only');
  await page.fill('#search', 'demo_grid');
  assert.equal(await count(),1);
  assert.equal(await grid.isVisible(), true);
  await page.fill('#search', '');
  await page.click('#groupsButton');
  await page.getByText('全展開').click();
  await page.click('#groupsButton');
  await page.click('#fit');
  await page.click('#plus');
  await page.setViewportSize({ width: 1024, height: 640 });
  await page.click('#fit');
  assert(await page.evaluate(() => document.querySelector('main').scrollWidth <= document.querySelector('main').clientWidth));
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('main').isVisible(), false);
  assert.deepEqual(errors, []);
  console.log('PASS: NUI interactions, filters, group actions, dialogs, persistence, transparency');
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
}
const rows = Array.from({length:100}, (_, i) => ({name:'n'+i, dependencies:i ? ['n'+Math.floor((i-1)/3)] : []}));
const graph = R.index(rows);
const layout = R.layout(R.view(graph, {}, 'only', null, null, [], new Set()).nodes);
assert.equal(new Set([...layout.values()].map(p => JSON.stringify(p))).size, rows.length);
<<<<<<< HEAD
for (const row of rows.slice(1)) assert(layout.get(row.name).slot > layout.get(row.dependencies[0]).slot);
const pairView = R.view(R.index([{ name:'a',dependencies:[] }, { name:'b',dependencies:['a'] }]), {}, 'only', null, null, [], new Set());
const pairLayout = R.layout(pairView.nodes);
const swapped = R.layout(pairView.nodes, R.moveBook(pairLayout, {}, 'a', 1));
assert.equal(swapped.get('a').slot, 1);
assert.equal(swapped.get('b').slot, 0);
assert.equal(R.moveBook(pairLayout, {}, 'a', -1), null);
assert.equal(R.slotAt(-10, 20, 2), -1);
assert.equal(R.slotAt(28, R.shelf.stepY + 30, 2), R.shelf.columns);
const cycle = R.index([{ name:'a',dependencies:['b'] }, { name:'b',dependencies:['a'] }]);
assert(cycle.get('a').cycle && cycle.get('b').cycle);
console.log('PASS: 100-book shelf, dependency order, slot swap, cycle detection');
=======
for (const row of rows.slice(1)) assert(layout.get(row.name).x > layout.get(row.dependencies[0]).x);
const cycle = R.index([{ name:'a',dependencies:['b'] }, { name:'b',dependencies:['a'] }]);
assert(cycle.get('a').cycle && cycle.get('b').cycle);
console.log('PASS: 100-node layout, dependency direction, cycle detection');
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
(async () => {
  const browser = await chromium.launch({ channel: process.env.RM_BROWSER || 'chrome', headless: true });
  try { await test(browser); } finally { await browser.close(); }
})().catch(e => { console.error(e); process.exitCode = 1; });
