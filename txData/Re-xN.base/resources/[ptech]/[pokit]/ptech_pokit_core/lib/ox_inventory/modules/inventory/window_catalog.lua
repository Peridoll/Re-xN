local base = lib.load('data.catalog')
local families = {
  { prefix = 'ptech_pokit_clothing_', group = 'pokit_clothing', label = 'Pokit Clothing' },
  { prefix = 'ptech_pokit_weapon_', group = 'pokit_weapon', label = 'Pokit Weapon' },
  { prefix = 'ptech_pokit_storage_', group = 'pokit_storage', label = 'Pokit Storage' },
}

local function resourceGroup(origin, config)
  if origin == 'ox_inventory' then return origin, base.label end
  if type(config.group) == 'string' and config.group:match('^[%w_%-]+$') then
    return config.group, type(config.label) == 'string' and config.label or config.group
  end
  for _, family in ipairs(families) do
    if origin:sub(1, #family.prefix) == family.prefix then
      return family.group, type(config.label) == 'string' and config.label or family.label
    end
  end
  return origin, type(config.label) == 'string' and config.label or origin
end

local function labelKey(group, category)
  return 'pokit:window:catalogLabel:' .. json.encode({ group, category })
end

local function categoryInfo(config)
  local byItem, labels = {}, {}
  local categories = type(config.categories) == 'table' and config.categories or {}
  for category, data in pairs(categories) do
    if type(category) == 'string' and type(data) == 'table' then
      labels[category] = type(data.label) == 'string' and data.label or category
      for _, name in ipairs(type(data.items) == 'table' and data.items or {}) do
        byItem[name] = category
      end
    end
  end
  return byItem, labels
end

return function(Items)
  local function catalog()
    local results, grouping, names = {}, {}, {}
    local function label(group, category, default)
      local key = labelKey(group, category)
      if not names[key] then names[key] = GetResourceKvpString(key) or default end
      return names[key]
    end
    for name, item in pairs(Items()) do
      if name == item.name then
        local origin = InventoryItemOrigins[name:lower()] or 'ox_inventory'
        if not grouping[origin] then
          local config = origin == 'ox_inventory' and base or InventoryItemCatalogs[origin] or {}
          local group, defaultLabel = resourceGroup(origin, config)
          local byItem, labels = categoryInfo(config)
          grouping[origin] = { group = group, label = defaultLabel, byItem = byItem, labels = labels }
        end
        local info = grouping[origin]
        local definition = ExternalInventoryItems[name] or InventoryBaseItems[name]
        local category = info.byItem[name] or (definition and definition.category)
        if type(category) ~= 'string' or category == '' then
          local status = definition and definition.client and definition.client.status
          if item.ammo or item.component or item.tint then category = 'ammo'
          elseif item.weapon then category = 'weapons'
          elseif type(status) == 'table' and (status.hunger ~= nil or status.thirst ~= nil) then category = 'food'
          elseif origin == 'ox_inventory' and name:match('^weed_') then category = 'cultivation'
          else category = 'other' end
        end
        local defaultCategory = info.labels[category] or (base.categories[category] and base.categories[category].label) or category
        results[#results + 1] = {
          name = name, label = type(item.label) == 'string' and item.label or name, resource = origin, group = info.group,
          groupLabel = label(info.group, '', info.label), groupDefaultLabel = info.label,
          category = category, categoryLabel = label(info.group, category, defaultCategory), categoryDefaultLabel = defaultCategory,
        }
      end
    end
    return results
  end

  lib.callback.register('pockitStorageWindow:catalog', function(source)
    if not IsPlayerAceAllowed(source, 'admin') then return false end
    return catalog()
  end)

  lib.callback.register('pockitStorageWindow:renameCatalog', function(source, data)
    if not IsPlayerAceAllowed(source, 'admin') or type(data) ~= 'table' or type(data.name) ~= 'string' or
        type(data.group) ~= 'string' or type(data.category) ~= 'string' or #data.name > 160 then return false end
    local name = data.name:match('^%s*(.-)%s*$')
    local count = utf8.len(name)
    if not count or count > 40 or name:find('%c') then return false end

    for _, row in ipairs(catalog()) do
      if row.group == data.group and (data.category == '' or row.category == data.category) then
        local key = labelKey(data.group, data.category)
        local default = data.category == '' and row.groupDefaultLabel or row.categoryDefaultLabel
        if name == '' then
          DeleteResourceKvp(key)
          return default
        end
        SetResourceKvp(key, name)
        return name
      end
    end
    return false
  end)
end
