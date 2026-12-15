local event = 'ptech_chat:'
local chatRequest = 0
local lastChatRequestAt
local chatItemRequest = 0

AddEventHandler(event .. 'openStandardChat', function()
  local now = GetGameTimer()
  if lastChatRequestAt and now - lastChatRequestAt < 3000 then return end
  chatRequest = chatRequest + 1
  lastChatRequestAt = now
  TriggerServerEvent(event .. 'requestChatArguments', chatRequest)
end)

AddEventHandler(event .. 'standardChatLoaded', function()
  if chatItemRequest ~= 0 then return end
  chatItemRequest = 1
  TriggerServerEvent(event .. 'requestStandardChatItems', chatItemRequest)
end)

RegisterNetEvent(event .. 'chatTargets', function(requestId, players)
  if source ~= 65535 or requestId ~= chatRequest then return end
  SendNUIMessage({ type = 'ON_PTECH_GIVEITEM_TARGETS', players = players })
end)

RegisterNetEvent(event .. 'chatArguments', function(requestId, items)
  if source ~= 65535 or chatItemRequest == 0 or requestId ~= chatItemRequest then return end
  if type(items) ~= 'table' then return end
  SendNUIMessage({ type = 'ON_PTECH_GIVEITEM_ITEMS', items = items })
end)
