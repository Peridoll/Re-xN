local resource = GetCurrentResourceName()
local providers, serial, opened = {}, 0, false

local function close()
  if not opened then return end
  opened = false
  SetNuiFocus(false, false)
  SendNUIMessage({ type = 'close' })
end

local function invoke(provider, method, payload)
  if GetResourceState(provider.owner) ~= 'started' then
    return { error = '連携リソースが停止しています。' }
  end
  -- 関数参照は保存せず、その時点の連携リソースのexportを呼びます。
  local ok, result = pcall(function()
    return exports[provider.owner][method](nil, provider.id, payload)
  end)
  if not ok or type(result) ~= 'table' then
    return { error = '連携先から設定を取得できませんでした。' }
  end
  return result
end

local function snapshot()
  local groups = {}
  for id, provider in pairs(providers) do
    local data = invoke(provider, 'getKeyConfig')
    groups[#groups + 1] = {
      id = id, title = provider.title, token = provider.token, data = data,
    }
  end
  table.sort(groups, function(a, b) return a.id < b.id end)
  table.insert(groups, 1, {
    id = resource, title = 'KeyConfig', token = 0, data = KeyConfigShortcut.get(),
  })
  return { groups = groups }
end

local function changed()
  -- 編集中の入力は更新通知だけで上書きしません。
  if opened then SendNUIMessage({ type = 'changed' }) end
end

exports('registerProvider', function(id, title)
  local owner = GetInvokingResource()
  if not owner or id == resource or type(id) ~= 'string' or not id:match('^[%w_.%-]+$')
    or #id > 80 or type(title) ~= 'string' or #title < 1 or #title > 160 then
    return { error = '登録形式が不正です。' }
  end
  if providers[id] and providers[id].owner ~= owner then
    return { error = '同じ識別子が別のリソースに登録されています。' }
  end
  serial = serial + 1
  providers[id] = { id = id, title = title, owner = owner, token = serial }
  changed()
  return { ok = true }
end)

exports('unregisterProvider', function(id)
  if providers[id] and providers[id].owner == GetInvokingResource() then
    providers[id] = nil
    changed()
    return true
  end
  return false
end)

exports('notifyChanged', function(id)
  if providers[id] and providers[id].owner == GetInvokingResource() then changed() end
end)

local function open()
  if opened or IsPauseMenuActive() or IsNuiFocused() then return end
  local groups = snapshot().groups
  opened = true
  SetNuiFocus(true, true)
  SendNUIMessage({ type = 'open', groups = groups })
end

KeyConfigShortcut.listen(open)
RegisterCommand(Config.Command, function()
  if opened then close() else open() end
end, false)

RegisterNUICallback('close', function(_, cb) close(); cb({ ok = true }) end)
RegisterNUICallback('refresh', function(_, cb)
  if not opened then cb({ error = '画面が閉じています。' }); return end
  cb(snapshot())
end)
RegisterNUICallback('save', function(request, cb)
  if not opened or type(request) ~= 'table' then cb({ error = '画面を開き直してください。' }); return end
  if request.id == resource and request.token == 0 then
    cb(KeyConfigShortcut.save(request))
    return
  end
  local provider = providers[request.id]
  if not provider or provider.token ~= request.token then
    cb({ error = '連携先が変更されました。「再取得」で読み直してください。' }); return
  end
  cb(invoke(provider, 'setKeyConfig', {
    revision = request.revision, keys = request.keys, reset = request.reset == true,
  }))
end)

AddEventHandler('onClientResourceStop', function(stopped)
  if stopped == resource then close(); return end
  local removed = false
  for id, provider in pairs(providers) do
    if provider.owner == stopped then
      providers[id] = nil
      removed = true
    end
  end
  if removed then changed() end
end)
