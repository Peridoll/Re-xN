local resource = GetCurrentResourceName()
local prefix = resource .. ':'
local pending = {}
local requestId = 0
local opened = false

<<<<<<< HEAD
local shortcutStorage = 'resource_manager:quick_access:v1'
local shortcutAvailable = type(IsRawKeyDown) == 'function'
local shortcutKeys, keysByCode = {}, {}
local modifierCodes = {
  [0xA0] = 0x10, [0xA1] = 0x10,
  [0xA2] = 0x11, [0xA3] = 0x11,
  [0xA4] = 0x12, [0xA5] = 0x12
}
local modifierTapMs = 200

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
if not shortcutKeys[shortcutKey] then shortcutKey = '' end
local shortcutHeld = true
local modifierPressedAt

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

local function checkModifierTap(code, pressed, justPressed)
  if justPressed and shortcutCanOpen() then modifierPressedAt = GetGameTimer() end
  if not modifierPressedAt then return end
  if not shortcutCanOpen() or GetGameTimer() - modifierPressedAt > modifierTapMs or otherInputDown(code) then
    modifierPressedAt = nil
  elseif not pressed then
    modifierPressedAt = nil
    ExecuteCommand('resource_manager')
  end
end

if shortcutAvailable then
  CreateThread(function()
    while true do
      local code = shortcutKeys[shortcutKey]
      if code then
        local pressed = IsRawKeyDown(code)
        local justPressed = pressed and not shortcutHeld
        shortcutHeld = pressed
        if modifierCodes[code] then
          checkModifierTap(code, pressed, justPressed)
        elseif justPressed and shortcutCanOpen() and not anyModifierDown() then
          ExecuteCommand('resource_manager')
        end
        Wait(0)
      else
        Wait(200)
      end
    end
  end)
end

=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
local function close()
  opened = false
  SetNuiFocus(false, false)
  SendNUIMessage({ type = 'close' })
end

RegisterNetEvent(prefix .. 'open', function()
  if source ~= 65535 then return end
  opened = true
  SetNuiFocus(true, true)
<<<<<<< HEAD
  SendNUIMessage({
    type = 'open',
    shortcut = { key = shortcutKey, keys = keysByCode, available = shortcutAvailable }
  })
=======
  SendNUIMessage({ type = 'open' })
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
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

<<<<<<< HEAD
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

  shortcutKey, shortcutHeld, modifierPressedAt = selected, true, nil
  callback({ ok = true, key = shortcutKey })
end)

=======
>>>>>>> fbeb5d0948fc7540e0fd26b0464dfc7d6da633aa
RegisterNUICallback('request', function(data, callback)
  if not opened then
    callback({ ok = false, error = '画面を開き直してください。' })
    return
  end
  requestId = requestId + 1
  local id = requestId
  pending[id] = callback
  TriggerServerEvent(prefix .. 'request', id, data.action, data.payload)
  SetTimeout(15000, function()
    if not pending[id] then return end
    pending[id] = nil
    callback({ ok = false, error = '応答がありません。稼働状態を再取得してください。' })
  end)
end)

AddEventHandler('onClientResourceStop', function(name)
  if name == resource and opened then SetNuiFocus(false, false) end
end)
