local resource = GetCurrentResourceName()
local incidentRoutes = {
  tabletIncidentSettings = 'ptech_mediora_core:incidents:get',
  tabletIncidentSettingsSave = 'ptech_mediora_core:incidents:set',
}
local providers, routes, sessions, requests = {}, {}, {}, {}
local sequence, characterEpoch = 0, 0
local settings = { ok = false, features = {} }

local function copy(value) return json.decode(json.encode(value)) end
local function fail(message) return { ok = false, error = message } end
local function consumer()
  local owner = GetInvokingResource()
  return owner and Config.Consumers[owner] and owner or nil
end

local function refreshSettings()
  local epoch = characterEpoch
  local ok, result = pcall(lib.callback.await, 'ptech_mediora_core:settings:get', false)
  if epoch ~= characterEpoch then return fail('キャラクターが切り替わりました。') end
  if ok and type(result) == 'table' and result.ok then
    settings = result
    TriggerEvent('ptech_mediora_core:settingsChanged', copy(settings))
    return copy(settings)
  end
  return ok and type(result) == 'table' and result or fail('共通設定を取得できません。')
end

local function policy()
  for owner, provider in pairs(providers) do
    if GetResourceState(owner) == 'started' and provider.entry then return copy(provider.entry) end
  end
end

local function capabilities()
  local result = refreshSettings()
  if not result.ok then return result end
  result.routes = {}
  for route, descriptor in pairs(routes) do
    if GetResourceState(descriptor.owner) == 'started' then result.routes[route] = true end
  end
  result.entry = policy()
  return result
end

local function removeProvider(owner, silent)
  providers[owner] = nil
  for route, descriptor in pairs(routes) do
    if descriptor.owner == owner then routes[route] = nil end
  end
  if not silent then TriggerEvent('ptech_mediora_core:providersChanged') end
end

exports('registerProvider', function(definition)
  local owner = GetInvokingResource()
  if not owner or type(definition) ~= 'table' or type(definition.routes) ~= 'table'
      or type(definition.export) ~= 'string' or not definition.export:match('^[%w_]+$') then return false end
  if definition.entry ~= nil and (type(definition.entry) ~= 'table' or type(definition.entry.item) ~= 'string'
      or definition.entry.item == '') then return false end
  for route, descriptor in pairs(definition.routes) do
    if type(route) ~= 'string' or type(descriptor) ~= 'table' or (routes[route] and routes[route].owner ~= owner)
        or route == 'tabletCapabilities' or route == 'tabletProgressTheme' or incidentRoutes[route] then return false end
  end
  for other, provider in pairs(providers) do
    if other ~= owner and provider.entry and definition.entry then return false end
  end
  removeProvider(owner, true)
  providers[owner] = copy(definition)
  for route, descriptor in pairs(definition.routes) do
    routes[route] = { owner = owner, export = definition.export, mutation = descriptor.mutation == true }
  end
  TriggerEvent('ptech_mediora_core:providersChanged')
  return true
end)
exports('getEntryPolicy', policy)
exports('getSettings', function() return copy(settings) end)
exports('getPreference', function(feature, key)
  local definition = Config.Features[feature]
  local fallback = definition and definition.settings[key]
  local live = settings.features and settings.features[feature]
  return live and live.settings[key] and live.settings[key].value or fallback and fallback.default
end)
exports('getFeatureDefaults', function(name)
  return Config.Features[name] and copy(Config.Features[name]) or nil
end)

exports('openSession', function()
  local owner = consumer()
  if not owner then return nil end
  sequence = sequence + 1
  local token = ('%s:%d:%d'):format(resource, GetGameTimer(), sequence)
  sessions[owner] = token
  return token
end)
exports('closeSession', function(token)
  local owner = consumer()
  if owner and sessions[owner] == token then sessions[owner] = nil; return true end
  return false
end)

local function current(record)
  return record and record.epoch == characterEpoch and sessions[record.owner] == record.session
    and GetResourceState(record.owner) == 'started'
end
exports('isRequestCurrent', function(id)
  local record, owner = requests[id], GetInvokingResource()
  return record and (record.owner == owner or record.provider == owner) and current(record) or false
end)
exports('handoff', function(id, phase)
  local record = requests[id]
  if not record or GetInvokingResource() ~= record.provider or not current(record) then return false end
  if phase ~= 'begin' and phase ~= 'success' and phase ~= 'failed' then return false end
  TriggerEvent('ptech_mediora_core:handoff', record.owner, record.session, phase)
  return true
end)

