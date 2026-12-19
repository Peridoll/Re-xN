-- Simulate the NUI-to-player command path without starting FiveM.
local events, nui, executions = {}, {}, {}
local sent, result, lastMessage, keyboardLoop
local time, focused = 1000, false
local rawKeys = {}
local waypoint, teleport, riding
local registrations = {
  { name = 'resethud', resource = 'sample', arity = -1 },
  { name = 'elsewhere', resource = 'other', arity = 0 },
  { name = '+hotkey2', resource = 'sample', arity = -1 },
  { name = '-hotkey2', resource = 'other', arity = -1 }
}

function GetCurrentResourceName() return 'ptech_nexory_resource_manager' end
function GetResourceKvpString() return '左Alt' end
function RegisterNetEvent(name, handler) events[name] = handler end
function RegisterNUICallback(name, handler) nui[name] = handler end
function AddEventHandler(name, handler) events[name] = handler end
function SetNuiFocus(on) focused = on end
function SendNUIMessage(message) lastMessage = message end
function GetGameTimer() return time end
function IsNuiFocused() return focused end
function IsPauseMenuActive() return false end
function IsPlayerSwitchInProgress() return false end
function IsPlayerTeleportActive() return false end
function PlayerId() return 5 end
function PlayerPedId() return 42 end
function IsEntityDead() return false end
function IsPedInAnyVehicle() return riding end
function GetEntityHeading() return 90 end
function SetNewWaypoint(x, y) waypoint = { x, y } end
function StartPlayerTeleport(...) teleport = { ... } end
function IsDisabledControlPressed() return false end
function IsRawKeyDown(code) return rawKeys[code] == true end
function CreateThread(loop) keyboardLoop = coroutine.create(loop) end
function Wait() coroutine.yield() end
function SetTimeout() end
function GetRegisteredCommands() return registrations end
function GetResourceState() return 'started' end
function GetResourceCommands(owner)
  if owner == 'sample' then return { registrations[1], registrations[3] } end
  return {}
end
function IsAceAllowed() return true end
function ExecuteCommand(line) executions[#executions + 1] = line end
function TriggerServerEvent(event, id, action, data) sent = { event = event, id = id, action = action, data = data } end

dofile('commands.lua')
dofile('client.lua')
local prefix = 'ptech_nexory_resource_manager:'
local function open()
  source = 65535
  events[prefix .. 'open']()
end
local function request(action, payload)
  sent, result = nil, nil
  nui.request({ action = action, payload = payload }, function(reply) result = reply end)
end
local function reply(data, sender)
  source = sender or 65535
  events[prefix .. 'reply'](assert(sent).id, data)
end

open()
events['chat:addSuggestion']('/resethud', 'HUDを初期化します。')
request('commands', { name = 'sample' })
reply({ ok = true, data = { commandAccess = { sample = true }, entries = {
  { name = 'hudstyle', scope = 'server', allowed = true }
} } })
assert(#result.data == 2 and result.data[1].name == 'resethud' and result.data[2].name == 'hudstyle')
assert(result.data[1].help.description == 'HUDを初期化します。')
request('commands', { name = 'sample', all = true })
reply({ ok = true, data = { commandAccess = { sample = true, other = false }, entries = {
  { name = 'hudstyle', resource = 'sample', scope = 'server', allowed = true }
} } })
assert(#result.data == 3)
local owners = {}
for _, entry in ipairs(result.data) do
  owners[entry.name] = entry.resource
  if entry.name == 'resethud' then assert(entry.allowed) end
  if entry.name == 'elsewhere' then assert(not entry.allowed) end
end
assert(owners.resethud == 'sample' and owners.elsewhere == 'other' and owners.hudstyle == 'sample')

request('commandRun', { name = 'sample', command = 'hudstyle', scope = 'server', arguments = '"compact hud"' })
assert(sent.action == 'commandRun' and sent.data.arguments == nil)
reply({ ok = true }, 1)
assert(not result and #executions == 0)
reply({ ok = true })
assert(result.ok and executions[1] == 'hudstyle "compact hud"')

request('commandRun', { name = 'sample', command = 'resethud', scope = 'client', arguments = '' })
reply({ ok = true })
assert(result.ok and executions[2] == 'resethud')
request('commandRun', { name = 'sample', command = 'elsewhere', scope = 'client', arguments = '' })
reply({ ok = true })
assert(not result.ok and #executions == 2)

for _, invalid in ipairs({ 'compact;other', 'compact\nother' }) do
  request('commandRun', { name = 'sample', command = 'hudstyle', scope = 'server', arguments = invalid })
  assert(not sent and not result.ok and #executions == 2)
end
request('commandRun', { name = 'sample', command = 'curved', scope = 'server', arguments = '' })
reply({ ok = false, error = '操作権限がありません。' })
assert(not result.ok and #executions == 2)
request('commandRun', { name = 'sample', command = 'resethud', scope = 'client', arguments = '' })
nui.close({}, function() end)
open()
reply({ ok = true })
assert(not result.ok and #executions == 2)

local point = { x = 100, y = 200, z = 30, kind = 'interior' }
request('mapAction', { name = 'map', operation = 'mark', point = 'entry', x = 999 })
assert(sent.data.x == nil and sent.data.point == 'entry')
reply({ ok = true, data = point }, 1)
assert(not result and not waypoint)
reply({ ok = true, data = point })
assert(result.ok and waypoint[1] == 100 and waypoint[2] == 200)
request('mapAction', { name = 'map', operation = 'teleport', point = 'entry' })
reply({ ok = false, error = '権限がありません。' })
assert(not result.ok and not teleport)
riding = true
request('mapAction', { name = 'map', operation = 'teleport', point = 'entry' })
reply({ ok = true, data = point })
assert(not result.ok and not teleport)
riding = false
request('mapAction', { name = 'map', operation = 'teleport', point = 'entry' })
reply({ ok = true, data = point })
assert(result.ok and teleport[1] == 5 and teleport[4] == 31 and not teleport[7])

local function tick(elapsed)
  time = time + (elapsed or 16)
  local ok, err = coroutine.resume(keyboardLoop)
  assert(ok, err)
end

nui.close({}, function() end)
tick()
rawKeys[0xA4] = true
tick()
assert(lastMessage.type == 'shortcutPreview' and lastMessage.visible and not focused)
tick(1450)
assert(lastMessage.visible and #executions == 2)
rawKeys[0xA4] = nil
tick()
assert(executions[3] == 'resource_manager' and lastMessage.type == 'shortcutPreview' and not focused)
open()
assert(lastMessage.type == 'open' and lastMessage.viaShortcut and focused)

rawKeys[0xA4] = true
nui.close({}, function() end)
tick()
assert(lastMessage.type == 'close')
rawKeys[0xA4] = nil
tick()
assert(#executions == 3 and not focused)

rawKeys[0xA4] = true
tick()
assert(lastMessage.visible)
rawKeys[0x58] = true
tick()
assert(lastMessage.type == 'shortcutPreview' and not lastMessage.visible)
rawKeys[0x58], rawKeys[0xA4] = nil, nil
tick()
assert(#executions == 3)

rawKeys[0xA4] = true
tick()
rawKeys[0xA4] = nil
tick()
assert(executions[4] == 'resource_manager')
tick(2500)
assert(lastMessage.type == 'shortcutPreview' and not lastMessage.visible)
print('PASS: command discovery, execution, authorization, shortcut hold, release and preview cancellation')
