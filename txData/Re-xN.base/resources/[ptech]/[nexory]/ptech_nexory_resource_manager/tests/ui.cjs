'use strict';

const assert = require('node:assert/strict');
const path = require('node:path');
const { pathToFileURL } = require('node:url');
const { chromium } = require('playwright');

async function fixture(page) {
  await page.addInitScript(() => {
    const resources = [
      { name: 'ptech_nexory_core', folder: '[ptech]/[nexory]', state: 'started', fixed: true, fixedStartup: true,
        description: 'システムの共通基盤。' },
      { name: 'ptech_pokit_grid', folder: '[ptech]/[pokit]', state: 'stopped', autoStart: true, skipNext: true },
      { name: 'ptech_demo', folder: '[ptech]/[demo]', state: 'started' },
      { name: 'ptech_demo_child', folder: '[ptech]/[demo]', state: 'started' },
      { name: 'provider_waiting', folder: '[tests]', state: 'started', ready: false }
    ];
    for (let number = 1; number <= 65; number++) {
      resources.push({ name: 'sample_' + number, folder: '[tests]', state: 'stopped' });
    }
    window.fixture = { resources, canOperate: true, canConfigure: true, startupRevision: 0 };
    window.calls = [];
    window.GetParentResourceName = () => 'ptech_nexory_resource_manager';
    let shortcut = '';
    window.openManager = (viaShortcut = false) => window.postMessage({
      type: 'open', viaShortcut, shortcut: { key: shortcut, keys: { 9: 'TAB', 120: 'F9', 164: '左Alt' }, available: true }
    }, '*');
    window.fetch = async (url, options) => {
      const payload = JSON.parse(options.body);
      const respond = data => ({ json: async () => structuredClone(data) });
      if (url.endsWith('/ptechThemeReady')) return respond({ variables: false });
      if (url.endsWith('/saveShortcut')) {
        shortcut = payload.key;
        return respond({ ok: true, key: shortcut });
      }
      if (url.endsWith('/close')) return respond({ ok: true });
      const { action, payload: args } = payload;
      window.calls.push({ action, args });
      if (action === 'startupStatus') {
        return respond({ ok: true, data: { startupRevision: window.fixture.startupRevision } });
      }
      if (action === 'commands') {
        const data = args.all ? {
          1: { name: 'providercheck', resource: 'provider_waiting', arity: 0, scope: 'server',
            allowed: window.fixture.canOperate }
        } : args.name === 'ptech_nexory_core' ? [
          { name: 'resethud', arity: -1, scope: 'client', allowed: window.fixture.canOperate,
            help: { description: 'HUDの表示を初期化します。', params: [] } },
          { name: 'hudstyle', arity: 1, scope: 'server', allowed: window.fixture.canOperate,
            help: { description: 'HUDの表示形式を切り替えます。', params: [{ name: 'style', help: '表示形式' }] } }
        ] : [];
        return respond({ ok: true, data });
      }
      if (action === 'commandRun' || action === 'mapAction') return respond({ ok: true, data: true });
      if (action === 'details' || action === 'descriptionSave') {
        const resource = resources.find(entry => entry.name === args.name);
        if (action === 'descriptionSave') {
          if (!window.fixture.canConfigure) return respond({ ok: false, error: '設定権限がありません。' });
          if (args.expectedDescription !== (resource.description || '')) {
            return respond({ ok: false, code: 'description_changed', error: '外部で変更されました。再読込してください。' });
          }
          resource.description = args.description;
        }
        return respond({ ok: true, data: {
          name: args.name, description: resource.description || '', canEditDescription: window.fixture.canConfigure,
          map: args.name === 'ptech_demo' ? {
            canTeleport: true, running: resource.state === 'started',
            locations: window.fixture.demoPoints || [
              { id: 'lobby', x: 10, y: 20.25, z: 30, kind: 'interior', label: 'Lobby' },
              { id: 'annex', x: 40, y: 50, z: 60, kind: 'interior', label: 'Annex' }
            ]
          } : undefined
        } });
      }
      const row = resources.find(entry => entry.name === args?.names?.[0]);
      if (action === 'runtime') {
        if (args.operation === 'start') {
          if (row.name === 'sample_1') {
            row.failed = true;
            return respond({ ok: false, error: '起動に失敗しました。' });
          }
          row.state = 'started';
        } else if (!args.token) {
          return respond({ ok: true, data: {
            token: 12,
            confirm: {
              stop: ['ptech_demo_child', row.name],
              start: args.operation === 'restart' ? [row.name, 'ptech_demo_child'] : []
            }
          } });
        } else if (args.operation === 'stop') {
          row.state = 'stopped';
        }
      }
      if (action === 'setting') {
        if (window.conflictOnSetting) {
          window.conflictOnSetting = false;
          window.fixture.startupRevision++;
        }
        if (args.startupRevision !== window.fixture.startupRevision) {
          return respond({ ok: false, code: 'startup_changed', error: '外部変更を検知しました。右上の「更新」を押してください。' });
        }
        row.autoStart = args.operation === 'enable';
        row.skipNext = false;
      }
      const { canOperate, canConfigure, startupRevision } = window.fixture;
      const listed = resources.map(resource => ({
        ...resource, permissions: resource.permissions || {
          start: canOperate, stop: canOperate, restart: canOperate, startup: canConfigure
        }
      }));
      return respond({ ok: true, data: { resources: listed, canRefresh: canOperate, startupRevision } });
    };
  });
}

