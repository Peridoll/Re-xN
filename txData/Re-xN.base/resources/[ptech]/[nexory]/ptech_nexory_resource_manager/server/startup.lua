local manager = GetCurrentResourceName()
local filename = 'startup.json'
local defaultFilename = 'startup.defaults.json'
local state, storageError, loadedFile, loadedContents
local revision = 0
local fixedStartup = { [manager] = true, monitor = true }

for name in GetConvar('ptech_rm_fixed_startup', ''):gmatch('%S+') do
  fixedStartup[name] = true
end

local protected = {
  [manager] = true,
  ptech_nexory_permissions = true,
  oxmysql = true,
  ox_inventory = true,
  qbx_core = true,
  ptech_mediora_core = true,
  ptech_pokit_core = true,
  ptech_robelle_core = true,
  ptech_aimrk_core = true,
  ptech_torvia_core = true,
  ptech_nexory_core = true
}

local renamedResources = {
  ptech_chat = 'ptech_nexory_chat',
  ptech_keyconfig = 'ptech_nexory_keyconfig',
  ptech_resource_manager = 'ptech_nexory_resource_manager',
  ptech_soundmixer = 'ptech_nexory_soundmixer',
  ptech_mediora_core_v2 = 'ptech_mediora_core',
  ptech_motive_core = 'ptech_torvia_core'
}

OmniteStartup = {}
local startup = OmniteStartup

function startup.validName(name)
  return type(name) == 'string' and name:match('^[%w_.%-]+$') ~= nil and #name <= 128
end

local function readFiles()
  local active = LoadResourceFile(manager, filename)
  return active, active or LoadResourceFile(manager, defaultFilename)
end

function startup.reload()
  local active, raw = readFiles()
  if state and active == loadedFile and raw == loadedContents then return not storageError, storageError end
  if state then revision = revision + 1 end
  loadedFile, loadedContents, storageError = active, raw, nil
  if not raw then
    state = { version = 1, resources = {} }
    return true
  end

  local ok, decoded = pcall(json.decode, raw)
  if ok and type(decoded) == 'table' and decoded.version == 1 and type(decoded.resources) == 'table' then
    for name, settings in pairs(decoded.resources) do
      if not startup.validName(name) or type(settings) ~= 'table'
        or type(settings.autoStart) ~= 'boolean' or type(settings.required) ~= 'boolean'
        or type(settings.skipNext) ~= 'boolean' or type(settings.locked) ~= 'boolean'
        or (settings.required and (not settings.autoStart or settings.skipNext)) then
        ok = false
        break
      end
    end
    if ok and decoded.order ~= nil then
      if type(decoded.order) ~= 'table' then
        ok = false
      else
        local seen = {}
        for index, name in pairs(decoded.order) do
          if type(index) ~= 'number' or index % 1 ~= 0 or index < 1 or index > #decoded.order
            or not startup.validName(name) or seen[name] then
            ok = false
            break
          end
          seen[name] = true
        end
      end
    end
    if ok then
      for previousName, currentName in pairs(renamedResources) do
        decoded.resources[currentName] = decoded.resources[currentName] or decoded.resources[previousName]
        decoded.resources[previousName] = nil
      end
      state = decoded
      return true
    end
  end

  state = state or { version = 1, resources = {} }
  storageError = 'startup.json を読み込めません。内容を確認してください。'
  print(('[ResourceManager] %s'):format(storageError))
  return nil, storageError
end

startup.reload()

function startup.revision()
  return revision
end

function startup.conflict()
  return nil, 'startup.json が外部で変更されました。右上の「更新」を押してから、もう一度操作してください。',
    'startup_changed'
end

