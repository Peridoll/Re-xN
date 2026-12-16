-- Run from the resource root using Lua 5.1+.
local names, metadata, states, calls, handlers = {}, {}, {}, {}, {}
local time, last, failed, denied, stored = 1000, nil, nil, {}, 'legacy'
local fallback, lastSaved, backup, editDuringBackup
local descriptionFile, descriptionBackup = 'description seed', nil
local encoded = {}
local function add(name, deps, state)
  names[#names + 1] = name
  metadata[name] = { dependency = deps or {} }
  states[name] = state or 'stopped'
end
add('base')
add('left', { 'base', '/onesync' })
add('right', { 'base' })
add('leaf', { 'left', 'right' })
add('idle', { 'leaf' })
add('bad', { 'missing' })
add('cycle1', { 'cycle2' })
add('cycle2', { 'cycle1' })
add('ptech_nexory_resource_manager', {}, 'started')
add('ptech_nexory_core', {}, 'started')
add('ptech_aimrk_core', {}, 'started')
add('ptech_pokit_grid')
add('ptech_robelle_core', {}, 'started')
add('ptech_robelle_catalog', { 'ptech_robelle_core' }, 'started')
add('qbx_core', {}, 'started')
add('provider')
add('consumer', { 'alias' })
add('ox_lib')
add('ox_target')
add('qbx_carwash')
metadata.provider.provide = { 'alias' }
metadata.consumer.shared_script = { '@base/init.lua', '@base/init.lua' }
metadata.ox_target.description = { '' }
metadata.ptech_nexory_resource_manager.description = { 'ptech_nexory_resource_manager' }
metadata.qbx_carwash.description = { 'Paid vehicle washes' }

function GetCurrentResourceName() return 'ptech_nexory_resource_manager' end
function GetNumResources() return #names end
function GetResourceByFindIndex(i) return names[i + 1] end
function GetResourceState(n) return states[n] or 'missing' end
function GetNumResourceMetadata(n, k) return #(metadata[n][k] or {}) end
function GetResourceMetadata(n, k, i) return (metadata[n][k] or {})[i + 1] end
function GetResourcePath(n) return 'D:\\test\\resources\\[folder]\\' .. n end
function GetConvar(name, default)
  if name == 'ptech_rm_fixed_startup' then return 'qbx_core ox_target ptech_robelle_core' end
  return default
end
function GetGameTimer() return time end
function LoadResourceFile(_, path)
  if path == 'startup.json' then return stored end
  if path == 'startup.defaults.json' then return fallback end
  if path == 'descriptions.json' then return descriptionFile end
end
function SaveResourceFile(_, path, contents)
  if path == 'descriptions.json' then descriptionFile = contents end
  if path == 'descriptions.backup.json' then descriptionBackup = contents end
  if path == 'startup.json' then stored = contents end
  if path == 'startup.backup.json' then
    backup = contents
    if editDuringBackup then
      stored = editDuringBackup
      editDuringBackup = nil
    end
  end
  return true
end
json = {
  encode = function(value)
    if type(value) == 'string' then return '"' .. value .. '"' end
    lastSaved = value
    encoded[#encoded + 1] = value
    return 'mock:' .. #encoded
  end,
  decode = function(raw)
    if raw == 'description seed' then
      return {
        ox_lib = '共通ライブラリ。', ox_target = '照準操作。', qbx_carwash = '洗車場。',
        ptech_nexory_resource_manager = '管理画面。'
      }
    end
    if raw:sub(1, 1) == '{' then
      local catalog = {}
      for name, value in raw:gmatch('"([%w_%.%-]+)": "([^"]+)"') do catalog[name] = value end
      assert(next(catalog))
      return catalog
    end
    if raw == 'defaults' then return { version = 1, resources = {} } end
    local id = tonumber(raw:match('^mock:(%d+)$'))
    if id then return encoded[id] end
    assert(raw == 'legacy')
    return {
      version = 1,
      order = { 'right', 'qbx_carwash' },
      resources = {
        ptech_chat = { autoStart = true, required = false, skipNext = false, locked = false },
        ptech_soundmixer = { autoStart = true, required = false, skipNext = true, locked = false },
        ptech_nexory_soundmixer = { autoStart = false, required = false, skipNext = false, locked = true },
        ptech_pokit_grid = { autoStart = true, required = false, skipNext = true, locked = false }
      }
    }
  end
}
function RegisterNetEvent(name, fn) handlers[name] = fn end
function TriggerClientEvent(_, _, _, reply) last = reply end
function IsPlayerAceAllowed(_, ace) return not denied[ace] end
function RegisterCommand() end
function AddEventHandler() end
function exports() end
function StartResource(n)
  calls[#calls + 1] = '+' .. n
  if failed == n then return false end
  states[n] = 'started'
  return true
end
function StopResource(n)
  calls[#calls + 1] = '-' .. n
  states[n] = 'stopped'
  return true
end

assert(loadfile('client.lua'))
assert(loadfile('fxmanifest.lua'))
dofile('commands.lua')
function GetRegisteredCommands()
  return {
    { name = 'resource_manager', resource = 'ptech_nexory_resource_manager', arity = -1 },
    { name = 'ptech_resources_boot', resource = 'ptech_nexory_resource_manager', arity = -1 },
    { name = '+hotkey2', resource = 'ptech_nexory_resource_manager', arity = -1 },
    { name = '-hotkey2', resource = 'base', arity = -1 },
    { name = 'different_resource', resource = 'base', arity = 0 },
    { name = 'not a command', resource = 'base', arity = -1 }
  }
end
for _, file in ipairs({ 'startup', 'config', 'graph', 'descriptions', 'commands', 'main' }) do
  dofile('server/' .. file .. '.lua')
end
assert(OmniteStartup.get('ptech_nexory_chat').autoStart)
assert(OmniteStartup.get('ptech_nexory_soundmixer').locked)
assert(not OmniteStartup.get('ptech_chat') and not OmniteStartup.get('ptech_soundmixer'))
local displayedRevision = 0
local function send(action, op, targets, token, payload)
  time = time + 200
  source = 4
  last = nil
  handlers['ptech_nexory_resource_manager:request'](time, action, payload or {
    names = targets, operation = op, token = token, startupRevision = displayedRevision
  })
  if action == 'list' and last.ok then displayedRevision = last.data.startupRevision end
  return assert(last)
end
local function run(op, targets, token) return send('runtime', op, targets, token) end
local function setting(op, targets) return send('setting', op, targets) end
local function order(expected)
  assert(table.concat(calls, ',') == expected, table.concat(calls, ',') .. ' ~= ' .. expected)
  calls = {}
end
assert(OmniteStartup.prepare({ 'ptech_pokit_grid' }))
order('')
assert(OmniteStartup.get('ptech_pokit_grid').skipNext)
local init = send('list')
assert(init.ok and init.data.resources[1].folder == '[folder]')
local listed = {}
for _, row in ipairs(init.data.resources) do listed[row.name] = row end
assert(listed.ox_lib.description == '共通ライブラリ。')
assert(listed.ox_target.description == '照準操作。')
assert(listed.ptech_nexory_resource_manager.description == '管理画面。')
assert(listed.qbx_carwash.description == '洗車場。')
assert(listed.base.description == nil)
local info = send('details', nil, nil, nil, { name = 'ox_lib' })
assert(info.ok and info.data.description == '共通ライブラリ。' and info.data.canEditDescription)
local editedDescription = { name = 'ox_lib', expectedDescription = '共通ライブラリ。', description = '修正した共通ライブラリの説明。' }
denied['ptech.resourcemanager.configure'] = true
assert(not send('descriptionSave', nil, nil, nil, editedDescription).ok)
assert(descriptionFile == 'description seed')
denied['ptech.resourcemanager.configure'] = nil
local update = send('descriptionSave', nil, nil, nil, editedDescription)
assert(update.ok and update.data.description == editedDescription.description)
assert(descriptionBackup == 'description seed')
local persisted = json.decode(descriptionFile)
assert(persisted.qbx_carwash == '洗車場。' and persisted.ox_lib == editedDescription.description)
assert(send('descriptionSave', nil, nil, nil, editedDescription).code == 'description_changed')
descriptionFile = '{ "ox_lib": "外部で更新した説明。" }'
info = send('details', nil, nil, nil, { name = 'ox_lib' })
assert(info.ok and info.data.description == '外部で更新した説明。')
assert(listed.qbx_core.fixedStartup)
assert(listed.ptech_aimrk_core.fixed and not listed.ptech_aimrk_core.fixedStartup)
assert(not setting('enable', { 'ox_target' }).ok)
assert(run('start', { 'left', 'leaf' }).ok)
order('+base,+left,+right,+leaf')
assert(not run('start', { 'bad' }).ok)
assert(not run('start', { 'cycle1' }).ok)
assert(not run('start', { 'idle', 'idle' }).ok)
assert(not run('stop', { 'qbx_core' }).ok)
assert(not run('stop', { 'ptech_nexory_resource_manager' }).ok)
assert(not run('stop', { 'ptech_nexory_core' }).ok)
assert(not run('stop', { 'base' }, 999).ok)
assert(not run('stop', { 'base', 'qbx_core' }).ok)
metadata.right.provide = { 'alias' }
assert(not run('start', { 'consumer' }).ok)
metadata.right.provide = nil
order('')
local preview = run('restart', { 'base' }).data
assert(#preview.confirm.stop == 4)
assert(#preview.confirm.start == 4)
assert(run('restart', { 'base' }, preview.token).ok)
order('-leaf,-left,-right,-base,+base,+left,+right,+leaf')
assert(states.idle == 'stopped')
assert(not run('restart', { 'base' }, preview.token).ok)
local stop = run('stop', { 'base' }).data
states.idle = 'started'
assert(not run('stop', { 'base' }, stop.token).ok)
states.idle = 'stopped'
assert(setting('lock', { 'leaf', 'idle' }).ok)
assert(not run('start', { 'idle' }).ok)
assert(not run('stop', { 'base' }).ok)
assert(not run('restart', { 'left', 'right' }).ok)
assert(not setting('enable', { 'left', 'leaf' }).ok)
assert(not OmniteStartup.get('left'))
order('')
assert(setting('unlock', { 'leaf', 'idle' }).ok)
assert(setting('enable', { 'leaf' }).ok)
assert(OmniteStartup.get('base').autoStart and OmniteStartup.get('right').autoStart)
assert(not setting('disable', { 'base' }).ok)
assert(setting('disable', { 'leaf', 'left', 'right', 'base' }).ok)
assert(setting('require', { 'right' }).ok)
assert(not setting('disable', { 'right' }).ok)
assert(setting('optional', { 'right' }).ok)
assert(setting('skip', { 'right' }).ok)
assert(setting('resume', { 'right' }).ok)
assert(setting('enable', { 'ptech_aimrk_core' }).ok)
assert(setting('disable', { 'ptech_aimrk_core' }).ok)
assert(setting('enable', { 'qbx_carwash' }).ok)
assert(table.concat(lastSaved.order, ',') == 'right,qbx_carwash')
local token = run('stop', { 'base' }).data.token
time = time + 61000
assert(not run('stop', { 'base' }, token).ok)
order('')
token = run('stop', { 'base', 'leaf' }).data.token
assert(run('stop', { 'base', 'leaf' }, token).ok)
order('-leaf,-left,-right,-base')
failed = 'left'
assert(not run('start', { 'leaf' }).ok)
order('+base,+left')
failed = nil
assert(run('start', { 'consumer' }).ok)
order('+provider,+consumer')
denied['ptech.resourcemanager.operate'] = true
assert(not run('start', { 'leaf' }).ok)
denied['ptech.resourcemanager.configure'] = true
assert(not setting('lock', { 'leaf' }).ok)
denied['ptech.resourcemanager.configure'] = nil
order('')
assert(OmniteStartup.boot(function(selected)
  order('')
  assert(selected.right and selected.qbx_carwash)
  assert(not selected.ptech_pokit_grid)
end))
order('+right,+qbx_carwash')
assert(not OmniteStartup.get('ptech_pokit_grid').skipNext)
assert(OmniteStartup.prepare({ 'ptech_pokit_grid' }))
order('+ptech_pokit_grid')

local function externalConfig(carwash, catalog)
  return json.encode({
    version = 1,
    order = { 'ptech_robelle_catalog', 'qbx_carwash' },
    note = 'external config',
    resources = {
      qbx_carwash = { autoStart = carwash, required = false, skipNext = false, locked = false },
      ptech_robelle_catalog = { autoStart = catalog, required = false, skipNext = false, locked = false, note = 'catalog' }
    }
  })
end
local external = externalConfig(false, false)
stored = external
local status = send('startupStatus')
assert(status.ok and status.data.startupRevision ~= displayedRevision)
assert(setting('enable', { 'ptech_robelle_catalog' }).code == 'startup_changed')
assert(stored == external)
assert(send('list').ok)
assert(setting('enable', { 'ptech_robelle_catalog' }).ok)
assert(backup == external and stored ~= external)
local written = json.decode(stored)
assert(written.resources.ptech_robelle_catalog.autoStart and not written.resources.qbx_carwash.autoStart)
assert(written.note == 'external config' and written.resources.ptech_robelle_catalog.note == 'catalog')
assert(table.concat(written.order, ',') == 'ptech_robelle_catalog,qbx_carwash')

stored = externalConfig(true, false)
assert(send('list').ok)
assert(OmniteStartup.get('qbx_carwash').autoStart and not OmniteStartup.get('ptech_robelle_catalog').autoStart)
external = externalConfig(false, false)
editDuringBackup = external
assert(setting('enable', { 'ptech_robelle_catalog' }).code == 'startup_changed')
assert(stored == external)
assert(setting('enable', { 'ptech_robelle_catalog' }).code == 'startup_changed')
assert(send('list').ok)
assert(setting('enable', { 'ptech_robelle_catalog' }).ok)
assert(not json.decode(stored).resources.qbx_carwash.autoStart)

stored = 'malformed JSON'
assert(send('list').data.startupUnavailable)
assert(not setting('disable', { 'ptech_robelle_catalog' }).ok)
assert(stored == 'malformed JSON')
stored = externalConfig(true, true)
assert(not send('list').data.startupUnavailable)
assert(setting('disable', { 'ptech_robelle_catalog' }).ok)
written = json.decode(stored)
assert(not written.resources.ptech_robelle_catalog.autoStart and written.resources.qbx_carwash.autoStart)

stored, fallback = nil, 'defaults'
dofile('server/startup.lua')
assert(not OmniteStartup.error() and not OmniteStartup.get('qbx_carwash'))
assert(OmniteStartup.saveChanges({ qbx_carwash = { autoStart = true } }))
assert(json.decode(stored).resources.qbx_carwash.autoStart and OmniteStartup.get('qbx_carwash').autoStart)
local viewOnly = send('commands', nil, nil, nil, { name = 'ptech_nexory_resource_manager' })
assert(viewOnly.ok and not viewOnly.data.entries[1].allowed)
denied['ptech.resourcemanager.operate'] = nil
local commandList = send('commands', nil, nil, nil, { name = 'ptech_nexory_resource_manager' })
assert(commandList.ok and #commandList.data.entries == 2)
local byCommand = {}
for _, entry in ipairs(commandList.data.entries) do byCommand[entry.name] = entry end
assert(byCommand.resource_manager.allowed and not byCommand.ptech_resources_boot.allowed)
assert(#commandList.data.help.ptech_nexory_resource_manager.resource_manager.params == 0)
states.base = 'started'
local allCommands = send('commands', nil, nil, nil, { name = 'ptech_nexory_resource_manager', all = true })
assert(allCommands.ok and #allCommands.data.entries == 3)
for _, entry in ipairs(allCommands.data.entries) do byCommand[entry.name] = entry end
assert(byCommand.different_resource.resource == 'base')
local function authorize(command, scope)
  return send('commandRun', nil, nil, nil, { name = 'ptech_nexory_resource_manager', command = command, scope = scope })
end
assert(authorize('resource_manager', 'server').data.authorized)
assert(not authorize('ptech_resources_boot', 'server').ok)
assert(not authorize('different_resource', 'server').ok)
assert(not authorize('resource_manager; other', 'server').ok)
denied['command.resource_manager'] = true
assert(not authorize('resource_manager', 'server').ok)
denied['command.resource_manager'] = nil
denied['ptech.resourcemanager.operate'] = true
assert(not authorize('resource_manager', 'server').ok)
denied['ptech.resourcemanager.operate'] = nil
print('PASS: graph, settings, boot, ACE, confirmations, external edits, JSON writeback and command authorization')