async function cornerAlpha(page) {
  const screenshot = await page.screenshot({ omitBackground: true });
  return page.evaluate(async data => {
    const image = new Image();
    image.src = 'data:image/png;base64,' + data;
    await image.decode();
    const context = document.createElement('canvas').getContext('2d');
    context.drawImage(image, 0, 0);
    return context.getImageData(0, 0, 1, 1).data[3];
  }, screenshot.toString('base64'));
}

async function test(browser) {
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, reducedMotion: 'no-preference' });
  page.setDefaultTimeout(5000);
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  await fixture(page);
  await page.goto(pathToFileURL(path.resolve(__dirname, '../web/index.html')).href);
  assert.equal(await page.locator('main').isVisible(), false);
  assert.equal(await page.evaluate(() => getComputedStyle(document.body).backgroundColor), 'rgba(0, 0, 0, 0)');
  assert.equal(await cornerAlpha(page), 0);
  await page.evaluate(() => window.openManager());
  await page.locator('main').waitFor();
  const opening = await page.locator('#manager .planner-cover').evaluate(cover => {
    const animation = cover.getAnimations().find(item => item.animationName === 'planner-open-cover');
    animation.pause();
    animation.currentTime = 0;
    const closed = cover.getBoundingClientRect();
    const book = document.querySelector('.planner').getBoundingClientRect();
    animation.currentTime = animation.effect.getTiming().duration / 2;
    const turning = new DOMMatrixReadOnly(getComputedStyle(cover).transform);
    animation.play();
    return { hinge: closed.left - book.left, width: book.width, lifted: turning.m13 };
  });
  assert(Math.abs(opening.hinge - opening.width / 2) < 2);
  assert(opening.lifted > .5);
  await page.waitForFunction(() => getComputedStyle(document.querySelector('.planner-opening')).visibility === 'hidden');
  const search = page.getByRole('searchbox');
  const rows = page.locator('#resource-rows tr');
  const named = name => page.locator('#resource-rows tr[data-resource=' + JSON.stringify(name) + ']');
  const folders = page.locator('#folder-rows tr');
  const tree = page.getByRole('navigation', { name: 'リソースフォルダ' });
  const location = page.getByRole('navigation', { name: '現在のフォルダ' });
  const detail = page.locator('#resource-detail');
  await folders.first().waitFor();
  await detail.getByRole('heading', { name: 'Provider Waiting' }).waitFor();
  assert.equal(await detail.evaluate(panel => getComputedStyle(panel).animationName), 'none');
  const material = await page.evaluate(async () => {
    const backgrounds = ['.planner', '.tree-root', '.tree-root + .tree-root']
      .map(selector => getComputedStyle(document.querySelector(selector)).backgroundImage);
    backgrounds.push(getComputedStyle(document.querySelector('#refresh'), '::before').backgroundImage);
    const art = backgrounds.flatMap(background =>
      [...background.matchAll(/url\("([^"]+\.webp)"\)/g)]
        .map(match => match[1]));
    return Promise.all([...new Set(art)].map(async path => {
      const image = new Image();
      image.src = path;
      await image.decode();
      return image.naturalWidth;
    }));
  });
  assert.equal(material.length, 5);
  assert(material.every(width => width > 0));
  const emblem = await page.getByRole('heading', { name: 'Resource Manager', exact: true })
    .locator('.planner-logo-mark').evaluate(async icon => {
      await icon.decode();
      return { width: icon.naturalWidth, height: icon.naturalHeight, shown: icon.offsetWidth };
    });
  assert(emblem.width / emblem.height > 1.3 && emblem.width / emblem.height < 1.7);
  assert(emblem.width >= 400 && emblem.shown >= 140);
  assert.match(await page.locator('#list-scroll').evaluate(el => getComputedStyle(el, '::after').backgroundImage),
    /^repeating-linear-gradient/);
  assert(await search.evaluate(input => document.activeElement === input));
  for (const label of ['更新', 'キー設定', '閉じる']) {
    const action = page.getByRole('button', { name: label, exact: true });
    assert(await action.locator('.toolbar-icon[aria-hidden="true"]').isVisible());
    assert.match(await action.evaluate(button => getComputedStyle(button, '::before').backgroundImage), /paper-grain\.webp/);
    assert.equal(await action.evaluate(button => getComputedStyle(button, '::after').visibility), 'hidden');
    await action.hover();
    assert.equal(await action.evaluate(button => getComputedStyle(button, '::after').content), JSON.stringify(label));
    assert.equal(await action.evaluate(button => getComputedStyle(button, '::after').visibility), 'visible');
    await search.hover();
  }
  await search.press('Shift+Tab');
  const close = page.getByRole('button', { name: '閉じる', exact: true });
  await close.focus();
  assert.equal(await close.evaluate(button => getComputedStyle(button, '::after').visibility), 'visible');
  await search.focus();
  assert.equal(await folders.count(), 2);
  assert.equal(await rows.count(), 0);
  assert.match(await folders.first().locator('.folder-icon').evaluate(icon =>
    getComputedStyle(icon, '::before').maskImage), /^repeating-linear-gradient/);
  assert.equal(await cornerAlpha(page), 0);
  const [book, logo, back, up, forward] = await Promise.all(
    ['.planner', '.planner-logo', '#back', '#up', '#forward'].map(selector => page.locator(selector).boundingBox()));
  assert(logo.y < book.y && logo.y + logo.height > book.y);
  assert(back.width > 34 && forward.width > 34);
  assert(back.x < up.x && up.x < forward.x);
  assert.equal(back.y, up.y);
  assert.equal(up.y, forward.y);
  assert(back.y < book.y + book.height && back.y + back.height > book.y + book.height);
  assert(Math.abs(up.x + up.width / 2 - book.x - book.width / 2) < 1);
  await folders.getByRole('button', { name: 'ptech を開く' }).click();
  assert.equal(await location.locator('[aria-current]').textContent(), 'ptech');
  assert.equal(await rows.count(), 0);
  await tree.getByRole('button', { name: 'ptech を展開' }).click();
  const folderMenu = page.getByRole('menu', { name: 'フォルダの操作' });
  const folderDialog = page.getByRole('dialog', { name: 'フォルダの表示名' });
  await tree.getByRole('button', { name: 'pokit', exact: true }).click({ button: 'right' });
  await folderMenu.getByRole('menuitem', { name: '表示名を編集' }).click();
  assert.equal(await folderDialog.getByRole('textbox').inputValue(), 'pokit');
  await folderDialog.getByRole('textbox').fill('収納ツール');
  await folderDialog.getByRole('button', { name: '保存' }).click();
  assert(await folders.getByRole('button', { name: '収納ツール を開く' }).isVisible());
  await tree.getByRole('button', { name: '収納ツール', exact: true }).click();
  assert.equal(await location.locator('[aria-current]').textContent(), '収納ツール');
  assert.equal(await named('ptech_pokit_grid').count(), 1);
  assert.equal(await named('ptech_pokit_grid').locator('.resource-name').textContent(), 'Ptech Pokit Grid');
  await close.click();
  await page.locator('main').waitFor({ state: 'hidden' });
  await page.evaluate(() => window.openManager());
  await named('ptech_pokit_grid').waitFor();
  assert.equal(await location.locator('[aria-current]').textContent(), '収納ツール');
  assert(await tree.getByRole('button', { name: '収納ツール', exact: true }).isVisible());
  await search.fill('収納ツール');
  assert.equal(await rows.count(), 1);
  await search.fill('sample_1');
  assert.equal(await location.locator('[aria-current]').textContent(), '全リソースの検索結果');
  assert.equal(await named('sample_1').count(), 1);
  await search.fill('');
  assert.equal(await location.locator('[aria-current]').textContent(), '収納ツール');
  assert.equal(await rows.count(), 1);
  await page.getByRole('button', { name: '戻る', exact: true }).click();
  assert.equal(await location.locator('[aria-current]').textContent(), 'ptech');
  await page.getByRole('button', { name: '進む', exact: true }).click();
  assert.equal(await location.locator('[aria-current]').textContent(), '収納ツール');
  await page.getByRole('button', { name: '親フォルダ', exact: true }).click();
  assert.equal(await location.locator('[aria-current]').textContent(), 'ptech');
  assert(await page.getByRole('button', { name: '進む', exact: true }).isDisabled());
  await location.getByRole('button', { name: 'resources', exact: true }).click();
  assert.equal(await location.locator('[aria-current]').textContent(), 'resources');
  assert.equal(await folders.count(), 2);
  await tree.getByRole('button', { name: '全リソース' }).click();
  await page.waitForFunction(() => document.querySelector('#resource-rows').children.length === 70);
  assert.equal(await page.locator('#count').textContent(), '70 / 70 件');

  assert.equal(await page.getByRole('button', { name: /^(全件|稼働中|停止中)$/ }).count(), 0);
  const core = named('ptech_nexory_core');
  assert(await core.getByText('稼働中', { exact: true }).isVisible());
  assert.deepEqual(await page.getByRole('columnheader').allTextContents(), ['名前', '稼働状況']);
  assert(await page.locator('#detail-placeholder').isHidden());
  assert.equal(await detail.getByRole('button', { name: '詳細を閉じる' }).count(), 0);
  await core.getByRole('cell', { name: '稼働中' }).click();
  await detail.getByText('システムの共通基盤。').waitFor();
  assert(await core.evaluate(row => row.hasAttribute('data-selected')));
  assert.equal(await core.evaluate(row => getComputedStyle(row).backgroundColor), 'rgba(0, 0, 0, 0)');
  assert.equal(await core.locator('.resource-name').evaluate(button => getComputedStyle(button).textDecorationLine), 'underline');
  const [rail, list, notes] = await Promise.all(
    ['.directories', '#list-scroll', '#resource-detail'].map(selector => page.locator(selector).boundingBox()));
  assert(rail.x + rail.width < list.x);
  assert(list.x + list.width < notes.x);
  assert(await core.getByText('稼働中', { exact: true }).isVisible());
  const coreActions = detail.getByRole('group', { name: 'リソース操作' });
  assert.equal(await coreActions.getByRole('button').count(), 1);
  assert.equal(await coreActions.textContent(), '');
  const corePower = coreActions.getByRole('img', { name: '稼働中 · 固定起動' });
  assert.equal(await corePower.getAttribute('data-power'), 'on');
  const ring = el => getComputedStyle(el, '::before').borderTopColor;
  assert.equal(await corePower.evaluate(ring), 'rgb(36, 34, 31)');
  await corePower.click();
  assert.equal(await page.evaluate(() => window.calls.filter(call => call.action === 'runtime').length), 0);
  assert.equal(await detail.locator('h2').textContent(), 'Ptech Nexory Core');
  const commandLink = coreActions.getByRole('button', { name: 'コマンドを開く' });
  await commandLink.click();
  const commandsPage = page.getByRole('region', { name: 'コマンド', exact: true });
  const commands = commandsPage.getByRole('navigation', { name: 'コマンド一覧' });
  const play = commandsPage.getByRole('button', { name: 'コマンドを実行' });
  const argsInput = commandsPage.getByRole('textbox', { name: 'コマンドの引数' });
  await commands.getByRole('button', { name: '/resethud' }).click();
  assert(await argsInput.isHidden());
  await play.click();
  await commandsPage.getByText('コマンドを送信しました。').waitFor();
  await commands.getByRole('button', { name: '/hudstyle' }).click();
  assert.equal(await commandsPage.locator('#command-prefix').textContent(), '/hudstyle');
  await play.click();
  await commandsPage.getByText('引数を入力してください。').waitFor();
  await argsInput.fill('compact');
  await play.click();
  await commandsPage.getByText('コマンドを送信しました。').waitFor();
  assert.deepEqual(await page.evaluate(() => window.calls.filter(call => call.action === 'commandRun').map(call => call.args)), [
    { name: 'ptech_nexory_core', command: 'resethud', scope: 'client', arguments: '' },
    { name: 'ptech_nexory_core', command: 'hudstyle', scope: 'server', arguments: 'compact' }
  ]);
  await close.click();
  await page.locator('main').waitFor({ state: 'hidden' });
  await page.evaluate(() => window.openManager());
  await commandsPage.locator('#command-name', { hasText: '/hudstyle' }).waitFor();
  assert.equal(await argsInput.inputValue(), 'compact');
  await page.keyboard.press('Escape');
  await commandsPage.waitFor({ state: 'hidden' });
  await detail.getByText('システムの共通基盤。').waitFor();
  const editNote = detail.getByRole('button', { name: 'ノートを編集' });
  assert(await editNote.locator('.note-wrench').isVisible());
  const [editBox, sheet] = await Promise.all([
    editNote.boundingBox(), detail.locator('#detail-description').boundingBox()
  ]);
  assert(editBox.x > sheet.x + sheet.width / 2);
  assert(editBox.y > sheet.y + sheet.height / 2);
  await editNote.hover();
  assert.equal(await editNote.evaluate(button => getComputedStyle(button, '::after').content), '"ノートを編集"');
  assert.equal(await editNote.evaluate(button => getComputedStyle(button, '::after').visibility), 'visible');
  const paper = el => {
    const style = getComputedStyle(el);
    return [style.fontFamily, style.backgroundColor, style.backgroundImage];
  };
  const noteAppearance = await detail.locator('#detail-description').evaluate(paper);
  assert.match(noteAppearance[0], /UD Digi Kyokasho/);
  assert.equal(noteAppearance[1], 'rgb(244, 223, 156)');
  assert.match(noteAppearance[2], /^url\(".*sticky-yellow\.webp"\)$/);
  assert(await detail.locator('.note-tape').isVisible());
  await editNote.click();
  assert.deepEqual(await detail.getByRole('textbox').evaluate(paper), noteAppearance);
  await detail.getByRole('textbox').fill('共通機能を管理します。\n<説明も文字のまま表示>');
  await detail.getByRole('button', { name: '保存' }).click();
  await detail.getByText('説明を保存しました。').waitFor();
  assert.equal(await detail.locator('#detail-description').textContent(), '共通機能を管理します。\n<説明も文字のまま表示>');
  await editNote.click();
  await page.evaluate(() => { window.fixture.resources[0].description = 'JSONの外部編集。'; });
  await detail.getByRole('textbox').fill('競合する説明。');
  await detail.getByRole('button', { name: '保存' }).click();
  await detail.getByRole('button', { name: '再読込', exact: true }).click();
  await detail.getByText('JSONの外部編集。').waitFor();
  assert(await detail.isVisible());

  await search.fill('pokit grid');
  assert.equal(await rows.count(), 1);
  const grid = named('ptech_pokit_grid');
  const startupMenu = page.getByRole('menu', { name: 'リソースの操作' });
  const stamp = detail.locator('.startup-stamp');
  const startupOn = detail.getByRole('img', { name: '自動起動ON', exact: true });
  const enableStartup = startupMenu.getByRole('menuitem', { name: '次回から起動' });
  await grid.getByRole('button', { name: 'Ptech Pokit Grid の詳細を開く' }).press('Shift+F10');
  await enableStartup.waitFor();
  await page.keyboard.press('Escape');
  await startupMenu.waitFor({ state: 'hidden' });
  await grid.click({ button: 'right' });
  await enableStartup.click();
  await stamp.waitFor();
  assert.equal(await stamp.textContent(), '次回から起動');
  assert.equal(await stamp.evaluate(el => getComputedStyle(el).animationName), 'stamp-press');
  await stamp.waitFor({ state: 'detached' });
  assert(await startupOn.isVisible());
  assert(await detail.getByRole('button', { name: 'Ptech Pokit Grid を起動' }).isVisible());
  await close.click();
  await page.locator('main').waitFor({ state: 'hidden' });
  await page.evaluate(() => window.openManager());
  await startupOn.waitFor();
  assert.equal(await stamp.count(), 0);
  assert.equal(await search.inputValue(), 'pokit grid');
  const notice = page.locator('#startup-notice');
  const refresh = page.getByRole('button', { name: '更新', exact: true });
  await page.evaluate(() => {
    window.fixture.startupRevision++;
    window.fixture.resources.find(row => row.name === 'ptech_pokit_grid').autoStart = false;
  });
  await notice.waitFor();
  await grid.click({ button: 'right' });
  assert(await startupMenu.getByRole('menuitem', { name: '右上の「更新」を押してください' }).isDisabled());
  assert(await refresh.evaluate(button => button.classList.contains('needs-update')));
  await refresh.click();
  await notice.waitFor({ state: 'hidden' });
  await startupOn.waitFor({ state: 'hidden' });

  await page.evaluate(() => { window.conflictOnSetting = true; });
  await grid.click({ button: 'right' });
  await enableStartup.click();
  await notice.waitFor();
  assert(await stamp.isHidden());
  await refresh.click();
  await notice.waitFor({ state: 'hidden' });
  await grid.click({ button: 'right' });
  await enableStartup.click();
  await stamp.waitFor();
  await grid.click({ button: 'right' });
  await startupMenu.getByRole('menuitem', { name: '次回から非起動' }).click();
  await startupOn.waitFor({ state: 'hidden' });
  const gridOff = detail.getByRole('button', { name: 'Ptech Pokit Grid を起動' });
  assert.equal(await gridOff.getAttribute('data-power'), 'off');
  assert.equal(await gridOff.evaluate(ring), 'rgb(158, 56, 45)');
  assert.equal(await detail.getByRole('group', { name: 'リソース操作' }).textContent(), '');
  assert.equal(await gridOff.locator('.power-icon').evaluate(icon => getComputedStyle(icon).color), 'rgb(158, 56, 45)');
  await gridOff.click();
  const gridOn = detail.getByRole('button', { name: 'Ptech Pokit Grid を停止' });
  await gridOn.waitFor();
  assert.equal(await gridOn.getAttribute('data-power'), 'on');
  assert.equal(await gridOn.evaluate(ring), 'rgb(35, 114, 76)');
  assert.equal(await gridOn.locator('.power-icon').evaluate(icon => getComputedStyle(icon).color), 'rgb(35, 114, 76)');
  assert(await grid.getByText('稼働中', { exact: true }).isVisible());
  await grid.click({ button: 'right' });
  await enableStartup.click();
  await stamp.waitFor();
  await grid.click({ button: 'right' });
  await startupMenu.getByRole('menuitem', { name: '次回から非起動' }).click();
  await startupOn.waitFor({ state: 'hidden' });
  assert(await gridOn.isVisible());
  assert(await grid.getByText('稼働中', { exact: true }).isVisible());
  if (process.env.RM_DETAIL_SHOT) await page.screenshot({ path: process.env.RM_DETAIL_SHOT, omitBackground: true });

  await search.fill('ptech_demo');
  const demo = named('ptech_demo');
  await demo.getByRole('button', { name: 'Ptech Demo の詳細を開く' }).click();
  await detail.getByRole('button', { name: 'Ptech Demo を再起動' }).click();
  const confirm = page.locator('#confirm');
  await confirm.waitFor();
  assert.deepEqual(await confirm.locator('li').allTextContents(), [
    'Ptech Demo Child', 'Ptech Demo', 'Ptech Demo', 'Ptech Demo Child'
  ]);
  await confirm.getByRole('button', { name: 'キャンセル' }).click();
  await confirm.waitFor({ state: 'hidden' });
  await page.waitForFunction(() => document.querySelector('main').getAttribute('aria-busy') === 'false');
  assert.equal(await page.evaluate(() => window.calls.filter(call => call.args.token).length), 0);
  await detail.getByRole('button', { name: 'Ptech Demo を停止' }).click();
  await confirm.waitFor();
  await confirm.getByRole('button', { name: '停止' }).click();
  await detail.getByRole('button', { name: 'Ptech Demo を起動' }).waitFor();
  assert.equal(await page.evaluate(() => window.calls.filter(call => call.args.token).length), 1);

  await search.fill('sample_1');
  const broken = named('sample_1');
  await broken.getByRole('button', { name: 'Sample 1 の詳細を開く', exact: true }).click();
  await detail.getByRole('button', { name: 'Sample 1 を起動', exact: true }).click();
  await broken.getByText('要確認').waitFor();
  assert.equal(await page.locator('#status').textContent(), '起動に失敗しました。');
  assert.equal(await search.inputValue(), 'sample_1');

  await search.fill('sample');
  const scroll = page.locator('#list-scroll');
  await scroll.evaluate(el => { el.scrollTop = 600; });
  await page.getByRole('button', { name: '更新' }).click();
  await page.waitForFunction(() => document.querySelector('#status').textContent === '一覧を更新しました。');
  assert.equal(await search.inputValue(), 'sample');
  assert.equal(await scroll.evaluate(el => el.scrollTop), 600);
  assert(await page.evaluate(() => window.calls.some(call => call.action === 'refresh')));

  await page.evaluate(() => { window.fixture.resources.find(row => row.name === 'sample_1').description = '開く前のメモ。'; });
  await broken.getByRole('button', { name: 'Sample 1 の詳細を開く' }).click();
  await detail.getByText('開く前のメモ。').waitFor();
  await scroll.evaluate(el => { el.scrollTop = 600; });
  await close.click();
  await page.locator('main').waitFor({ state: 'hidden' });
  await page.evaluate(() => {
    window.fixture.resources.find(row => row.name === 'sample_1').description = '閉じている間に更新されたメモ。';
    window.openManager();
  });
  await detail.getByText('閉じている間に更新されたメモ。').waitFor();
  assert.equal(await search.inputValue(), 'sample');
  assert.equal(await scroll.evaluate(el => el.scrollTop), 600);
  assert(await broken.evaluate(row => row.hasAttribute('data-selected')));

  await page.getByRole('button', { name: 'キー設定' }).click();
  const shortcut = page.getByRole('dialog', { name: 'クイックアクセスキー' });
  const capture = shortcut.getByRole('button', { name: 'キーを入力' });
  await capture.click();
  await page.keyboard.press('AltLeft');
  assert.equal(await capture.textContent(), '左Alt');
  await shortcut.getByRole('button', { name: '保存' }).click();
  await shortcut.waitFor({ state: 'hidden' });
  await page.getByRole('button', { name: 'キー設定' }).click();
  assert.equal(await capture.textContent(), '左Alt');
  await page.keyboard.press('Escape');
  await shortcut.waitFor({ state: 'hidden' });
  assert(await detail.isVisible());
  await page.keyboard.down('AltLeft');
  assert(await detail.isVisible());
  await page.keyboard.up('AltLeft');
  await page.locator('main').waitFor({ state: 'hidden' });
  assert.equal(await cornerAlpha(page), 0);

  const preview = page.locator('#shortcut-preview');
  await page.evaluate(() => window.postMessage({ type: 'shortcutPreview', visible: true }, '*'));
  await preview.waitFor();
  assert(await page.locator('main').isHidden());
  assert.equal(await preview.locator('.planner-cover').evaluate(cover => getComputedStyle(cover).animationName), 'none');
  assert.match(await preview.locator('.planner-cover-front').evaluate(cover =>
    getComputedStyle(cover, '::before').backgroundImage), /sticky-yellow\.webp/);
  await page.evaluate(() => {
    window.fixture.canOperate = false;
    window.fixture.canConfigure = false;
    window.openManager(true);
  });
  await preview.waitFor({ state: 'hidden' });
  assert(await page.locator('main').evaluate(node => document.activeElement === node));
  assert.equal(await search.inputValue(), 'sample');
  await tree.getByRole('button', { name: '全リソース' }).click();
  await page.waitForFunction(() => document.querySelector('#resource-rows').children.length === 70);
  await grid.getByRole('button', { name: 'Ptech Pokit Grid の詳細を開く' }).click();
  assert(await detail.getByRole('button', { name: 'Ptech Pokit Grid を停止' }).isDisabled());
  await detail.locator('#detail-actions').click({ button: 'right' });
  assert(await startupMenu.getByRole('menuitem', { name: '設定権限がありません' }).isDisabled());
  await page.keyboard.press('Escape');
  await startupMenu.waitFor({ state: 'hidden' });
  await core.getByRole('button', { name: 'Ptech Nexory Core の詳細を開く' }).click();
  await detail.getByText('JSONの外部編集。').waitFor();
  assert(await detail.getByRole('button', { name: 'ノートを編集' }).isHidden());
  await page.getByRole('button', { name: '更新' }).click();
  await page.waitForFunction(() => document.querySelector('#status').textContent === '一覧を更新しました。');
  assert.equal(await page.evaluate(() => window.calls.filter(call => call.action !== 'startupStatus').at(-1).action), 'list');
  await page.evaluate(() => {
    window.fixture.resources.find(row => row.name === 'ptech_pokit_grid').permissions = { restart: true };
  });
  await refresh.click();
  await grid.getByRole('button', { name: 'Ptech Pokit Grid の詳細を開く' }).click();
  await page.waitForFunction(() => document.querySelector('#detail-actions .restart-button:not(:disabled)'));
  assert(await detail.getByRole('button', { name: 'Ptech Pokit Grid を再起動' }).isEnabled());
  assert(await detail.getByRole('button', { name: 'Ptech Pokit Grid を停止' }).isDisabled());
  await page.evaluate(() => window.postMessage({
    action: 'ptechThemeChanged',
    variables: {
      '--ptech-theme-panel': '#234235', '--ptech-theme-surface': '#315546',
      '--ptech-theme-text': '#ffffff', '--ptech-theme-border': '#527661',
      '--ptech-theme-accent': '#f9d773', '--ptech-theme-radius': '8px'
    }
  }, '*'));
  await page.waitForFunction(() => getComputedStyle(document.querySelector('.planner')).backgroundColor === 'rgb(35, 66, 53)');
  await page.evaluate(() => window.postMessage({ action: 'ptechThemeChanged', variables: false }, '*'));
  await page.waitForFunction(() => getComputedStyle(document.querySelector('.planner')).backgroundColor === 'rgb(247, 240, 223)');
  if (process.env.RM_LIST_SHOT) await page.screenshot({ path: process.env.RM_LIST_SHOT });
  await page.setViewportSize({ width: 620, height: 560 });
  const [compactLogo, compactBreadcrumbs] = await Promise.all([
    page.locator('.planner-logo').boundingBox(), location.boundingBox()
  ]);
  assert(compactLogo.y >= 0 && compactLogo.y + compactLogo.height < compactBreadcrumbs.y);
  assert(await page.locator('#list-scroll').evaluate(el => el.scrollWidth === el.clientWidth));
  const [compactList, compactDetail] = await Promise.all([scroll.boundingBox(), detail.boundingBox()]);
  assert(compactList.y + compactList.height <= compactDetail.y);
  await grid.getByRole('button', { name: 'Ptech Pokit Grid の詳細を開く' }).press('Enter');
  assert(await detail.getByRole('heading', { name: 'Ptech Pokit Grid' }).evaluate(heading =>
    document.activeElement === heading));
  const textFits = await page.evaluate(() => {
    return ['#detail-name', '#detail-description', '#status'].every(selector => {
      const text = document.querySelector(selector);
      const original = text.textContent;
      text.textContent = 'ExtremelyLongResourceName'.repeat(7);
      const style = getComputedStyle(text);
      const fits = style.overflowX === 'hidden' && style.overflowY === 'hidden' &&
        ['nowrap', 'pre'].includes(style.whiteSpace) && style.textOverflow === 'ellipsis';
      text.textContent = original;
      return fits;
    });
  });
  assert(textFits);
  await detail.getByRole('button', { name: 'コマンドを開く' }).click();
  await commandsPage.getByText('このリソースに直接登録されたコマンドはありません。').waitFor();
  await commandsPage.getByRole('button', { name: '全コマンド', exact: true }).click();
  const commandSearch = commandsPage.getByRole('searchbox', { name: 'コマンドか登録元を検索' });
  await commandSearch.fill('provider_waiting');
  await commandsPage.getByRole('button', { name: '/providercheck', exact: true }).waitFor();
  assert(await commandsPage.getByText('provider_waiting', { exact: true }).isVisible());
  assert(await play.isDisabled());
  await page.evaluate(() => { window.fixture.canOperate = true; });
  await refresh.click();
  await play.click();
  await commandsPage.getByText('コマンドを送信しました。').waitFor();
  assert.equal(await page.evaluate(() => window.calls.filter(call => call.action === 'commandRun').at(-1).args.name),
    'provider_waiting');
  await page.reload();
  await page.evaluate(() => window.openManager());
  await tree.getByRole('button', { name: 'ptech を展開' }).click();
  await tree.getByRole('button', { name: '収納ツール', exact: true }).press('Shift+F10');
  await folderMenu.getByRole('menuitem', { name: '表示名を編集' }).click();
  await folderDialog.getByRole('button', { name: '元の名前に戻す' }).click();
  await folderDialog.getByRole('button', { name: '保存' }).click();
  assert(await tree.getByRole('button', { name: 'pokit', exact: true }).isVisible());
  await search.fill('sample');
  await broken.getByRole('button', { name: 'Sample 1 の詳細を開く' }).click();
  await close.click();
  await page.locator('main').waitFor({ state: 'hidden' });
  await page.evaluate(() => {
    const resources = window.fixture.resources;
    resources.splice(resources.findIndex(row => row.name === 'sample_1'), 1);
    window.openManager();
  });
  await detail.getByRole('heading', { name: 'Sample 2', exact: true }).waitFor();
  await page.emulateMedia({ reducedMotion: 'reduce' });
  await close.click();
  await page.locator('main').waitFor({ state: 'hidden' });
  await page.evaluate(() => window.openManager());
  await detail.getByRole('heading', { name: 'Sample 2', exact: true }).waitFor();
  assert.equal(await page.locator('.planner').evaluate(book => getComputedStyle(book).animationName), 'none');
  assert(await page.locator('#manager .planner-opening').isHidden());
  await page.getByRole('button', { name: 'キー設定' }).click();
  await capture.click();
  await page.keyboard.press('F9');
  await shortcut.getByRole('button', { name: '保存' }).click();
  await shortcut.waitFor({ state: 'hidden' });
  await page.keyboard.down('F9');
  await page.locator('main').waitFor({ state: 'hidden' });
  await page.keyboard.up('F9');
  assert.deepEqual(errors, []);
  console.log('PASS: folder tree, history, breadcrumbs, global search, resource operations, shortcuts and theme');
}

