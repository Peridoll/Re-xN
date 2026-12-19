local resource = GetCurrentResourceName()
local prefix = resource .. ':'
local pending = {}
local requestId = 0
local opened = false
local viewSession = 0
local commands = ResourceManagerCommands
local commandHelp = {}

local shortcutStorage = 'resource_manager:quick_access:v1'
local shortcutAvailable = type(IsRawKeyDown) == 'function'
local shortcutKeys, keysByCode = {}, {}
local modifierCodes = {
  [0xA0] = 0x10, [0xA1] = 0x10,
  [0xA2] = 0x11, [0xA3] = 0x11,
  [0xA4] = 0x12, [0xA5] = 0x12
}
local shortcutOpenTimeout = 2400

local function addShortcutKey(name, code)
  shortcutKeys[name] = code
  keysByCode[tostring(code)] = name
end

for number = 1, 24 do addShortcutKey('F' .. number, 111 + number) end
for code = 65, 90 do addShortcutKey(string.char(code), code) end
for code = 48, 57 do addShortcutKey(string.char(code), code) end
for number = 0, 9 do addShortcutKey('NUMPAD' .. number, 96 + number) end
for name, code in pairs({
  BACKSPACE = 8, TAB = 9, CLEAR = 12, ENTER = 13, SPACE = 32,
  ['PAGE UP'] = 33, ['PAGE DOWN'] = 34, END = 35, HOME = 36,
  LEFT = 37, UP = 38, RIGHT = 39, DOWN = 40, INSERT = 45, DELETE = 46,
  ['NUMPAD *'] = 106, ['NUMPAD +'] = 107, ['NUMPAD SEPARATOR'] = 108,
  ['NUMPAD -'] = 109, ['NUMPAD .'] = 110, ['NUMPAD /'] = 111,
  ['左Shift'] = 0xA0, ['右Shift'] = 0xA1, ['左Ctrl'] = 0xA2, ['右Ctrl'] = 0xA3,
  ['左Alt'] = 0xA4, ['右Alt'] = 0xA5,
  ['OEM 1'] = 0xBA, ['OEM PLUS'] = 0xBB, ['OEM COMMA'] = 0xBC,
  ['OEM MINUS'] = 0xBD, ['OEM PERIOD'] = 0xBE, ['OEM 2'] = 0xBF,
  ['OEM 3'] = 0xC0, ['OEM 4'] = 0xDB, ['OEM 5'] = 0xDC,
  ['OEM 6'] = 0xDD, ['OEM 7'] = 0xDE, ['OEM 8'] = 0xDF, ['OEM 102'] = 0xE2
}) do
  addShortcutKey(name, code)
end

local shortcutKey = GetResourceKvpString(shortcutStorage)
if shortcutKey == nil and type(GetExternalKvpString) == 'function' then
  shortcutKey = GetExternalKvpString('ptech_resource_manager', shortcutStorage)
end
if not shortcutKeys[shortcutKey] then shortcutKey = '' end
local shortcutHeld = true
local shortcutPreview = false
local shortcutRequestedAt

local function shortcutCanOpen()
  return not opened and not IsNuiFocused() and not IsPauseMenuActive() and not IsPlayerSwitchInProgress()
end

local function anyModifierDown()
  if IsRawKeyDown(0x10) or IsRawKeyDown(0x11) or IsRawKeyDown(0x12)
    or IsRawKeyDown(0x5B) or IsRawKeyDown(0x5C) then return true end
  for code in pairs(modifierCodes) do
    if IsRawKeyDown(code) then return true end
  end
  return false
end

local function otherInputDown(code)
  -- The generic modifier code may be reported alongside its left/right code.
  local generic = modifierCodes[code]
  for key = 1, 0xFE do
    if key ~= code and key ~= generic and IsRawKeyDown(key) then return true end
  end
  return IsDisabledControlPressed(0, 24) or IsDisabledControlPressed(0, 25)
    or IsDisabledControlPressed(0, 237) or IsDisabledControlPressed(0, 238)
end

local function previewShortcut(visible)
  if shortcutPreview == visible then return end
  shortcutPreview = visible
  SendNUIMessage({ type = 'shortcutPreview', visible = visible })
end

