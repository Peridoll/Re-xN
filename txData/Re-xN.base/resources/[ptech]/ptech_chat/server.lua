local event = 'ptech_chat:'
local inventoryResources = { 'ptech_pokit_core', 'ox_inventory' }
local lastRequest = {}
local itemCatalogs = {}

local function acceptRequest(player, action, requestId)
  if player < 1 or type(requestId) ~= 'number' or requestId % 1 ~= 0 or requestId < 1 then return false end

  local now = GetGameTimer()
  local requests = lastRequest[player] or {}
  local previous = requests[action]
  if previous and now - previous >= 0 and now - previous < 350 then return false end

  requests[action] = now
  lastRequest[player] = requests
  return true
end

local function canGiveItems(player)
  if not IsPlayerAceAllowed(player, 'command.giveitem') then return false end

  for _, command in ipairs(GetRegisteredCommands()) do
    if command.name:lower() == 'giveitem' then return true end
  end
  return false
end

local function readItems()
  for _, resource in ipairs(inventoryResources) do
    if GetResourceState(resource) == 'started' then
      if itemCatalogs[resource] then return itemCatalogs[resource], resource end

      local ok, definitions = pcall(function() return exports[resource]:Items() end)
      if ok and type(definitions) == 'table' and next(definitions) then
        local items = {}
        for name, item in pairs(definitions) do
          if type(name) == 'string' and name:match('^[%w_.%-]+$') and type(item) == 'table' then
            items[#items + 1] = { name = name, label = type(item.label) == 'string' and item.label or name }
          end
        end
        table.sort(items, function(left, right) return left.name < right.name end)
        itemCatalogs[resource] = items
        return items, resource
      end
    end
  end
end

RegisterNetEvent(event .. 'requestCommands', function(requestId)
  local player = source
  if not acceptRequest(player, 'commands', requestId) then return end

  local commands = {}
  for _, command in ipairs(GetRegisteredCommands()) do
    if command.name:match('^[%w_.%-]+$') and IsPlayerAceAllowed(player, 'command.' .. command.name) then
      commands[#commands + 1] = command.name
    end
  end

  TriggerClientEvent(event .. 'commands', player, requestId, commands, canGiveItems(player))
end)

RegisterNetEvent(event .. 'requestItems', function(requestId)
  local player = source
  if not acceptRequest(player, 'items', requestId) then return end

  if not canGiveItems(player) then
    TriggerClientEvent(event .. 'items', player, requestId, false, 'denied')
    return
  end

  local items = readItems()
  if items then
    TriggerLatentClientEvent(event .. 'items', player, 128000, requestId, items)
  else
    TriggerClientEvent(event .. 'items', player, requestId, false, 'unavailable')
  end
end)

RegisterNetEvent(event .. 'requestChatArguments', function(requestId)
  local player = source
  if not acceptRequest(player, 'chatArguments', requestId) then return end
  if not canGiveItems(player) then
    TriggerClientEvent(event .. 'chatTargets', player, requestId, false)
    return
  end

  local targets = {}
  for _, id in ipairs(GetPlayers()) do
    if tonumber(id) ~= player then targets[#targets + 1] = tostring(id) end
  end
  table.sort(targets, function(left, right) return tonumber(left) < tonumber(right) end)
  table.insert(targets, 1, tostring(player))

  TriggerClientEvent(event .. 'chatTargets', player, requestId, targets)
  local items, inventory = readItems()
  TriggerLatentClientEvent(event .. 'chatArguments', player, 128000, requestId, items or {}, inventory)
end)

AddEventHandler('onResourceStop', function(resource)
  itemCatalogs[resource] = nil
end)

AddEventHandler('playerDropped', function()
  lastRequest[source] = nil
end)
