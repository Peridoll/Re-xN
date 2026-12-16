local event = 'ptech_nexory_chat:'
local core = exports.ptech_nexory_core
local chatRequest = 0
local lastChatRequestAt
local chatItemRequest = 0
local lastItemRequestAt
local itemsLoaded = false

local function requestItems()
  local now = GetGameTimer()
  if itemsLoaded or (lastItemRequestAt and now - lastItemRequestAt < 3000) then return end
  chatItemRequest = chatItemRequest + 1
  lastItemRequestAt = now
  TriggerServerEvent(event .. 'requestStandardChatItems', chatItemRequest)
end

AddEventHandler('ptech_nexory_core:openChat', function()
  requestItems()
  local now = GetGameTimer()
  if lastChatRequestAt and now - lastChatRequestAt < 3000 then return end
  chatRequest = chatRequest + 1
  lastChatRequestAt = now
  TriggerServerEvent(event .. 'requestChatArguments', chatRequest)
end)

AddEventHandler('ptech_nexory_core:chatReady', function()
  itemsLoaded = false
  lastItemRequestAt = nil
  requestItems()
end)

RegisterNetEvent(event .. 'chatTargets', function(requestId, players)
  if source ~= 65535 or requestId ~= chatRequest then return end
  core:SetChatCompletion('players', players)
end)

RegisterNetEvent(event .. 'chatArguments', function(requestId, items)
  if source ~= 65535 or chatItemRequest == 0 or requestId ~= chatItemRequest then return end
  if type(items) ~= 'table' then return end
  itemsLoaded = core:SetChatCompletion('items', items)
end)
