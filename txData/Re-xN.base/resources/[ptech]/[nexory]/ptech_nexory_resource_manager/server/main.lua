local manager = GetCurrentResourceName()
local prefix = manager .. ':'
local startup, config = OmniteStartup, OmniteConfig
local lastRequest, busy, ready = {}, {}, {}
local bootAttempted = GetConvar('ptech_rm_boot_attempted', '0') == '1'
local booting = false
local bootError
local permissionsResource = 'ptech_nexory_permissions'
local permissionPrefix = 'ptech.resourcemanager.'
local listingActions = {
  permissionPrefix .. 'start', permissionPrefix .. 'stop', permissionPrefix .. 'restart',
  permissionPrefix .. 'startup', permissionPrefix .. 'refresh'
}
local runtimeActions = { start = true, stop = true, restart = true }
local restrictedStartupActions = { lock = true, unlock = true, require = true, optional = true }

local function can(player, action, name)
  return GetResourceState(permissionsResource) == 'started'
    and exports[permissionsResource]:IsAllowed(player, permissionPrefix .. action, name)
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

RegisterCommand('ptech_resources_prepare', function(source, names)
  if source ~= 0 or booting or bootAttempted then return end
  local ok, err = startup.prepare(names)
  if not ok then print(('[ResourceManager] %s'):format(err)) end
end, true)

RegisterCommand('ptech_resources_boot', function(source)
  if source ~= 0 or booting or bootAttempted then return end
  booting = true
  bootAttempted = true
  SetConvar('ptech_rm_boot_attempted', '1')
  local ok, saved, err = pcall(startup.boot, function(selected)
    TriggerEvent(prefix .. 'bootSelection', selected)
  end)
  bootError = ok and err or (not ok and '起動設定の適用中にエラーが発生しました。' or nil)
  if not ok then print(('[ResourceManager] %s'):format(tostring(saved))) end
  if bootError then print(('[ResourceManager] %s'):format(bootError)) end
  booting = false
end, true)

