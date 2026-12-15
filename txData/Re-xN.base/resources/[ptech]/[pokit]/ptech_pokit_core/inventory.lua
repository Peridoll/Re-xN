local resource = GetCurrentResourceName()
local legacyPrefix = 'lib/ox_inventory/'
local legacyName = 'ox_inventory'
local gridResource = 'ptech_pokit_storage_grid'
local equipmentResource = 'ptech_pokit_storage_equipment'
local windowResource = 'ptech_pokit_storage_window'
local weaponResource = 'ptech_pokit_weapon_magazine'
local isServer = IsDuplicityVersion()
local runtimeExports = exports
local functions = {}
local callers = setmetatable({}, { __mode = 'k' })
local handlers = {}
local cacheModules = {}
local loading = {}
local externalItems = {}
local environment = setmetatable({}, { __index = _ENV })
local inventoryUiReady = false
local inventoryBooted = false

local function markInventoryUiReady()
  inventoryUiReady = true
  if not inventoryBooted or not environment.client then return end
  environment.client.uiLoaded = true
  local modules = environment.StorageUiModules
  if modules and next(modules) then
    SendNUIMessage({ action = 'pockitStorage:modules', data = modules })
  end
end

if not isServer then
  RegisterNUICallback('uiLoaded', function(_, cb)
    cb(1)
    markInventoryUiReady()
  end)
end

local function dispatch(caller, name, ...)
  local handler = functions[name]
  if not handler then
    error(('Inventory export "%s" is not available'):format(tostring(name)), 2)
  end

  -- Keep hook ownership and audit attribution when calls cross the legacy resource.
  local thread = coroutine.running()
  local previous = callers[thread]
  callers[thread] = caller or previous
  local response = table.pack(pcall(handler, ...))
  callers[thread] = previous
  if not response[1] then error(response[2], 0) end
  return table.unpack(response, 2, response.n)
end

environment.GetInvokingResource = function()
  return callers[coroutine.running()] or GetInvokingResource()
end

environment.exports = setmetatable({}, {
  __index = function(_, name) return runtimeExports[name] end,
  __call = function(_, name, callback)
    assert(not functions[name], ('Duplicate inventory export "%s"'):format(name))
    functions[name] = callback
    runtimeExports(name, function(...) return dispatch(GetInvokingResource(), name, ...) end)
    TriggerEvent('ptech_pokit_core:inventoryExportRegistered', name)
  end,
})

environment.LoadResourceFile = function(owner, filename)
  if owner == resource then filename = legacyPrefix .. filename end
  return LoadResourceFile(owner, filename)
end

environment.SaveResourceFile = function(owner, filename, data, length)
  if owner == resource then filename = legacyPrefix .. filename end
  return SaveResourceFile(owner, filename, data, length)
end

-- Lua chunks loaded from the stock engine share the same globals as that engine.
environment.load = function(chunk, name, mode, env)
  return load(chunk, name, mode, env or environment)
end

local function run(path, source, owner)
  local chunk, err = load(source, ('@@%s/%s'):format(owner or resource, path), 't', environment)
  if not chunk then error(err, 0) end
  return chunk()
end

local function stockPath(name)
  return legacyPrefix .. name:gsub('%.', '/') .. '.lua'
end

local function loadData(name, ...)
  if name:sub(1, 1) == '@' then return lib.load(name, ...) end
  local path = stockPath(name)
  local source = LoadResourceFile(resource, path)
  if not source then return nil end
  return run(path, source)
end

environment.lib = setmetatable({ load = loadData }, {
  __index = lib,
  __call = function(_, ...) return lib(...) end,
})

environment.require = function(name)
  if name:sub(1, 1) == '@' then return require(name) end
  if cacheModules[name] ~= nil then return cacheModules[name] end
  assert(not loading[name], ('Circular inventory module "%s"'):format(name))
  local handler = handlers[name]
  local owner = handler and handler.owner or resource
  local path = handler and handler.path or stockPath(name)
  local source = assert(LoadResourceFile(owner, path),
    ('Missing inventory module "%s" at @%s/%s'):format(name, owner, path))
  loading[name] = true
  local value = run(path, source, owner)
  loading[name] = nil
  if value == nil then value = true end
  cacheModules[name] = value
  return value
end

