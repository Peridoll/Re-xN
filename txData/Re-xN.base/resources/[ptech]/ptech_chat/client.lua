local event = 'ptech_chat:'
local browserReady = false
local isOpen = false
local session = 0
local awaitingCommands = false
local chatRequest = 0
local lastChatRequestAt
local publishedGiveItemChoices = false
local shortcutStorage = 'chat:open:v1'
local shortcutAvailable = type(IsRawKeyDown) == 'function'
local shortcutCodes = {}
local shortcutOptions = {}

local function addShortcutOption(key, code)
  shortcutCodes[key] = code
  shortcutOptions[#shortcutOptions + 1] = key
end

for number = 1, 12 do addShortcutOption('F' .. number, 111 + number) end
for code = 65, 90 do addShortcutOption(string.char(code), code) end
for code = 48, 57 do addShortcutOption(string.char(code), code) end
for number = 0, 9 do addShortcutOption('NUMPAD ' .. number, 96 + number) end

local storedShortcut = GetResourceKvpString(shortcutStorage)
local shortcut = shortcutCodes[storedShortcut] and storedShortcut or ''
local shortcutHeld = true

local function getLocalCommands()
  local commands = {}
  for _, command in ipairs(GetRegisteredCommands()) do
    if command.name ~= 'chatcmd' and command.name:match('^[%w_.%-]+$') then
      commands[#commands + 1] = command.name
    end
  end
  return commands
end

local function close()
  if not isOpen then return end
  isOpen = false
  SetNuiFocus(false, false)
  SendNUIMessage({ type = 'close' })
end

local function open()
  if not browserReady or isOpen or IsNuiFocused() or IsPauseMenuActive() or IsPlayerSwitchInProgress() then return end

  isOpen = true
  session = session + 1
  awaitingCommands = true
  local openedSession = session
  SetNuiFocus(true, true)
  SendNUIMessage({
    type = 'open',
    session = session,
    commands = getLocalCommands(),
    shortcut = { key = shortcut, options = shortcutOptions, available = shortcutAvailable }
  })
  TriggerServerEvent(event .. 'requestCommands', session)
  SetTimeout(450, function()
    if isOpen and session == openedSession and awaitingCommands then
      TriggerServerEvent(event .. 'requestCommands', openedSession)
    end
  end)
end

RegisterCommand('chatcmd', open, false)

AddEventHandler(event .. 'openStandardChat', function()
  local now = GetGameTimer()
  if lastChatRequestAt and now - lastChatRequestAt < 3000 then return end
  chatRequest = chatRequest + 1
  lastChatRequestAt = now
  TriggerServerEvent(event .. 'requestChatArguments', chatRequest)
end)

RegisterNetEvent(event .. 'chatArguments', function(requestId, players, items, inventory)
  if source ~= 65535 or requestId ~= chatRequest then return end

  if not players then
    if publishedGiveItemChoices then TriggerEvent('chat:removeSuggestion', '/giveitem') end
    publishedGiveItemChoices = false
    return
  end

  local definitions
  local imagePath
  if inventory == 'ptech_pokit_core' or inventory == 'ox_inventory' then
    local ok, result = pcall(function() return exports[inventory]:Items() end)
    if ok and type(result) == 'table' then definitions = result end
    imagePath = inventory == 'ptech_pokit_core'
      and 'nui://ptech_pokit_core/lib/ox_inventory/web/images'
      or GetConvar('inventory:imagepath', 'nui://ox_inventory/web/images')
  end

  local names = {}
  for _, item in ipairs(items) do
    names[#names + 1] = item.name
    local definition = definitions and definitions[item.name]
    local image = definition and definition.client and definition.client.image
    item.image = type(image) == 'string' and image or (imagePath and imagePath .. '/' .. item.name .. '.png')
  end

  publishedGiveItemChoices = true
  TriggerEvent('chat:addSuggestions', { {
    name = '/giveitem',
    ptechArguments = { players, names, { '1' } },
    ptechItems = items
  } })
end)

if shortcutAvailable then
  CreateThread(function()
    while true do
      local code = shortcutCodes[shortcut]
      if code then
        local pressed = IsRawKeyDown(code)
        local justPressed = pressed and not shortcutHeld
        shortcutHeld = pressed
        if justPressed and not IsRawKeyDown(0x10) and not IsRawKeyDown(0x11) and not IsRawKeyDown(0x12)
          and not IsRawKeyDown(0x5B) and not IsRawKeyDown(0x5C) then
          open()
        end
        Wait(0)
      else
        Wait(200)
      end
    end
  end)
end

RegisterNuiCallback('ready', function(_, reply)
  browserReady = true
  reply({ ok = true })
end)

RegisterNuiCallback('close', function(data, reply)
  if type(data) == 'table' and data.session == session then close() end
  reply({ ok = true })
end)

RegisterNuiCallback('saveShortcut', function(data, reply)
  if not isOpen or type(data) ~= 'table' or data.session ~= session then
    reply({ ok = false })
    return
  end

  local selected = data.key
  if selected ~= '' and (type(selected) ~= 'string' or not shortcutCodes[selected] or not shortcutAvailable) then
    reply({ ok = false })
    return
  end

  local ok, stored = pcall(function()
    SetResourceKvp(shortcutStorage, selected)
    return GetResourceKvpString(shortcutStorage)
  end)
  if not ok or stored ~= selected then
    reply({ ok = false })
    return
  end

  shortcut = selected
  shortcutHeld = true
  reply({ ok = true, key = shortcut })
end)

RegisterNuiCallback('items', function(data, reply)
  local allowed = isOpen and type(data) == 'table' and data.session == session
  if allowed then TriggerServerEvent(event .. 'requestItems', session) end
  reply({ ok = allowed })
end)

RegisterNuiCallback('execute', function(data, reply)
  if not isOpen or type(data) ~= 'table' or data.session ~= session or type(data.command) ~= 'string' then
    reply({ ok = false })
    return
  end

  local command = data.command:match('^%s*/?([^%s].-)%s*$')
  if not command or #command > 512 or command:find('[%c;]') or not command:match('^[%w_+%.%-]') then
    reply({ ok = false })
    return
  end

  close()
  reply({ ok = true })
  ExecuteCommand(command)
end)

RegisterNetEvent(event .. 'commands', function(requestId, commands, canGive)
  if source ~= 65535 or not isOpen or requestId ~= session then return end
  awaitingCommands = false
  SendNUIMessage({ type = 'commands', session = session, commands = commands, canGive = canGive })
end)

RegisterNetEvent(event .. 'items', function(requestId, items, reason)
  if source ~= 65535 or not isOpen or requestId ~= session then return end
  SendNUIMessage({ type = 'items', session = session, items = items, reason = reason })
end)

AddEventHandler('onClientResourceStop', function(resource)
  if resource == GetCurrentResourceName() then close() end
end)