local function save(resources)
  if storageError then return nil, storageError end
  local nextState = {}
  for key, value in pairs(state) do nextState[key] = value end
  nextState.resources = resources
  local encoded = json.encode(nextState)
  local previous, contents = readFiles()
  if previous ~= loadedFile or contents ~= loadedContents then
    return startup.conflict()
  end
  if previous and not SaveResourceFile(manager, 'startup.backup.json', previous, #previous) then
    return nil, '起動設定のバックアップを保存できませんでした。'
  end
  local current, currentContents = readFiles()
  if current ~= previous or currentContents ~= contents then return startup.conflict() end
  if not SaveResourceFile(manager, filename, encoded, #encoded) then
    return nil, '起動設定を保存できませんでした。'
  end
  loadedFile, loadedContents = encoded, encoded
  state = nextState
  return true
end

function startup.get(name)
  return state.resources[name]
end

function startup.isProtected(name)
  return protected[name] == true
end

function startup.isFixedStartup(name)
  return fixedStartup[name] == true
end

function startup.isLocked(name)
  local row = startup.get(name)
  return startup.isProtected(name) or (row ~= nil and row.locked)
end

function startup.error()
  return storageError
end

function startup.catalog()
  local names, providers = {}, {}
  for index = 0, GetNumResources() - 1 do
    local name = GetResourceByFindIndex(index)
    if startup.validName(name) then
      names[#names + 1] = name
      for entry = 0, GetNumResourceMetadata(name, 'provide') - 1 do
        local alias = GetResourceMetadata(name, 'provide', entry)
        if startup.validName(alias) and alias ~= name then
          providers[alias] = providers[alias] or {}
          table.insert(providers[alias], name)
        end
      end
    end
  end
  table.sort(names)
  return names, providers
end

-- Keep the usable edges even when one alias is ambiguous.
function startup.dependencies(name, providers)
  local dependencies, seen, problem = {}, {}, nil
  local function add(declared)
    if not startup.validName(declared) then return end
    local matches = providers[declared]
    if matches and #matches > 1 then
      problem = ('%s の提供元が複数あります。'):format(declared)
    end
    for _, dep in ipairs(matches or { declared }) do
      if not seen[dep] and not (dep == name and matches) then
        seen[dep] = true
        dependencies[#dependencies + 1] = dep
      end
    end
  end
  for index = 0, GetNumResourceMetadata(name, 'dependency') - 1 do
    add(GetResourceMetadata(name, 'dependency', index))
  end
  for _, kind in ipairs({ 'shared_script', 'client_script', 'server_script' }) do
    for index = 0, GetNumResourceMetadata(name, kind) - 1 do
      local dep = (GetResourceMetadata(name, kind, index) or ''):match('^@([^/]+)/')
      if dep and dep ~= name then add(dep) end
    end
  end
  table.sort(dependencies)
  return dependencies, problem
end

function startup.saveChanges(changes)
  if type(changes) ~= 'table' or next(changes) == nil then return nil, '保存する起動設定がありません。' end
  local names = startup.catalog()
  local known = {}
  for _, name in ipairs(names) do known[name] = true end
  local resources = {}
  for key, value in pairs(state.resources) do resources[key] = value end

  local fields = { autoStart = true, required = true, skipNext = true, locked = true }
  for name, patch in pairs(changes) do
    if not known[name] or name == manager or type(patch) ~= 'table' or next(patch) == nil then
      return nil, '起動設定の対象が不正です。'
    end
    local old = startup.get(name) or {}
    local row = {
      autoStart = old.autoStart == true,
      required = old.required == true,
      skipNext = old.skipNext == true,
      locked = old.locked == true
    }
    for key, value in pairs(old) do row[key] = value end
    for field, enabled in pairs(patch) do
      if not fields[field] or type(enabled) ~= 'boolean'
        or (field == 'locked' and startup.isProtected(name))
        or (field ~= 'locked' and startup.isFixedStartup(name)) then
        return nil, ('%s の起動設定が不正です。'):format(name)
      end
      row[field] = enabled
    end
    if (row.required and not row.autoStart) or (row.skipNext and (row.required or not row.autoStart)) then
      return nil, ('%s の自動起動・参加前必須・次回OFFの組み合わせを確認してください。'):format(name)
    end
    resources[name] = row
  end
  return save(resources)
end

local function bootPlan(names, providers, requested)
  local booted, failed, visiting = {}, {}, {}
  local pending = {}
  for _, name in ipairs(names) do pending[name] = true end
  local ordered = {}
  for _, storedName in ipairs(state.order or {}) do
    local name = renamedResources[storedName] or storedName
    if pending[name] then
      ordered[#ordered + 1], pending[name] = name, nil
    end
  end
  for _, name in ipairs(names) do
    if pending[name] then ordered[#ordered + 1] = name end
  end

  local function start(name)
    if booted[name] then return true end
    if failed[name] then return nil, failed[name] end
    if visiting[name] then return nil, ('循環依存があります (%s)。'):format(name) end
    local row = startup.get(name)
    if row and row.skipNext and not startup.isFixedStartup(name) then
      return nil, ('%s は次回OFFに予約されています。'):format(name)
    end
    if GetResourceState(name) == 'started' then
      booted[name] = true
      return true
    end
    if startup.isFixedStartup(name) or not row or not row.autoStart then
      return nil, ('依存先 %s が停止中です。自動起動を設定してください。'):format(name)
    end
    visiting[name] = true
    local dependencies, problem = startup.dependencies(name, providers)
    if not problem then
      for _, dependency in ipairs(dependencies) do
        local ok
        ok, problem = start(dependency)
        if not ok then break end
      end
    end
    visiting[name] = nil
    if not problem and (StartResource(name) or GetResourceState(name) == 'started') then
      booted[name] = true
      return true
    end
    failed[name] = problem or ('%s を起動できませんでした。'):format(name)
    return nil, failed[name]
  end

  for _, name in ipairs(ordered) do
    local row = (not requested or requested[name]) and startup.get(name)
    if row and row.autoStart and not row.skipNext and not startup.isFixedStartup(name) then
      local ok, problem = start(name)
      if not ok then print(('[ResourceManager] %s: %s'):format(name, problem)) end
    elseif row and row.skipNext and GetResourceState(name) == 'started' then
      print(('[ResourceManager] %s は先に起動済みです。server.cfg の個別・一括起動を確認してください。'):format(name))
    end
  end
end

function startup.prepare(roots)
  local ok, err = startup.reload()
  if not ok then return nil, err end
  local requested = {}
  for _, name in ipairs(roots) do
    if not startup.validName(name) then return nil, '先行起動のリソース名が不正です。' end
    requested[name] = true
  end
  local names, providers = startup.catalog()
  bootPlan(names, providers, requested)
  return true
end

function startup.boot(publishSelection)
  local ok, err = startup.reload()
  if publishSelection then
    local selected = {}
    for name, row in pairs(ok and state.resources or {}) do
      if row.autoStart and not row.skipNext then selected[name] = true end
    end
    publishSelection(selected)
  end
  if not ok then return nil, err end
  local names, providers = startup.catalog()
  bootPlan(names, providers)
  local resources, changed = {}, false
  for name, row in pairs(state.resources) do
    if row.skipNext and not startup.isFixedStartup(name)
      and GetResourceState(name) ~= 'started' and GetResourceState(name) ~= 'missing' then
      local nextRow = {}
      for key, value in pairs(row) do nextRow[key] = value end
      nextRow.skipNext = false
      resources[name] = nextRow
      changed = true
    else
      resources[name] = row
    end
  end
  if changed then return save(resources) end
  return true
end

function startup.required()
  local names = {}
  for name, row in pairs(state.resources) do
    if row.required and not startup.isFixedStartup(name) then names[#names + 1] = name end
  end
  table.sort(names)
  return names
end
