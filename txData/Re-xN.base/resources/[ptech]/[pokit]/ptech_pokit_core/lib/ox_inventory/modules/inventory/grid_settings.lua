local stateKey = 'pockit:grid:itemSettings'
local filename = 'data/grid_items.json'

return function(Items, Rules)
  local settings = { revision = 0, items = {} }
  local raw = LoadResourceFile(shared.resource, filename)
  if raw then
    local ok, decoded = pcall(json.decode, raw)
    if ok and type(decoded) == 'table' and type(decoded.items) == 'table' then
      settings.revision = math.tointeger(decoded.revision) or 0
      for name, value in pairs(decoded.items) do
        local shape = Rules.normalizeSettings(value)
        if type(name) == 'string' and shape then settings.items[name] = shape end
      end
    else
      warn('Pokit could not read the saved Grid item settings')
    end
  end

  local function apply(toItems)
    for name, shape in pairs(settings.items) do
      local item = toItems[name]
      if item then Rules.applySettings(item, shape) end
    end
  end

  apply(Items())
  AddEventHandler('ptech_pokit_core:applyGridSettings', apply)
  GlobalState[stateKey] = settings

  lib.callback.register('pockit:grid:itemSettings', function(source, name)
    if not IsPlayerAceAllowed(source, 'admin') or type(name) ~= 'string' then return false end
    local item = Items(name)
    if not item or item.name ~= name then return false end
    local result = Rules.settings(item)
    result.revision = settings.revision
    result.stackable = item.stack == true
    return result
  end)

  lib.callback.register('pockit:grid:saveItemSettings', function(source, data)
    if not IsPlayerAceAllowed(source, 'admin') or type(data) ~= 'table' or type(data.name) ~= 'string' then
      return { ok = false }
    end
    if data.revision ~= settings.revision then return { ok = false, stale = true } end
    local item = Items(data.name)
    local value = Rules.normalizeSettings(data)
    if not item or item.name ~= data.name or not value or not item.stack and value.maxStack ~= 1 then
      return { ok = false, invalid = true }
    end

    local nextSettings = { revision = settings.revision + 1, items = table.clone(settings.items) }
    nextSettings.items[item.name] = value
    if not SaveResourceFile(shared.resource, filename, json.encode(nextSettings), -1) then
      return { ok = false }
    end
    settings = nextSettings
    Rules.applySettings(item, value)
    GlobalState[stateKey] = settings
    return { ok = true, revision = settings.revision }
  end)
end
