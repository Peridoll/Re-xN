local prefix = 'pokit_wardrobe:'
local opened = false
local actions = {
  state = 'appState',
  catalog = 'appCatalog',
  save = 'appSave',
  import = 'appImport',
  delete = 'appDelete',
  pack = 'appPack',
  link = 'link',
  apply = 'apply',
  saveWorn = 'save',
}

local function setOpen(value)
  opened = value
  SetNuiFocus(value, value)
  SendNUIMessage({ type = value and 'open' or 'close' })
end

RegisterNUICallback('close', function(_, reply)
  setOpen(false)
  reply({ ok = true })
end)

RegisterNUICallback('ready', function(_, reply)
  reply({ opened = opened })
end)

RegisterNUICallback('request', function(data, reply)
  local action = type(data) == 'table' and actions[data.action]
  if not opened or not action then
    reply({ error = '操作できませんでした。' })
    return
  end
  if data.action == 'apply' then setOpen(false) end
  local called, result, message = pcall(lib.callback.await, prefix .. action, 300, data.payload)
  if data.action == 'apply' then
    lib.notify({
      type = called and result and 'success' or 'error',
      description = called and message or '着替えを完了できませんでした。',
    })
  end
  if called and result then
    reply(type(result) == 'table' and result or { ok = true, message = message })
  else
    reply({ error = called and message or '処理できませんでした。もう一度お試しください。' })
  end
end)

local function toggle()
  setOpen(not opened)
end

RegisterCommand('robellewardrobe', toggle, false)
RegisterCommand('pokitwardrobe', toggle, false)

AddEventHandler('onResourceStop', function(resource)
  if resource == GetCurrentResourceName() and opened then SetNuiFocus(false, false) end
end)