-- Resolve both sides of each supported module before the stock engine registers handlers.
-- A provider folder includes provider.lua (return true) as its activation marker.
local providerNames = { 'shops', 'crafting', 'inventory', 'weapon' }
local storageResources = {
  { 'grid', gridResource },
  { 'window', windowResource },
  { 'equipment', equipmentResource },
}
local providerConvar = 'pokit:inventoryProviderSession'
local bootstrapKey = 'pokit:inventoryBootstrap'
local activeProviders = {}

local function module(name, owner, path)
  handlers[name] = { owner = owner, path = path }
  return environment.require(name)
end

local function readSelection()
  local value = GetConvar(providerConvar, '')
  return value ~= '' and json.decode(value) or nil
end

local function startStorage(name)
  local state = GetResourceState(name)
  if state == 'started' then return name end
  if state == 'missing' or state == 'unknown' then return false end

  if state == 'stopped' and StartResource(name) and GetResourceState(name) == 'started' then
    return name
  end

  print(('[Pokit] %s could not be started; continuing without it.'):format(name))
  return false
end

local function initializeInventory()
  local bootstrap = not isServer and GlobalState[bootstrapKey]
  local selected = bootstrap and bootstrap.providers or readSelection()
  local publishSelection = isServer and not selected
  local storageSelectionChanged = false
  if publishSelection then selected = {} end

  -- On client resource startup, wait for the server's replicated selection.
  local started = not selected and GetGameTimer()
  while not selected do
    assert(GetGameTimer() - started < 15000, 'Inventory provider selection was not received from the server')
    Wait(0)
    bootstrap = GlobalState[bootstrapKey]
    selected = bootstrap and bootstrap.providers or readSelection()
  end

  if isServer then
    for _, storage in ipairs(storageResources) do
      local kind, name = table.unpack(storage)
      if publishSelection or selected[kind] == name then
        local active = (kind ~= 'equipment' or selected.window == windowResource) and startStorage(name) or false
        if selected[kind] ~= active then storageSelectionChanged = true end
        selected[kind] = active
      end
    end
    if selected.inventory == gridResource and not selected.grid then
      selected.inventory = 'ox_inventory'
    end
  end

  for i = 1, #providerNames do
    local name = providerNames[i]
    local folder = ('modules/%s/'):format(name)
    local markerPath = folder .. 'provider.lua'
    if publishSelection then
      local marker = LoadResourceFile(resource, markerPath)
      if marker and run(markerPath, marker) ~= true then
        error(('Invalid provider marker %s, expected return true'):format(markerPath), 0)
      end
      if marker then
        selected[name] = 'pockit'
      elseif name == 'inventory' and selected.grid then
        selected[name] = gridResource
      elseif name == 'weapon' and GetResourceState(weaponResource) == 'started' then
        selected[name] = weaponResource
      else
        selected[name] = 'ox_inventory'
      end
    end
    local selection = selected[name]
    local fromGrid = name == 'inventory' and selection == gridResource
    local fromWeapon = name == 'weapon' and selection == weaponResource
    assert(selection == 'pockit' or selection == 'ox_inventory' or fromGrid or fromWeapon,
      ('Invalid selection for %s'):format(name))
    if selection == 'pockit' then
      local owner = resource
      local clientPath = folder .. 'client.lua'
      assert(LoadResourceFile(owner, clientPath), ('Missing module @%s/%s'):format(owner, clientPath))
      handlers['modules.' .. name .. '.client'] = { owner = owner, path = clientPath }
      -- The original equipment module only includes client-side equip and disarm.
      if isServer and name ~= 'weapon' then
        local serverPath = folder .. 'server.lua'
        assert(LoadResourceFile(owner, serverPath), ('Missing module @%s/%s'):format(owner, serverPath))
        handlers['modules.' .. name .. '.server'] = { owner = owner, path = serverPath }
      end
    end
  end

  local definitionsSource = assert(LoadResourceFile(resource, 'item_definitions.lua'), 'Missing Pokit definition loader')
  local definitions = assert(load(definitionsSource, '@@' .. resource .. '/item_definitions.lua', 't', _ENV))()
  if not isServer then bootstrap = bootstrap or GlobalState[bootstrapKey] end
  local baseItems = isServer and loadData('data.items') or {}
  local baseWeapons = isServer and loadData('data.weapons') or {}
  local snapshot, clientSnapshot = definitions.load(isServer, baseItems, baseWeapons, bootstrap and bootstrap.definitions)
  externalItems = snapshot.items
  environment.ExternalInventoryItems = externalItems
  if isServer then
    environment.InventoryItemOrigins = snapshot.owners
    environment.InventoryItemCatalogs = snapshot.catalogs
    environment.InventoryBaseItems = baseItems
  end

  if selected.weapon == weaponResource then
    handlers['pockit.magazines.config'] = { owner = weaponResource, path = 'config/magazines.lua' }
    handlers['pockit.magazines.shared'] = { owner = weaponResource, path = 'modules/magazines/shared.lua' }
    local side = isServer and 'server' or 'client'
    handlers['pockit.magazines.' .. side] = { owner = weaponResource, path = 'modules/magazines/' .. side .. '.lua' }
    environment.PockitMagazines = environment.require('pockit.magazines.shared')
  end

  if selected.inventory == gridResource then
    environment.StorageWeaponConfig = snapshot.weaponStorage
    module('pockit.grid.config', gridResource, 'config.lua')
    environment.StorageWeaponRules = module('pockit.grid.rules', gridResource, 'rules.lua')
    if isServer then
      environment.StorageGrid = module('pockit.grid.server', gridResource, 'server.lua')
    end
  end

  if selected.equipment == equipmentResource then
    module('modules.equipment.config', equipmentResource, 'config.lua')
    module('modules.equipment.shared', equipmentResource, 'shared.lua')
    local side = isServer and 'server' or 'client'
    environment.StorageEquipment = module('modules.equipment.' .. side, equipmentResource, side .. '.lua')
  end

  if isServer then
    environment.StorageWindowEnabled = selected.window == windowResource
  else
    environment.StorageUiModules = {
      grid = selected.inventory == gridResource and gridResource or nil,
      equipment = selected.equipment == equipmentResource and equipmentResource or nil,
      window = selected.window == windowResource and windowResource or nil,
    }
  end

  activeProviders = selected
  -- Preserve the selection for the server session. Share any fallback after a Core restart.
  if publishSelection or storageSelectionChanged then SetConvarReplicated(providerConvar, json.encode(selected)) end
  TriggerEvent('ptech_pokit_core:inventoryDefinitionsReady')

  local initPath = legacyPrefix .. 'init.lua'
  run(initPath, assert(LoadResourceFile(resource, initPath), 'Missing ox_inventory engine'))
  inventoryBooted = true
  if isServer then
    local function publishDefinitions()
      GlobalState[bootstrapKey] = { providers = selected, definitions = clientSnapshot }
    end

    publishDefinitions()

    RegisterCommand('pokit_reload_items', function()
      if not environment.shared.ready then
        print('[Pokit] インベントリの初期化が完了してから実行してください。')
        return
      end

      local updatedDefinitions = definitions.collect(baseItems, baseWeapons)
      environment.InventoryItemCatalogs = updatedDefinitions.catalogs
      local added = environment.AddExternalInventoryItems(updatedDefinitions.items)
      local count = 0
      for name in pairs(added) do
        local item = updatedDefinitions.items[name]
        externalItems[name] = item
        environment.InventoryItemOrigins[name] = updatedDefinitions.owners[name]
        clientSnapshot.items[name] = definitions.clientItem(item)
        count = count + 1
      end
      if count > 0 then publishDefinitions() end
      print(('[Pokit] アイテム定義を %d 件追加しました。'):format(count))
    end, true)
  else
    if inventoryUiReady then markInventoryUiReady() end

    local function applyDefinitions(bootstrapState)
      if not bootstrapState or not bootstrapState.definitions then return end
      local items = bootstrapState.definitions.items
      local added = environment.AddExternalInventoryItems(items)
      for name in pairs(added) do
        externalItems[name] = items[name]
      end
      if next(added) then environment.RefreshExternalInventoryItems(added) end
    end

    AddStateBagChangeHandler(bootstrapKey, 'global', function(_, _, value)
      applyDefinitions(value)
    end)
    applyDefinitions(GlobalState[bootstrapKey])
  end
end

runtimeExports('GetInventoryProviders', function() return activeProviders end)
runtimeExports('GetExternalInventoryItems', function() return externalItems end)
runtimeExports('GetInventoryExports', function()
  local names = {}
  for name in pairs(functions) do names[#names + 1] = name end
  return names
end)
runtimeExports('InvokeLegacyInventory', function(caller, name, ...)
  assert(GetInvokingResource() == legacyName, 'Only the inventory compatibility resource can forward calls')
  return dispatch(caller, name, ...)
end)

initializeInventory()
