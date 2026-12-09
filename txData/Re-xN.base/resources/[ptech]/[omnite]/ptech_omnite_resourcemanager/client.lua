local resource = GetCurrentResourceName()
local prefix = resource .. ':'
local pending = {}
local requestId = 0
local opened = false

local function close()
  opened = false
  SetNuiFocus(false, false)
  SendNUIMessage({ type = 'close' })
end

RegisterNetEvent(prefix .. 'open', function()
  if source ~= 65535 then return end
  opened = true
  SetNuiFocus(true, true)
  SendNUIMessage({ type = 'open' })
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
