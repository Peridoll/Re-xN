local manager = GetCurrentResourceName()
local prefix = manager .. ':'
local startup, config = OmniteStartup, OmniteConfig
local lastRequest, busy, ready = {}, {}, {}
local bootAttempted = GetConvar('ptech_rm_boot_attempted', '0') == '1'
local booting = false
local bootError

local function can(player, action)
  return IsPlayerAceAllowed(player, 'ptech.resourcemanager.' .. action)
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

RegisterCommand('ptech_resources_boot', function(source)
  if source ~= 0 or booting or bootAttempted then return end
  booting = true
  bootAttempted = true
  SetConvar('ptech_rm_boot_attempted', '1')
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

local graph = ResourceGraph
local descriptions = ResourceDescriptions
local history, failed, pending = {}, {}, {}
local sequence, mutating = 0, false

local function record(player, name, action, ok)
  local log = history[name] or {}
  history[name] = log
  if action == 'start' or action == 'stop' then failed[name] = not ok end
  table.insert(log, 1, { time = os.time(), player = player, action = action, ok = ok })
  log[21] = nil
  print(('[ResourceManager] player=%s action=%s resource=%s success=%s'):format(player, action, name, ok))
end

local function descriptionFor(name)
  local description = GetResourceMetadata(name, 'description', 0)
  local fallback = descriptions[name]
  if not fallback then return description end
  local label = (description or ''):lower():gsub('[%s_%-]', '')
  if label == '' or label == name:lower():gsub('[%s_%-]', '') then
    return fallback
  end
  return description
end

local function listing(player)
  local resources = {}
  local nodes, names = graph.scan()
  for _, name in ipairs(names) do
    local node, row = nodes[name], startup.get(name) or {}
    local path = (GetResourcePath(name) or ''):gsub('\\', '/')
    local relative = path:match('/resources/(.+)$') or name
    node.folder = relative:match('^(.*)/[^/]+$') or ''
    node.ready = isReady(name)
    node.self = name == manager
    node.autoStart = row.autoStart == true
    node.required = row.required == true
    node.skipNext = row.skipNext == true
    node.hasConfig = config.hasSchema(name)
    node.failed = failed[name] == true
    for _, key in ipairs({ 'version', 'author' }) do
      node[key] = GetResourceMetadata(name, key, 0)
    end
    node.description = descriptionFor(name)
    resources[#resources + 1] = node
  end
  return {
    resources = resources, canOperate = can(player, 'operate'), canConfigure = can(player, 'configure'),
    bootAttempted = bootAttempted, startupError = startup.error() or bootError
  }
end

local function details(name)
  local files = {}
  for _, key in ipairs({ 'shared_script', 'client_script', 'server_script', 'ui_page', 'file' }) do
    local entries = {}
    for index = 0, GetNumResourceMetadata(name, key) - 1 do
      entries[#entries + 1] = GetResourceMetadata(name, key, index)
    end
    if #entries > 0 then files[key] = entries end
  end
  return { files = files, history = history[name] or {} }
end

local function runtime(player, data)
  local operation = data.operation
  local plan, err = graph.plan(operation, data.names)
  if not plan then return nil, err end
  -- Recompute the full set on Yes. An old confirmation cannot authorize a new target.
  if operation ~= 'start' then
    local signature = operation .. ':' .. table.concat(plan.stop, ',') .. ':' .. table.concat(plan.start, ',')
    local previous = pending[player]
    pending[player] = nil
    if not data.token then
      sequence = sequence + 1
      pending[player] = { signature = signature, token = sequence, time = GetGameTimer() }
      return { confirm = plan, token = sequence }
    end
    if not previous or previous.token ~= data.token or previous.signature ~= signature
      or GetGameTimer() - previous.time > 60000 then
      return nil, '確認期限切れ、または対象が変わりました。もう一度操作してください。'
    end
  end
  local ok
  ok, err = graph.execute(plan, function(name, step, success)
    record(player, name, step, success)
  end)
  if not ok then return nil, err end
  return listing(player)
end

local function dispatch(player, action, data)
  if action == 'list' then return listing(player) end
  if action == 'refresh' or action == 'runtime' then
    if not can(player, 'operate') then return nil, '操作権限がありません。' end
    if action == 'runtime' then return runtime(player, data) end
    if not IsPrincipalAceAllowed('resource.' .. manager, 'command.refresh') then
      return nil, 'ResourceManager に command.refresh のACE権限を設定してください。'
    end
    ExecuteCommand('refresh')
    return listing(player)
  end
  if action == 'setting' then
    if not can(player, 'configure') then return nil, '設定権限がありません。' end
    local changes, err = graph.settings(data.operation, data.names)
    if not changes then return nil, err end
    for name in pairs(changes) do record(player, name, data.operation, true) end
    return listing(player)
  end
  if not startup.validName(data.name) or GetResourceState(data.name) == 'missing' then
    return nil, 'リソースが見つかりません。'
  end
  if action == 'details' then return details(data.name) end
  if not can(player, 'configure') then return nil, '設定権限がありません。' end
  if action == 'configGet' then return config.get(data.name) end
  if action == 'configSave' then return config.save(data.name, data.revision, data.values) end
  if action == 'configReload' then return config.reload(data.name) end
  return nil, '操作が無効です。'
end

local function openForPlayer(player)
  if player == 0 or not can(player, 'view') then return end
  TriggerClientEvent(prefix .. 'open', player)
end

RegisterCommand('resource_manager', openForPlayer, false)
RegisterCommand('resourcemanager', openForPlayer, false)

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
  local mutation = action ~= 'list' and action ~= 'details' and action ~= 'configGet'
  if mutation and (booting or mutating) then
    reply(nil, '別の操作を処理中です。少し待ってから再実行してください。')
    return
  end
  local request = {}
  busy[player] = request
  lastRequest[player] = now
  if mutation then mutating = true end
  local ok, result, err = pcall(dispatch, player, action, data)
  if mutation then mutating = false end
  if busy[player] ~= request then return end
  busy[player] = nil
  if not ok then
    print(('[ResourceManager] %s: %s'):format(action, tostring(result)))
    reply(nil, 'サーバー側で操作に失敗しました。')
    return
  end
  if result and (action == 'configSave' or action == 'configReload') then
    record(player, data.name, action, true)
  end
  reply(result, err)
end)

AddEventHandler('playerDropped', function()
  pending[source] = nil
  busy[source] = nil
  lastRequest[source] = nil
end)