async function testResourceViewsAndMaps(browser) {
  const page = await browser.newPage({ viewport: { width: 1280, height: 800 }, reducedMotion: 'reduce' });
  page.setDefaultTimeout(5000);
  await fixture(page);
  await page.goto(pathToFileURL(path.resolve(__dirname, '../web/index.html')).href);
  await page.evaluate(() => window.openManager());
  const search = page.getByRole('searchbox');
  const row = page.locator('[data-resource="ptech_demo"]');
  const detail = page.locator('#resource-detail');
  await search.fill('ptech_demo');
  await row.click();
  await detail.getByText('10.00, 20.25, 30.00').waitFor();
  await page.evaluate(() => {
    window.fixture.resources.find(resource => resource.name === 'ptech_demo').description = '入口のメモを更新した。';
    window.fixture.demoPoints = [
      { id: 'lobby', x: 15, y: 20.25, z: 30, kind: 'interior', label: 'Lobby' },
      { id: 'annex', x: 40, y: 50, z: 60, kind: 'interior', label: 'Annex' }
    ];
    window.calls.length = 0;
  });
  await detail.getByRole('button', { name: 'このリソースの説明と座標を再読込' }).click();
  await detail.getByText('15.00, 20.25, 30.00').waitFor();
  await detail.getByText('入口のメモを更新した。').waitFor();
  assert.deepEqual(await page.evaluate(() => window.calls.filter(call => call.action !== 'startupStatus')),
    [{ action: 'details', args: { name: 'ptech_demo', refresh: true } }]);
  await detail.getByRole('button', { name: 'Annex を地図にマーク' }).click();
  await detail.getByText('地図にマークを付けました。').waitFor();
  await detail.getByRole('button', { name: 'Lobby へテレポート' }).click();
  await page.locator('main').waitFor({ state: 'hidden' });
  assert.deepEqual(await page.evaluate(() => window.calls.filter(call => call.action === 'mapAction').map(call => call.args)),
    [{ name: 'ptech_demo', point: 'annex', operation: 'mark' }, { name: 'ptech_demo', point: 'lobby', operation: 'teleport' }]);
  await page.evaluate(() => {
    window.fixture.resources.find(resource => resource.name === 'ptech_demo').state = 'stopped';
    window.openManager();
  });
  await detail.getByRole('button', { name: 'Lobby へテレポート' }).waitFor();
  assert(await detail.getByRole('button', { name: 'Lobby へテレポート' }).isDisabled());

  const menu = page.getByRole('menu', { name: 'リソースの操作' });
  await row.click({ button: 'right' });
  await menu.getByRole('menuitem', { name: '表示名を編集' }).click();
  const rename = page.getByRole('dialog', { name: 'リソースの表示名' });
  await rename.getByRole('textbox').fill('街の案内所');
  await rename.getByRole('button', { name: '保存' }).click();
  await detail.getByRole('heading', { name: '街の案内所' }).waitFor();
  assert(await detail.locator('#detail-original').isVisible());
  assert.equal(await row.locator('.original-name').textContent(), 'ptech_demo');
  await search.fill('街の案内所');
  await row.click({ button: 'right' });
  await menu.getByRole('menuitem', { name: '非表示にする' }).click();
  await row.waitFor({ state: 'detached' });
  await page.reload();
  await page.evaluate(() => window.openManager());
  await search.fill('ptech_demo');
  await page.locator('[data-resource="ptech_demo_child"]').waitFor();
  assert.equal(await row.count(), 0);
  await page.getByRole('button', { name: '非表示一覧' }).click();
  const hidden = page.getByRole('dialog', { name: '非表示のリソース' });
  await hidden.getByRole('button', { name: '街の案内所 を再表示' }).click();
  await hidden.getByText('非表示にしたリソースはありません。').waitFor();
  await hidden.getByRole('button', { name: '閉じる' }).click();
  await row.getByRole('button', { name: '街の案内所 の詳細を開く' }).waitFor();
  await page.close();
  console.log('PASS: map points, marking, teleport, resource name and hidden-list persistence');
}

(async () => {
  const browser = await chromium.launch({ channel: process.env.RM_BROWSER || 'chrome', headless: true });
  try {
    await test(browser);
    await testResourceViewsAndMaps(browser);
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