local function execute(record, payload)
  if incidentRoutes[record.route] then return lib.callback.await(incidentRoutes[record.route], false, payload) end
  if record.route == 'tabletCapabilities' then return capabilities() end
  if record.route == 'tabletProgressTheme' then
    local epoch = characterEpoch
    local result = lib.callback.await('ptech_mediora_core:settings:set', false, {
      feature = 'progress', key = 'theme', value = payload.theme, revision = payload.revision,
    })
    if epoch ~= characterEpoch then return fail('キャラクターが切り替わりました。') end
    if type(result) == 'table' and result.ok then
      settings = result
      TriggerEvent('ptech_mediora_core:settingsChanged', copy(settings))
      result.theme = result.features.progress.settings.theme.value
    end
    return result
  end
  local descriptor = routes[record.route]
  if not descriptor or descriptor.owner ~= record.provider or GetResourceState(descriptor.owner) ~= 'started' then
    return fail('接続先の機能が停止しています。')
  end
  local target = exports[descriptor.owner]
  return target[descriptor.export](target, record.route, payload, record.id)
end

exports('beginRequest', function(route, payload, session)
  local owner = consumer()
  if not owner or type(session) ~= 'string' or sessions[owner] ~= session or type(route) ~= 'string' or type(payload) ~= 'table' then return nil, 'closed' end
  local builtin = route == 'tabletCapabilities' or route == 'tabletProgressTheme' or incidentRoutes[route] ~= nil
  local descriptor = routes[route]
  if not builtin and (not descriptor or GetResourceState(descriptor.owner) ~= 'started') then return nil, '接続先の機能が停止しています。' end
  local mutation = route == 'tabletProgressTheme' or route == 'tabletIncidentSettingsSave' or (descriptor and descriptor.mutation)
  local copied, data = pcall(copy, payload)
  if not copied then return nil, '操作内容を読み込めません。' end
  local count = 0
  for id, old in pairs(requests) do
    if old.owner == owner then
      if old.mutation and old.route == route and mutation then return nil, '前回の操作結果を確認してから、もう一度お試しください。' end
      if not old.mutation and old.status == 'complete' and GetGameTimer() - old.finishedAt > 60000 then
        requests[id] = nil
      else count = count + 1 end
    end
  end
  if count >= Config.MaxRequests then return nil, '未確認の操作が多いため、新しい操作を開始できません。' end
  sequence = sequence + 1
  local id = ('request:%d:%d'):format(GetGameTimer(), sequence)
  local record = {
    id = id, route = route, owner = owner, provider = descriptor and descriptor.owner,
    session = session, epoch = characterEpoch, status = 'pending', mutation = mutation == true,
  }
  requests[id] = record
  -- このスレッドはCore v2に属する。Tabletの停止で受け付け済み業務を再送・取り消ししない。
  CreateThread(function()
    local ok, result = pcall(execute, record, data)
    if record.epoch ~= characterEpoch or requests[id] ~= record then return end
    record.finishedAt = GetGameTimer()
    if not ok or type(result) ~= 'table' then
      record.status = record.mutation and 'uncertain' or 'complete'
      record.result = fail('処理結果を確認できません。一覧や管理者に確認してください。')
      print(('[%s] %s failed: %s'):format(resource, route, tostring(result)))
    else
      record.status = record.mutation and result.uncertain == true and 'uncertain' or 'complete'
      record.result = result
    end
    TriggerEvent('ptech_mediora_core:requestsChanged', owner)
  end)
  SetTimeout(Config.RequestTimeoutMs, function()
    if requests[id] == record and record.status == 'pending' then
      record.status = record.mutation and 'uncertain' or 'complete'
      record.finishedAt = GetGameTimer()
      record.result = fail('処理結果の確認に時間がかかっています。再送せず、結果を確認してください。')
      TriggerEvent('ptech_mediora_core:requestsChanged', owner)
    end
  end)
  return id
end)

exports('getRequest', function(id)
  local record = requests[id]
  if not record or record.owner ~= consumer() then return nil end
  return { id = id, status = record.status, result = record.result and copy(record.result) }
end)
exports('getRecoveries', function()
  local owner, result = consumer(), {}
  if not owner then return result end
  for id, record in pairs(requests) do
    if record.owner == owner and record.mutation then
      result[#result + 1] = { id = id, status = record.status, ok = record.result and record.result.ok == true }
    end
  end
  return result
end)
exports('acknowledgeRequest', function(id)
  local record = requests[id]
  if not record or record.owner ~= consumer() or record.status ~= 'complete' then return false end
  requests[id] = nil
  return true
end)

AddEventHandler('onResourceStop', function(name)
  if providers[name] then removeProvider(name) end
  sessions[name] = nil
end)
AddEventHandler('QBCore:Client:OnPlayerUnload', function()
  characterEpoch = characterEpoch + 1
  sessions, requests, settings = {}, {}, { ok = false, features = {} }
  TriggerEvent('ptech_mediora_core:settingsChanged', copy(settings))
end)
AddEventHandler('QBCore:Client:OnPlayerLoaded', function() CreateThread(refreshSettings) end)
RegisterNetEvent('ptech_mediora_core:featuresChanged', function() CreateThread(refreshSettings) end)
CreateThread(function()
  Wait(0)
  TriggerEvent('ptech_mediora_core:registrationRequested')
  refreshSettings()
end)
