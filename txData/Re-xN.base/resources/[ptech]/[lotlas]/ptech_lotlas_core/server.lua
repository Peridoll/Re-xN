local propertyPrefix = 'property:'

local function isIdentifier(value, maxLength)
  return type(value) == 'string' and #value <= maxLength and value:match('^[a-z0-9][a-z0-9_-]*$') ~= nil
end

local function isCoordinate(value)
  return type(value) == 'number' and value > -math.huge and value < math.huge
end

local function normalizeProperty(id, property)
  if type(property) ~= 'table' or type(property.label) ~= 'string' or not isIdentifier(property.kind, 32) then
    return nil
  end

  local label = property.label:match('^%s*(.-)%s*$')
  if label == '' or #label > 160 or label:find('%c') or not utf8.len(label) then return nil end

  local coords = property.coords
  local coordsType = type(coords)
  if coordsType ~= 'table' and coordsType ~= 'vector3' and coordsType ~= 'vector4' then return nil end
  if not isCoordinate(coords.x) or not isCoordinate(coords.y) or not isCoordinate(coords.z) then return nil end

  return {
    id = id,
    label = label,
    kind = property.kind,
    coords = { x = coords.x, y = coords.y, z = coords.z },
  }
end

local function getProperty(id)
  if not isIdentifier(id, 64) then return nil, 'invalid_id' end

  local stored = GetResourceKvpString(propertyPrefix .. id)
  if not stored then return nil, 'not_found' end

  local ok, decoded = pcall(json.decode, stored)
  if not ok or type(decoded) ~= 'table' or decoded.id ~= id then return nil, 'storage_error' end

  local property = normalizeProperty(id, decoded)
  if not property then return nil, 'storage_error' end
  return property
end

local function saveProperty(id, data, update)
  if not isIdentifier(id, 64) then return nil, 'invalid_id' end

  local property = normalizeProperty(id, data)
  if not property then return nil, 'invalid_property' end

  local existing, reason = getProperty(id)
  if not existing and reason ~= 'not_found' then return nil, reason end
  if update and not existing then return nil, 'not_found' end
  if not update and existing then return nil, 'already_exists' end

  local key = propertyPrefix .. id
  local encoded = json.encode(property)
  SetResourceKvp(key, encoded)
  if GetResourceKvpString(key) ~= encoded then return nil, 'storage_error' end

  return property
end

local function listProperties()
  local handle = StartFindKvp(propertyPrefix)
  if handle == -1 then return {} end

  local ids = {}
  while true do
    local key = FindKvp(handle)
    if not key then break end
    ids[#ids + 1] = key:sub(#propertyPrefix + 1)
  end
  EndFindKvp(handle)
  table.sort(ids)

  local properties = {}
  for index, id in ipairs(ids) do
    local property = getProperty(id)
    if not property then return nil, 'storage_error' end
    properties[index] = property
  end
  return properties
end

exports('GetProperty', getProperty)
exports('ListProperties', listProperties)
exports('RegisterProperty', function(id, data)
  return saveProperty(id, data, false)
end)
exports('UpdateProperty', function(id, data)
  return saveProperty(id, data, true)
end)
