local Definitions = {}
local metadataKey = 'pockit_items'
local callbackName = 'ptech_pokit_core:getItemDefinitions'
local vectors = {
  vector2 = true, vector3 = true, vector4 = true, quaternion = true,
}

local function copyData(value, seen)
  local kind = type(value)
  if kind == 'string' or kind == 'boolean' or vectors[kind] then return value end
  if kind == 'number' and value > -math.huge and value < math.huge then return value end
  assert(kind == 'table' and not seen[value], 'Use only values that can be sent to clients, without cyclic tables')

  seen[value] = true
  local copy = {}
  for key, entry in pairs(value) do
    assert(type(key) == 'string' or type(key) == 'number', 'Use string or number table keys')
    copy[key] = copyData(entry, seen)
  end
  seen[value] = nil
  return copy
end

local function read(owner, path)
  assert(type(path) == 'string' and path:match('^[%w_./%-]+%.lua$') and
    path:sub(1, 1) ~= '/' and not path:find('..', 1, true), 'Use a resource-relative .lua path')
  local source = assert(LoadResourceFile(owner, path), 'Definition file could not be read')
  local env = { vec = vec, vec2 = vec2, vec3 = vec3, vec4 = vec4, vector2 = vector2, vector3 = vector3, vector4 = vector4, quat = quat, joaat = joaat, pairs = pairs }
  local chunk = assert(load(source, ('@@%s/%s'):format(owner, path), 't', env))
  local data = chunk()
  assert(type(data) == 'table', 'Definition file must return a table')
  return copyData(data, {})
end

local function registeredFiles()
  local owners = {}
  for index = 0, GetNumResources() - 1 do
    local owner = GetResourceByFindIndex(index)
    if owner and GetNumResourceMetadata(owner, metadataKey) > 0 then owners[#owners + 1] = owner end
  end
  table.sort(owners)
  return owners
end

local function report(location, message)
  print(('[Pokit] アイテム定義 %s: %s'):format(location, tostring(message)))
end

local function validItem(name, item)
  return type(name) == 'string' and name:match('^[a-z0-9_%-]+$') and type(item) == 'table' and
    type(item.label) == 'string' and item.label ~= '' and
    (item.weight == nil or type(item.weight) == 'number' and item.weight >= 0) and
    (item.client == nil or type(item.client) == 'table' and
      (item.client.image == nil or type(item.client.image) == 'string') and
      (item.client.originalImage == nil or type(item.client.originalImage) == 'string') and
      (item.client.export == nil or type(item.client.export) == 'string' and item.client.export:match('^[%w_%-]+%.[%w_%-]+$'))) and
    (item.server == nil or type(item.server) == 'table' and
      (item.server.export == nil or type(item.server.export) == 'string' and item.server.export:match('^[%w_%-]+%.[%w_%-]+$')))
end

local function mergeWeapons(result, data, location)
  if type(data) ~= 'table' then
    report(location, 'weaponStorage must be a table')
    return
  end

  for _, group in ipairs({ 'defaults', 'throwables' }) do
    if data[group] ~= nil then
      if type(data[group]) ~= 'table' then
        report(location, group .. ' must be a table')
      elseif result[group] then
        report(location, 'Duplicate weapon defaults: ' .. group)
      else
        result[group] = data[group]
      end
    end
  end

  if type(data.weapons) ~= 'table' then return end
  for name, fields in pairs(data.weapons) do
    if type(name) ~= 'string' or type(fields) ~= 'table' then
      report(location, 'Invalid weapon definition')
    elseif result.weapons[name] then
      report(location, 'Duplicate weapon definition: ' .. name)
    else
      result.weapons[name] = fields
    end
  end
end

function Definitions.collect(baseItems, baseWeapons)
  local owners = { cash = 'ox_inventory' }
  local result = { items = {}, owners = owners, catalogs = {}, weaponStorage = { weapons = {} } }
  for name in pairs(baseItems) do owners[name:lower()] = 'ox_inventory' end
  for _, entries in pairs(baseWeapons) do
    for name in pairs(entries) do owners[name:lower()] = 'ox_inventory' end
  end

  for _, owner in ipairs(registeredFiles()) do
    local catalogPath = GetResourceMetadata(owner, 'pockit_catalog', 0)
    if catalogPath and catalogPath ~= '' then
      local ok, catalog = pcall(read, owner, catalogPath)
      if ok then
        result.catalogs[owner] = catalog
      else
        report(('%s/%s'):format(owner, catalogPath), catalog)
      end
    end

    for index = 0, GetNumResourceMetadata(owner, metadataKey) - 1 do
      local path = GetResourceMetadata(owner, metadataKey, index)
      local location = ('%s/%s'):format(owner, path or '?')
      local ok, data = pcall(read, owner, path)
      if not ok then
        report(location, data)
      else
        local items = data
        if data.items ~= nil or data.weaponStorage ~= nil then items = data.items or {} end
        if type(items) ~= 'table' then
          report(location, 'items must be a table')
        else
          for name, item in pairs(items) do
            if not validItem(name, item) then
              report(location, 'Invalid item definition: ' .. tostring(name))
            elseif owners[name] then
              report(location, ('Duplicate item ID %s (already defined by %s)'):format(name, owners[name]))
            else
              owners[name] = owner
              result.items[name] = item
            end
          end
        end
        if data.weaponStorage ~= nil then mergeWeapons(result.weaponStorage, data.weaponStorage, location) end
      end
    end
  end
  return result
end

function Definitions.clientItem(item)
  if not item.consume and item.server and item.server.export then item.consume = 1 end
  local clientItem = copyData(item, {})
  clientItem.server = nil
  return clientItem
end

function Definitions.load(isServer, baseItems, baseWeapons, clientSnapshot)
  if not isServer then
    local snapshot = clientSnapshot or lib.callback.await(callbackName, false)
    return assert(type(snapshot) == 'table' and snapshot.items and snapshot.weaponStorage and snapshot,
      'Could not receive Pokit item definitions')
  end

  local snapshot = Definitions.collect(baseItems, baseWeapons)
  clientSnapshot = { items = {}, weaponStorage = copyData(snapshot.weaponStorage, {}) }
  for name, item in pairs(snapshot.items) do
    clientSnapshot.items[name] = Definitions.clientItem(item)
  end
  lib.callback.register(callbackName, function() return clientSnapshot end)
  return snapshot, clientSnapshot
end

return Definitions