AddEventHandler('playerConnecting', function(_, _, deferrals)
  if not startup.reload() then return end
  local required = startup.required()
  if #required == 0 then return end
  local function missing()
    for _, name in ipairs(required) do
      if not isReady(name) then return name end
    end
  end
  if not booting and not missing() then return end
  deferrals.defer()
  Wait(0)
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
local maps = ResourceManagerMaps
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

local function listing(player)
  startup.reload()
  local resources = {}
  local catalog = descriptions.read()
  local nodes, names = graph.scan()
  local access = exports[permissionsResource]:GetAccess(player, listingActions, names)
  for _, name in ipairs(names) do
    local node, row = nodes[name], startup.get(name) or {}
    local grants = access.resources[name]
    node.permissions = {
      start = grants[permissionPrefix .. 'start'], stop = grants[permissionPrefix .. 'stop'],
      restart = grants[permissionPrefix .. 'restart'], startup = grants[permissionPrefix .. 'startup']
    }
    local path = (GetResourcePath(name) or ''):gsub('\\', '/')
    local relative = path:match('/resources/(.+)$') or name
    node.folder = relative:match('^(.*)/[^/]+$') or ''
    node.ready = isReady(name)
    node.self = name == manager
    node.fixedStartup = startup.isFixedStartup(name)
    node.startupLocked = row.locked == true
    node.autoStart = row.autoStart == true
    node.required = row.required == true
    node.skipNext = row.skipNext == true
    node.hasConfig = config.hasSchema(name)
    node.failed = failed[name] == true
    for _, key in ipairs({ 'version', 'author' }) do
      node[key] = GetResourceMetadata(name, key, 0)
    end
    node.description = catalog[name]
    resources[#resources + 1] = node
  end
  return {
    resources = resources, canRefresh = access.global[permissionPrefix .. 'refresh'],
    bootAttempted = bootAttempted, startupError = startup.error() or bootError, startupUnavailable = startup.error() ~= nil,
    startupRevision = startup.revision()
  }
end

local function details(player, name, refresh)
  local files = {}
  for _, key in ipairs({ 'shared_script', 'client_script', 'server_script', 'ui_page', 'file' }) do
    local entries = {}
    for index = 0, GetNumResourceMetadata(name, key) - 1 do
      entries[#entries + 1] = GetResourceMetadata(name, key, index)
    end
    if #entries > 0 then files[key] = entries end
  end
  local catalog, err = descriptions.read()
  return {
    files = files, history = history[name] or {},
    name = name, description = catalog[name] or '', descriptionError = err,
    canEditDescription = can(player, 'configure', name) and not err,
    map = maps.read(player, name, refresh)
  }
end

local function runtime(player, data)
  local operation = data.operation
  if not runtimeActions[operation] then return nil, '操作が無効です。' end
  local plan, err = graph.plan(operation, data.names, function(name)
    return can(player, operation, name)
  end)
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
  if action == 'startupStatus' then
    startup.reload()
    return { startupRevision = startup.revision() }
  end
  if action == 'runtime' then return runtime(player, data) end
  if action == 'refresh' then
    if not can(player, 'refresh') then return nil, 'リソースを再スキャンする権限がありません。' end
    if not IsPrincipalAceAllowed('resource.' .. manager, 'command.refresh') then
      return nil, 'ResourceManager に command.refresh のACE権限を設定してください。'
    end
    ExecuteCommand('refresh')
    maps.clear()
    return listing(player)
  end
  if action == 'setting' then
    local permission = restrictedStartupActions[data.operation] and 'configure' or 'startup'
    local changes, err, code = graph.settings(data.operation, data.names, data.startupRevision, function(name)
      return can(player, permission, name)
    end)
    if not changes then return nil, err, code end
    for name in pairs(changes) do record(player, name, data.operation, true) end
    return listing(player)
  end
  if not startup.validName(data.name) or GetResourceState(data.name) == 'missing' then
    return nil, 'リソースが見つかりません。'
  end
  if action == 'commands' then
    local all = data.all == true
    local names = all and startup.catalog() or { data.name }
    local permission = permissionPrefix .. 'command'
    local access = exports[permissionsResource]:GetAccess(player, { permission }, names)
    local allowed = {}
    for name, grants in pairs(access.resources) do allowed[name] = grants[permission] end
    return ResourceManagerCommands.list(player, data.name, allowed, all)
  end
  if action == 'commandRun' then
    if not can(player, 'command', data.name) then return nil, 'コマンドの実行権限がありません。' end
    return ResourceManagerCommands.authorize(player, data.name, data.command, data.scope)
  end
  if action == 'details' then return details(player, data.name, data.refresh == true) end
  if action == 'mapAction' then return maps.destination(player, data.name, data.operation, data.point) end
  if not can(player, 'configure', data.name) then return nil, '設定権限がありません。' end
  if action == 'descriptionSave' then
    local saved, err, code = descriptions.save(data.name, data.description, data.expectedDescription)
    if not saved then return nil, err, code end
    return details(player, data.name)
  end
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
  if type(id) ~= 'number' or type(action) ~= 'string' then return end
  local function reply(result, err, code)
    TriggerClientEvent(prefix .. 'reply', player, id, { ok = result ~= nil, data = result, error = err, code = code })
  end
  if not can(player, 'view') then
    reply(nil, 'ResourceManager の閲覧権限がありません。')
    return
  end
  local now = GetGameTimer()
  if busy[player] or (lastRequest[player] and now - lastRequest[player] < 150) then
    reply(nil, '操作中です。少し待って再試行してください。')
    return
  end
  data = type(data) == 'table' and data or {}
  local mutation = action ~= 'list' and action ~= 'startupStatus' and action ~= 'details' and action ~= 'configGet'
    and action ~= 'commands' and action ~= 'commandRun' and action ~= 'mapAction'
  if mutation and (booting or mutating) then
    reply(nil, '別の操作を処理中です。少し待ってから再実行してください。')
    return
  end
  local request = {}
  busy[player] = request
  lastRequest[player] = now
  if mutation then mutating = true end
  local ok, result, err, code = pcall(dispatch, player, action, data)
  if mutation then mutating = false end
  if busy[player] ~= request then return end
  busy[player] = nil
  if not ok then
    print(('[ResourceManager] %s: %s'):format(action, tostring(result)))
    reply(nil, 'サーバー側で操作に失敗しました。')
    return
  end
  if result and (action == 'configSave' or action == 'configReload' or action == 'descriptionSave') then
    record(player, data.name, action, true)
  end
  reply(result, err, code)
end)

AddEventHandler('playerDropped', function()
  pending[source] = nil
  busy[source] = nil
  lastRequest[source] = nil
end)