local function pollShortcut(code)
  local pressed = IsRawKeyDown(code)
  local justPressed = pressed and not shortcutHeld
  shortcutHeld = pressed
  if opened then return end

  if shortcutRequestedAt then
    if not shortcutCanOpen() or GetGameTimer() - shortcutRequestedAt >= shortcutOpenTimeout then
      shortcutRequestedAt = nil
      previewShortcut(false)
    end
    return
  end

  if not justPressed and not shortcutPreview then return end
  local shortcutConflict
  if modifierCodes[code] then shortcutConflict = otherInputDown(code)
  else shortcutConflict = anyModifierDown() end
  if not shortcutCanOpen() or shortcutConflict then
    previewShortcut(false)
  elseif justPressed then
    previewShortcut(true)
  elseif shortcutPreview and not pressed then
    shortcutRequestedAt = GetGameTimer()
    ExecuteCommand('resource_manager')
  end
end

if shortcutAvailable then
  CreateThread(function()
    while true do
      local code = shortcutKeys[shortcutKey]
      if code then
        pollShortcut(code)
        Wait(0)
      else
        Wait(200)
      end
    end
  end)
end

local function close()
  viewSession = viewSession + 1
  opened = false
  shortcutHeld = true
  shortcutRequestedAt = nil
  previewShortcut(false)
  SetNuiFocus(false, false)
  SendNUIMessage({ type = 'close' })
end

RegisterNetEvent(prefix .. 'open', function()
  if source ~= 65535 then return end
  local viaShortcut = shortcutRequestedAt ~= nil
  shortcutRequestedAt = nil
  shortcutPreview = false
  opened = true
  SetNuiFocus(true, true)
  SendNUIMessage({
    type = 'open',
    viaShortcut = viaShortcut,
    shortcut = { key = shortcutKey, keys = keysByCode, available = shortcutAvailable }
  })
end)

RegisterNetEvent(prefix .. 'reply', function(id, result)
  if source ~= 65535 then return end
  local callback = pending[id]
  if callback then
    pending[id] = nil
    callback(result)
  end
end)

RegisterNUICallback('close', function(_, callback)
  close()
  callback({ ok = true })
end)

RegisterNUICallback('saveShortcut', function(data, callback)
  if not opened then
    callback({ ok = false, error = '画面を開き直してください。' })
    return
  end
  local selected = type(data) == 'table' and data.key
  if selected ~= '' and (type(selected) ~= 'string' or not shortcutKeys[selected]) then
    callback({ ok = false, error = '割り当て可能なキーを押してください。' })
    return
  end
  if selected ~= '' and not shortcutAvailable then
    callback({ ok = false, error = 'このFiveMクライアントではショートカットを使えません。' })
    return
  end

  local ok, stored = pcall(function()
    SetResourceKvp(shortcutStorage, selected)
    return GetResourceKvpString(shortcutStorage)
  end)
  if not ok or stored ~= selected then
    callback({ ok = false, error = 'キー設定を保存できませんでした。' })
    return
  end

  shortcutKey, shortcutHeld = selected, true
  callback({ ok = true, key = shortcutKey })
end)

local function sendRequest(action, payload, callback)
  requestId = requestId + 1
  local id = requestId
  pending[id] = callback
  TriggerServerEvent(prefix .. 'request', id, action, payload)
  SetTimeout(15000, function()
    if not pending[id] then return end
    pending[id] = nil
    callback({ ok = false, error = '応答がありません。稼働状態を再取得してください。' })
  end)
end

