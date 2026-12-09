local event = 'ptech_omnite_chatcommand:'
local browserReady = false
local isOpen = false
local session = 0
local awaitingCommands = false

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

RegisterCommand('chatcmd', function()
  if not browserReady or isOpen or IsNuiFocused() or IsPauseMenuActive() then return end

  isOpen = true
  session = session + 1
  awaitingCommands = true
  local openedSession = session
  SetNuiFocus(true, true)
  SendNUIMessage({ type = 'open', session = session, commands = getLocalCommands() })
  TriggerServerEvent(event .. 'requestCommands', session)
  SetTimeout(450, function()
    if isOpen and session == openedSession and awaitingCommands then
      TriggerServerEvent(event .. 'requestCommands', openedSession)
    end
  end)
end, false)

RegisterKeyMapping('chatcmd', 'ChatCommand を開く', 'keyboard', 'F7')

RegisterNuiCallback('ready', function(_, reply)
  browserReady = true
  reply({ ok = true })
end)

RegisterNuiCallback('close', function(data, reply)
  if type(data) == 'table' and data.session == session then close() end
  reply({ ok = true })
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
