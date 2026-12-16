local stateKey = 'pockit:grid:itemSettings'
local filename = 'data/grid_items.json'

return function(Items)
  local settings = { revision = 0, items = {} }
  function ReadInventoryGridSettings(rules)
    local nextSettings = { revision = 0, items = {} }
    local raw = LoadResourceFile(shared.resource, filename)
    if raw then
      local ok, decoded = pcall(json.decode, raw)
      if ok and type(decoded) == 'table' and type(decoded.items) == 'table' then
        nextSettings.revision = math.tointeger(decoded.revision) or 0
        for name, value in pairs(decoded.items) do
          local shape = rules.normalizeSettings(value)
          if type(name) == 'string' and shape then nextSettings.items[name] = shape end
        end
      else
        warn('Pokit could not read the saved Grid item settings; keeping the last valid settings')
        return settings
      end
    end
    return nextSettings
  end

  function PublishInventoryGridSettings(nextSettings)
    if nextSettings then settings = nextSettings end
    GlobalState[stateKey] = nextSettings
  end

  AddEventHandler('ptech_pokit_core:applyGridSettings', function(items)
    local rules = StorageWeaponRules
    if not rules then return end
    for name, item in pairs(items) do
      if settings.items[name] then rules.applySettings(item, settings.items[name]) end
    end
  end)

  lib.callback.register('pockit:grid:itemSettings', function(source, name)
    local Rules = StorageWeaponRules
    if not Rules or not IsPlayerAceAllowed(source, 'admin') or type(name) ~= 'string' then return false end
    local item = Items(name)
    if not item or item.name ~= name then return false end
    local result = Rules.settings(item)
    result.revision = settings.revision
    result.stackable = item.stack == true
    return result
  end)

  lib.callback.register('pockit:grid:saveItemSettings', function(source, data)
    local Rules = StorageWeaponRules
    if not Rules or not IsPlayerAceAllowed(source, 'admin') or type(data) ~= 'table' or type(data.name) ~= 'string' then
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
