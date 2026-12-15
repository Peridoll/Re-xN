-- Run from the resource root using Lua 5.1+.
local names, metadata, states, calls, handlers = {}, {}, {}, {}, {}
local time, last, failed, denied, stored = 1000, nil, nil, {}, nil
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
add('ptech_resource_manager', {}, 'started')
add('qbx_core', {}, 'started')
add('provider')
add('consumer', { 'alias' })
add('ox_lib')
add('ox_target')
add('qbx_carwash')
metadata.provider.provide = { 'alias' }
metadata.consumer.shared_script = { '@base/init.lua', '@base/init.lua' }
metadata.ox_target.description = { '' }
metadata.ptech_resource_manager.description = { 'P-Tech ResourceManager' }
metadata.qbx_carwash.description = { 'Paid vehicle washes' }

function GetCurrentResourceName() return 'ptech_resource_manager' end
function GetNumResources() return #names end
function GetResourceByFindIndex(i) return names[i + 1] end
function GetResourceState(n) return states[n] or 'missing' end
function GetNumResourceMetadata(n, k) return #(metadata[n][k] or {}) end
function GetResourceMetadata(n, k, i) return (metadata[n][k] or {})[i + 1] end
function GetResourcePath(n) return 'D:\\test\\resources\\[folder]\\' .. n end
function GetConvar(_, default) return default end
function GetGameTimer() return time end
function LoadResourceFile() return stored end
function SaveResourceFile(_, path, contents)
  if path == 'startup.json' then stored = contents end
  return true
end
json = { encode = function() return 'mock' end }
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
for _, file in ipairs({ 'startup', 'config', 'graph', 'descriptions', 'main' }) do dofile('server/' .. file .. '.lua') end
local function send(action, op, targets, token)
  time = time + 200
  source = 4
  last = nil
  handlers['ptech_resource_manager:request'](time, action, { names = targets, operation = op, token = token })
  return assert(last)
end
local function run(op, targets, token) return send('runtime', op, targets, token) end
local function setting(op, targets) return send('setting', op, targets) end
local function order(expected)
  assert(table.concat(calls, ',') == expected, table.concat(calls, ',') .. ' ~= ' .. expected)
  calls = {}
end
local init = send('list')
assert(init.ok and init.data.resources[1].folder == '[folder]')
local listed = {}
for _, row in ipairs(init.data.resources) do listed[row.name] = row end
assert(listed.ox_lib.description == ResourceDescriptions.ox_lib)
assert(listed.ox_target.description == ResourceDescriptions.ox_target)
assert(listed.ptech_resource_manager.description == ResourceDescriptions.ptech_resource_manager)
assert(listed.qbx_carwash.description == 'Paid vehicle washes')
assert(listed.base.description == nil)
assert(run('start', { 'left', 'leaf' }).ok)
order('+base,+left,+right,+leaf')
assert(not run('start', { 'bad' }).ok)
assert(not run('start', { 'cycle1' }).ok)
assert(not run('start', { 'idle', 'idle' }).ok)
assert(not run('stop', { 'qbx_core' }).ok)
assert(not run('stop', { 'ptech_resource_manager' }).ok)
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
order('')
assert(OmniteStartup.boot())
order('+right')
print('PASS: graph, settings, boot, ACE, locks, confirmation and failure handling')
