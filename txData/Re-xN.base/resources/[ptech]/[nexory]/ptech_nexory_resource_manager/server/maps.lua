local manager = GetCurrentResourceName()

ResourceManagerMaps = {}
local maps = ResourceManagerMaps

local function validCoordinate(value)
  return type(value) == 'number' and math.abs(value) <= 100000
end

local function configuredPoints(name)
  local raw = LoadResourceFile(manager, 'map-locations.json')
  if not raw then return nil end
  local ok, config = pcall(json.decode, (raw:gsub('^\239\187\191', '')))
  if not ok or type(config) ~= 'table' then return nil, 'map-locations.json を読み込めません。' end
  local rows = config[name]
  if rows == nil then return nil end
  if type(rows) ~= 'table' or not rows[1] or #rows > 256 then
    return nil, 'map-locations.json の座標を確認してください。'
  end
  local points = {}
  for index, row in ipairs(rows) do
    if type(row) ~= 'table' or not validCoordinate(row.x) or not validCoordinate(row.y) or not validCoordinate(row.z)
      or (row.label ~= nil and (type(row.label) ~= 'string' or #row.label > 256 or not utf8.len(row.label))) then
      return nil, 'map-locations.json の座標または名前を確認してください。'
    end
    points[#points + 1] = {
      x = row.x, y = row.y, z = row.z, label = row.label or ('地点 %d'):format(index), kind = 'registered'
    }
  end
  return points
end

function maps.clear()
  pcall(function() exports[manager]:ClearMapLocations() end)
end

function maps.read(player, name, refresh)
  local configured, configError = configuredPoints(name)
  local found = {}
  if not configured then
    local ok, decoded = pcall(function()
      return json.decode(exports[manager]:ScanMapLocations(name, refresh == true))
    end)
    if ok and type(decoded) == 'table' then found = decoded end
    if not found.foundMap and not found.incomplete and GetResourceMetadata(name, 'this_is_a_map', 0) == nil then
      return nil
    end
    if not ok then found.incomplete = true end
  end
  local points = configured or found.locations or {}
  for _, point in ipairs(points) do
    point.id = ('%s:%.6f:%.6f:%.6f'):format(point.kind, point.x, point.y, point.z)
  end
  return {
    locations = points,
    warning = configError or (found.incomplete and '一部のマップファイルを確認できませんでした。')
      or ((found.unreadable or 0) > 0 and '読み取れないマップファイルがあります。'),
    canTeleport = IsPlayerAceAllowed(player, 'command.tp'),
    running = GetResourceState(name) == 'started'
  }
end

function maps.destination(player, name, operation, id)
  if (operation ~= 'mark' and operation ~= 'teleport') or type(id) ~= 'string' or #id > 128 then
    return nil, '地図操作が無効です。'
  end
  if operation == 'teleport' then
    if not IsPlayerAceAllowed(player, 'command.tp') then return nil, 'テレポート権限がありません。' end
    if GetResourceState(name) ~= 'started' then return nil, 'マップを起動してからテレポートしてください。' end
  end
  local map = maps.read(player, name)
  for _, point in ipairs(map and map.locations or {}) do
    if point.id == id then return point end
  end
  return nil, '座標が見つかりません。詳細を開き直してください。'
end