local function addCommandHelp(name, description, params)
  if type(name) ~= 'string' then return end
  name = name:gsub('^/', '')
  if not commands.validName(name) then return end
  if (type(description) ~= 'string' or description == '') and (type(params) ~= 'table' or #params == 0) then return end
  commandHelp[name:lower()] = {
    description = type(description) == 'string' and description or nil,
    params = type(params) == 'table' and #params > 0 and params or nil
  }
end

AddEventHandler('chat:addSuggestion', addCommandHelp)
AddEventHandler('chat:addSuggestions', function(suggestions)
  if type(suggestions) ~= 'table' then return end
  for _, suggestion in ipairs(suggestions) do
    if type(suggestion) == 'table' then addCommandHelp(suggestion.name, suggestion.help, suggestion.params) end
  end
end)
AddEventHandler('chat:removeSuggestion', function(name)
  if type(name) == 'string' then commandHelp[name:gsub('^/', ''):lower()] = nil end
end)

local function mergeCommands(name, all, result)
  local data = result.data
  local localEntries, localNames = {}, {}
  local help = data.help or {}
  local access = data.commandAccess or {}
  for _, entry in ipairs(commands.listed(not all and name or nil)) do
    local key = entry.name:lower()
    if type(entry.resource) == 'string' and GetResourceState(entry.resource) == 'started' then
      localEntries[#localEntries + 1] = {
        name = entry.name, resource = entry.resource, scope = 'client', arity = entry.arity,
        help = (help[entry.resource] or {})[key] or commandHelp[key],
        allowed = access[entry.resource] == true and IsAceAllowed('command.' .. entry.name)
      }
      localNames[key] = true
    end
  end
  for _, entry in ipairs(data.entries or {}) do
    if not localNames[entry.name:lower()] then
      entry.help = entry.help or commandHelp[entry.name:lower()]
      localEntries[#localEntries + 1] = entry
    end
  end
  return { ok = true, data = localEntries }
end

local function commandRun(data, callback)
  local arguments = data.arguments
  if not commands.validName(data.command) or (data.scope ~= 'server' and data.scope ~= 'client')
    or type(arguments) ~= 'string' or #arguments > 768 or arguments:find('[%c;]') then
    return callback({ ok = false, error = 'コマンド名か引数が無効です。' })
  end
  local current = viewSession
  sendRequest('commandRun', { name = data.name, command = data.command, scope = data.scope }, function(result)
    if not result.ok then return callback(result) end
    if not opened or viewSession ~= current then
      return callback({ ok = false, error = '画面を開き直してください。' })
    end
    local registered = commands.find(data.command)
    if data.scope == 'client' then
      if not registered or registered.resource ~= data.name or not IsAceAllowed('command.' .. registered.name) then
        return callback({ ok = false, error = 'コマンドが見つからないか、実行権限がありません。' })
      end
    elseif registered then
      return callback({ ok = false, error = 'クライアント側に同名コマンドがあります。' })
    end
    local line = data.command .. (arguments == '' and '' or ' ' .. arguments)
    local ok = pcall(ExecuteCommand, line)
    callback({ ok = ok, data = ok and true or nil, error = not ok and 'コマンドを送信できませんでした。' or nil })
  end)
end

local function useMapPoint(data, callback)
  local current = viewSession
  sendRequest('mapAction', { name = data.name, operation = data.operation, point = data.point }, function(result)
    if not result.ok then return callback(result) end
    if not opened or viewSession ~= current then
      return callback({ ok = false, error = '画面を開き直してください。' })
    end
    local point = result.data
    if data.operation == 'mark' then
      SetNewWaypoint(point.x, point.y)
    else
      local player = PlayerId()
      local ped = PlayerPedId()
      if IsPlayerTeleportActive() or IsPlayerSwitchInProgress() or IsEntityDead(ped) then
        return callback({ ok = false, error = '今はテレポートできません。' })
      end
      if IsPedInAnyVehicle(ped, false) then
        return callback({ ok = false, error = '車両から降りてテレポートしてください。' })
      end
      local z = point.kind == 'interior' and point.z + 1.0 or point.z
      StartPlayerTeleport(player, point.x, point.y, z, GetEntityHeading(ped), false, point.kind == 'nearby', true)
    end
    callback({ ok = true, data = true })
  end)
end

RegisterNUICallback('request', function(data, callback)
  if not opened then
    callback({ ok = false, error = '画面を開き直してください。' })
    return
  end
  local payload = type(data.payload) == 'table' and data.payload or {}
  if data.action == 'commandRun' then return commandRun(payload, callback) end
  if data.action == 'mapAction' then return useMapPoint(payload, callback) end
  sendRequest(data.action, payload, function(result)
    if data.action == 'commands' and result.ok then result = mergeCommands(payload.name, payload.all == true, result) end
    callback(result)
  end)
end)

AddEventHandler('onClientResourceStop', function(name)
  if name == resource and opened then SetNuiFocus(false, false) end
end)
