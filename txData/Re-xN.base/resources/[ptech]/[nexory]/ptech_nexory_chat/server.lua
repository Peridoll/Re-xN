local event = 'ptech_nexory_chat:'
local inventoryResources = { 'ptech_pokit_core', 'ox_inventory' }
local lastRequest = {}
local itemCatalogs = {}
local managerCommands = { resource_manager = true, resourcemanager = true }
local consoleCommands = { ptech_resources_boot = true, ptech_resources_prepare = true, say = true }

RegisterCommand('create_function', function(player)
  if player < 1 then return end
  TriggerClientEvent(event .. 'openFunctionNotes', player)
end, false)

local function acceptRequest(player, action, requestId, interval)
  if player < 1 or type(requestId) ~= 'number' or requestId % 1 ~= 0 or requestId < 1 then return false end

  local now = GetGameTimer()
  local requests = lastRequest[player] or {}
  local previous = requests[action]
  if previous and now - previous >= 0 and now - previous < (interval or 350) then return false end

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

RegisterNetEvent(event .. 'requestFunctionAdmin', function(requestId)
  local player = source
  if not acceptRequest(player, 'functionAdmin', requestId, 250) then return end

  TriggerClientEvent(event .. 'functionAdmin', player, requestId, IsPlayerAceAllowed(player, 'admin'))
end)

RegisterNetEvent(event .. 'requestCommandAccess', function(requestId)
  local player = source
  if not acceptRequest(player, 'commandAccess', requestId) then return end

  local access = {}
  local permissions = 'ptech_nexory_permissions'
  local canViewManager = GetResourceState(permissions) == 'started'
    and exports[permissions]:IsAllowed(player, 'ptech.resourcemanager.view')

  for _, command in ipairs(GetRegisteredCommands()) do
    local name = command.name:lower()
    if name:match('^[%w_.+%-]+$') and not name:match('^[+%-]') then
      local ace = 'command.' .. command.name
      if consoleCommands[name] or not IsPlayerAceAllowed(player, ace) or (managerCommands[name] and not canViewManager) then
        access['/' .. name] = 'hidden'
      elseif managerCommands[name] or not IsPrincipalAceAllowed('builtin.everyone', ace) then
        access['/' .. name] = 'admin'
      end
    end
  end

  TriggerClientEvent(event .. 'commandAccess', player, requestId, access)
end)

local function readItems()
  for _, resource in ipairs(inventoryResources) do
    if GetResourceState(resource) == 'started' then
      if itemCatalogs[resource] then return itemCatalogs[resource] end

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
        return items
      end
    end
  end
end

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
end)

RegisterNetEvent(event .. 'requestStandardChatItems', function(requestId)
  local player = source
  if not acceptRequest(player, 'standardChatItems', requestId, 3000) or not canGiveItems(player) then return end

  local items = readItems()
  if items then
    TriggerLatentClientEvent(event .. 'chatArguments', player, 128000, requestId, items)
  end
end)

AddEventHandler('onResourceStop', function(resource)
  itemCatalogs[resource] = nil
end)

AddEventHandler('playerDropped', function()
  lastRequest[source] = nil
end)
