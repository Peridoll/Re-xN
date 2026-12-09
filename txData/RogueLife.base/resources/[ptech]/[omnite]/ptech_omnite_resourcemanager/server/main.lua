local manager = GetCurrentResourceName()
local prefix = manager .. ':'
local startup, config = OmniteStartup, OmniteConfig
local lastRequest, busy, configBusy, ready = {}, {}, {}, {}
local bootAttempted = GetConvar('omnite_rm_boot_attempted', '0') == '1'
local booting = false
local bootError

local function can(player, action)
  return IsPlayerAceAllowed(player, 'omnite.resourcemanager.' .. action)
end

local function started(name)
  return GetResourceState(name) == 'started'
end

local function isReady(name)
  return started(name) and (GetResourceMetadata(name, 'omnite_ready_signal', 0) ~= 'yes' or ready[name] == true)
end

exports('ReportResourceReady', function()
  local name = GetInvokingResource()
  if not startup.validName(name) then return false end
  ready[name] = true
  return true
end)

AddEventHandler('onResourceStop', function(name) ready[name] = nil end)

RegisterCommand('omnite_resources_boot', function(source)
  if source ~= 0 or booting or bootAttempted then return end
  booting = true
  bootAttempted = true
  SetConvar('omnite_rm_boot_attempted', '1')
  local ok, saved, err = pcall(startup.boot)
  bootError = ok and err or (not ok and '起動設定の適用中にエラーが発生しました。' or nil)
  if not ok then print(('[ResourceManager] %s'):format(tostring(saved))) end
  if bootError then print(('[ResourceManager] %s'):format(bootError)) end
  booting = false
end, true)

AddEventHandler('playerConnecting', function(_, _, deferrals)
  local required = startup.required()
  if #required == 0 and not startup.error() then return end
  local function missing()
    for _, name in ipairs(required) do
      if not isReady(name) then return name end
    end
  end
  if not startup.error() and not booting and not missing() then return end
  deferrals.defer()
  Wait(0)
  if startup.error() then
    deferrals.done('サーバーの起動設定を確認中です。時間をおいて再接続してください。')
    return
  end
  local deadline = GetGameTimer() + 60000
  while GetGameTimer() < deadline do
    local waiting = missing()
    if not booting and not waiting then deferrals.done(); return end
    deferrals.update(('サーバーの準備を待っています (%s)'):format(waiting or '起動処理'))
    Wait(500)
  end
  deferrals.done('必須リソースの準備が終わっていません。時間をおいて再接続してください。')
end)

local function listing(player)
  local resources = {}
  local names = startup.catalog()
  for _, name in ipairs(names) do
    local row = startup.get(name)
    resources[#resources + 1] = {
      name = name,
      state = GetResourceState(name),
      ready = isReady(name),
      fixed = startup.isProtected(name),
      self = name == manager,
      locked = startup.isLocked(name),
      managed = row ~= nil,
      autoStart = row ~= nil and row.autoStart,
      required = row ~= nil and row.required,
      skipNext = row ~= nil and row.skipNext,
      hasConfig = config.hasSchema(name)
    }
  end
  return {
    resources = resources,
    canOperate = can(player, 'operate'),
    canConfigure = can(player, 'configure'),
    bootAttempted = bootAttempted,
    startupError = startup.error() or bootError
  }
end

