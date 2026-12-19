local event = 'ptech_nexory_chat:'
local resource = GetCurrentResourceName()
local pagerInstance = GetGameTimer()
local pagerSequence = 0
local pagerLoaded = false
local pagerSession
local pagerFocused = false
local lastAccessRequestAt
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

local function requestTargets()
  local now = GetGameTimer()
  if lastChatRequestAt and now - lastChatRequestAt < 3000 then return end
  chatRequest = chatRequest + 1
  lastChatRequestAt = now
  TriggerServerEvent(event .. 'requestChatArguments', chatRequest)
end

local function closePager()
  pagerSession = nil
  if pagerFocused then SetNuiFocus(false, false) end
  pagerFocused = false
end

local function requestCommandAccess(session, requestId)
  local now = GetGameTimer()
  local elapsed = lastAccessRequestAt and now - lastAccessRequestAt
  if elapsed and elapsed >= 0 and elapsed < 500 then
    SetTimeout(500 - elapsed, function()
      if pagerSession == session then requestCommandAccess(session, requestId) end
    end)
    return
  end
  lastAccessRequestAt = now
  TriggerServerEvent(event .. 'requestCommandAccess', requestId)
end

exports('OpenCommandPager', function(control, suggestions)
  if GetInvokingResource() ~= 'ptech_nexory_core' or not pagerLoaded then return false end
  if pagerSession then return true end

  pagerSequence = pagerSequence + 1
  local session = ('%d:%d'):format(pagerInstance, pagerSequence)
  pagerSession = session
  SendNUIMessage({ type = 'ON_NEXORY_PAGER_OPEN', session = session, suggestions = suggestions })
  requestCommandAccess(session, pagerSequence)
  requestItems()
  requestTargets()

  CreateThread(function()
    while pagerSession == session and IsControlPressed(0, control) do Wait(0) end
    if pagerSession ~= session then return end
    if IsNuiFocused() then
      closePager()
      SendNUIMessage({ type = 'ON_NEXORY_PAGER_CLOSE' })
      return
    end
    SetNuiFocus(true, false)
    pagerFocused = true
    SendNUIMessage({ type = 'ON_NEXORY_PAGER_FOCUS', session = session })
  end)
  return true
end)

RegisterNuiCallback('pagerLoaded', function(_, cb)
  pagerLoaded = true
  requestItems()
  cb({ ok = true })
end)

RegisterNuiCallback('chatResult', function(data, cb)
  if not pagerSession or type(data) ~= 'table' or data.pagerSession ~= pagerSession then
    cb({ ok = false })
    return
  end

  closePager()
  if not data.canceled and type(data.message) == 'string' and data.message:match('^/[%w_.+%-]+%f[%s%z]') then
    ExecuteCommand(data.message:sub(2))
  end
  cb({ ok = true })
end)

AddEventHandler('ptech_nexory_core:chatSuggestions', function(message)
  if pagerSession then SendNUIMessage(message) end
end)

AddEventHandler('onResourceStop', function(name)
  if name == resource then closePager() end
end)

RegisterNetEvent(event .. 'chatTargets', function(requestId, players)
  if source ~= 65535 or requestId ~= chatRequest then return end
  SendNUIMessage({ type = 'ON_PTECH_GIVEITEM_TARGETS', players = players })
end)

RegisterNetEvent(event .. 'openFunctionNotes', function()
  if source ~= 65535 then return end
  if NexoryFunctionNotes then
    NexoryFunctionNotes.open()
  else
    TriggerEvent('chat:addMessage', { args = { 'NEXORY COMMAND', 'メモ帳が読み込まれていません。リソースを再読み込みしてください。' } })
  end
end)

RegisterNetEvent(event .. 'commandAccess', function(requestId, access)
  if source ~= 65535 or not pagerSession or requestId ~= pagerSequence or type(access) ~= 'table' then return end
  SendNUIMessage({ type = 'ON_NEXORY_PAGER_ACCESS', session = pagerSession, access = access })
end)

RegisterNetEvent(event .. 'chatArguments', function(requestId, items)
  if source ~= 65535 or chatItemRequest == 0 or requestId ~= chatItemRequest then return end
  if type(items) ~= 'table' then return end
  itemsLoaded = true
  SendNUIMessage({ type = 'ON_PTECH_GIVEITEM_ITEMS', items = items })
end)