local function runtimeAction(name, operation)
  if operation ~= 'start' and startup.isLocked(name) then return nil, 'このリソースは施錠されています。' end
  if name == manager then return nil, 'ResourceManager は server.cfg で管理します。' end
  local state = GetResourceState(name)
  if operation == 'start' and state ~= 'stopped' and state ~= 'uninitialized' then
    return nil, '現在の状態では起動できません。'
  elseif operation ~= 'start' and state ~= 'started' then
    return nil, 'リソースは稼働していません。'
  end
  local names, providers = startup.catalog()
  if operation ~= 'stop' then
    local dependencies, err = startup.dependencies(name, providers)
    if not dependencies then return nil, err end
    for _, dependency in ipairs(dependencies) do
      if not started(dependency) then return nil, ('先に %s を起動してください。'):format(dependency) end
    end
  end
  if operation ~= 'start' then
    for _, other in ipairs(names) do
      if other ~= name and started(other) then
        local dependencies = startup.dependencies(other, providers)
        for _, dependency in ipairs(dependencies or {}) do
          if dependency == name then return nil, ('稼働中の %s が依存しています。'):format(other) end
        end
      end
    end
    if not StopResource(name) then return nil, '停止できませんでした。' end
  end
  if operation ~= 'stop' and not StartResource(name) then
    return nil, '起動できませんでした。現在の稼働状態を確認してください。'
  end
  return { message = '操作が完了しました。' }
end

local operations = { start = true, stop = true, restart = true }
local function dispatch(player, action, data)
  if action == 'list' then return listing(player) end
  if action == 'refresh' then
    if not can(player, 'operate') then return nil, '操作権限がありません。' end
    if not IsPrincipalAceAllowed('resource.' .. manager, 'command.refresh') then
      return nil, 'ResourceManager に command.refresh のACE権限を設定してください。'
    end
    ExecuteCommand('refresh')
    return listing(player)
  end
  if not startup.validName(data.name) or GetResourceState(data.name) == 'missing' then
    return nil, 'リソースが見つかりません。'
  end
  if operations[action] then
    if not can(player, 'operate') then return nil, '操作権限がありません。' end
    return runtimeAction(data.name, action)
  end
  if not can(player, 'configure') then return nil, '設定権限がありません。' end
  if action == 'startup' then
    local saved, err = startup.set(data.name, data.field, data.enabled)
    if not saved then return nil, err end
    return listing(player)
  end
  if action == 'configGet' then return config.get(data.name) end
  if action == 'configSave' then return config.save(data.name, data.revision, data.values) end
  if action == 'configReload' then return config.reload(data.name) end
  return nil, '操作が無効です。'
end

RegisterCommand('resourcemanager', function(player)
  if player == 0 or not can(player, 'view') then return end
  TriggerClientEvent(prefix .. 'open', player)
end, false)

RegisterNetEvent(prefix .. 'request', function(id, action, data)
  local player = source
  if type(id) ~= 'number' or type(action) ~= 'string' or not can(player, 'view') then return end
  local function reply(result, err)
    TriggerClientEvent(prefix .. 'reply', player, id, { ok = result ~= nil, data = result, error = err })
  end
  local now = GetGameTimer()
  if busy[player] or (lastRequest[player] and now - lastRequest[player] < 150) then
    reply(nil, '操作中です。少し待って再試行してください。')
    return
  end
  data = type(data) == 'table' and data or {}
  local name = startup.validName(data.name) and data.name or nil
  local configMutation = name and (action == 'configSave' or action == 'configReload')
  if name and configBusy[name] and (configMutation or operations[action]) then
    reply(nil, 'このリソースの設定を操作中です。')
    return
  end
  local request = {}
  busy[player] = request
  lastRequest[player] = now
  if configMutation then configBusy[name] = request end
  local ok, result, err = pcall(dispatch, player, action, data)
  if configMutation then configBusy[name] = nil end
  if busy[player] ~= request then return end
  busy[player] = nil
  if not ok then
    print(('[ResourceManager] %s: %s'):format(action, tostring(result)))
    reply(nil, 'サーバー側で操作に失敗しました。')
    return
  end
  if result and action ~= 'list' and action ~= 'configGet' then
    print(('[ResourceManager] player=%d action=%s resource=%s'):format(player, action, name or '-'))
  end
  reply(result, err)
end)

AddEventHandler('playerDropped', function()
  busy[source] = nil
  lastRequest[source] = nil
end)
