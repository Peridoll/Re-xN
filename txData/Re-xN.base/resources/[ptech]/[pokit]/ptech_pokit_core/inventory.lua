local resource = GetCurrentResourceName()
local legacyPrefix = 'lib/ox_inventory/'
local legacyName = 'ox_inventory'
local gridResource = 'ptech_pokit_grid'
local equipmentResource = 'ptech_pokit_equipment'
local windowResource = 'ptech_pokit_window'
local weaponResource = 'ptech_aimrk_magazine'
local akimboResource = 'ptech_aimrk_akimbo'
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
local inventoryUiRevision
local inventoryUiOptionsRead = false
local inventoryUiReloads = 0
local inventoryUiFallback
local gridStateKey = 'pokit:gridProvider'
local equipmentStateKey = 'pokit:equipmentProvider'
local gridSettingsKey = 'pockit:grid:itemSettings'

function environment.IsInventoryGridOnlyUi()
  local modules = environment.StorageUiModules
  return modules and modules.grid ~= nil and modules.window == nil and not inventoryUiFallback
end

local function reloadInventoryUi(fallback)
  inventoryUiReady, inventoryUiOptionsRead = false, false
  inventoryUiFallback = fallback
  environment.client.uiLoaded = false
  inventoryUiReloads = inventoryUiReloads + 1
  inventoryUiRevision = ('%d-%d'):format(GetGameTimer(), inventoryUiReloads)
  SendNUIMessage({ action = 'pockitStorage:reloadUi', revision = inventoryUiRevision, fallback = fallback })
end

local function markInventoryUiReady()
  inventoryUiReady = true
  if not inventoryBooted or not environment.client then return end
  environment.client.uiLoaded = true
  local modules = environment.StorageUiModules
  if modules and next(modules) then
    SendNUIMessage({
      action = 'pockitStorage:modules',
      data = { grid = modules.grid, window = modules.window, equipment = modules.window and modules.equipment },
      revision = inventoryUiRevision,
    })
  end
end

if not isServer then
  RegisterNUICallback('inventoryUiOptions', function(data, cb)
    if not inventoryBooted then return cb(false) end
    if inventoryUiRevision and (type(data) ~= 'table' or data.revision ~= inventoryUiRevision) then
      return cb({ revision = inventoryUiRevision, fallback = inventoryUiFallback })
    end
    inventoryUiOptionsRead = true
    local modules = environment.StorageUiModules
    cb({
      grid = modules.grid ~= nil and not inventoryUiFallback,
      window = modules.window ~= nil and inventoryUiFallback ~= 'stock',
      magazine = environment.AimrkReloadOverlay ~= nil,
    })
  end)

  RegisterNUICallback('uiLoaded', function(_, cb)
    if not inventoryUiOptionsRead then return cb(false) end
    cb(1)
    if not inventoryUiReady and inventoryUiRevision then
      local revision = inventoryUiRevision
      SetTimeout(50, function()
        if inventoryUiReady or revision ~= inventoryUiRevision then return end
        markInventoryUiReady()
        if environment.PlayerData and environment.PlayerData.loaded then environment.client.refreshInventoryUi() end
      end)
    else
      markInventoryUiReady()
    end
  end)

  local recoveryPending = false
  RegisterNUICallback('inventoryUiFallback', function(data, cb)
    if not inventoryBooted or recoveryPending or type(data) ~= 'table' or
        (inventoryUiRevision and data.revision ~= inventoryUiRevision) or inventoryUiFallback == 'stock' or
        (data.fallback ~= 'grid' and data.fallback ~= 'stock') then return cb(false) end
    recoveryPending = true
    cb(true)
    local revision = inventoryUiRevision
    CreateThread(function()
      while revision == inventoryUiRevision and not environment.client.prepareInventoryUiRecovery() do
        Wait(100)
      end
      recoveryPending = false
      if revision == inventoryUiRevision and environment.client.canReloadInventoryUi() then
        reloadInventoryUi(inventoryUiFallback == 'grid' and 'stock' or data.fallback)
      end
    end)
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
local bootGridWeights = {}
local gridRevision = 0
local equipmentRevision = 0

local function module(name, owner, path)
  handlers[name] = { owner = owner, path = path }
  return environment.require(name)
end

local function readSelection()
  local value = GetConvar(providerConvar, '')
  return value ~= '' and json.decode(value) or nil
end

local gridModules = {
  ['pockit.grid.config'] = 'config.lua',
  ['pockit.grid.rules'] = 'rules.lua',
  ['pockit.grid.server'] = 'server.lua',
}

local function checkGridFunctions(provider, methods)
  assert(type(provider) == 'table', 'Invalid Grid module')
  for _, name in ipairs(methods) do
    assert(type(provider[name]) == 'function', ('Missing Grid function %s'):format(name))
  end
end

local function configureGrid(enabled, initializing)
  local ok, err = pcall(function()
    local config, rules, grid, settings
    if enabled then
      for name in pairs(gridModules) do cacheModules[name], loading[name] = nil, nil end
      config = module('pockit.grid.config', gridResource, gridModules['pockit.grid.config'])
      assert(type(config) == 'table' and math.tointeger(config.columns) and config.columns > 0 and
        type(config.defaults) == 'table' and math.tointeger(config.defaults.maxStack) and config.defaults.maxStack > 0 and
        type(config.items) == 'table', 'Invalid Grid configuration')
      rules = module('pockit.grid.rules', gridResource, gridModules['pockit.grid.rules'])
      checkGridFunctions(rules, {
        'apply', 'applySettings', 'stackLimit', 'layout', 'canFit', 'validatePositions', 'settings', 'normalizeSettings',
      })
      if isServer then
        grid = module('pockit.grid.server', gridResource, gridModules['pockit.grid.server'])
        checkGridFunctions(grid, { 'validSlot', 'fits', 'planAdd', 'afterConsumption', 'canExchange', 'moveCount' })
        settings = environment.ReadInventoryGridSettings(rules)
      else
        settings = GlobalState[gridSettingsKey]
      end
    end

    local weights = initializing and (isServer or bootGridWeights) or nil
    local overrides = environment.ConfigureInventoryGridItems(rules, settings and settings.items, weights)
    if isServer then
      if initializing then bootGridWeights = overrides end
      environment.PublishInventoryGridSettings(settings)
    end
    environment.StorageGridConfig, environment.StorageWeaponRules, environment.StorageGrid = config, rules, grid
  end)
  if ok then return enabled end

  print(('[Pokit] Grid unavailable, using the standard inventory: %s'):format(err))
  environment.StorageGridConfig, environment.StorageWeaponRules, environment.StorageGrid = nil, nil, nil
  environment.ConfigureInventoryGridItems(nil, nil, not isServer and initializing and bootGridWeights or nil)
  if isServer then environment.PublishInventoryGridSettings() end
  return false
end

local function setGridStatus(enabled)
  activeProviders.grid = enabled and gridResource or false
  if activeProviders.inventory ~= 'pockit' then
    activeProviders.inventory = enabled and gridResource or 'ox_inventory'
  end
end

local function publishGridStatus()
  gridRevision = gridRevision + 1
  GlobalState[gridStateKey] = { revision = gridRevision, enabled = activeProviders.grid == gridResource }
end

local function configureEquipment(enabled)
  local configure = isServer and environment.ConfigureInventoryEquipment or environment.client.configureEquipment
  local ok, rules = pcall(function()
    if not enabled then return end

    local side = isServer and 'server' or 'client'
    local sideModule = 'modules.equipment.' .. side
    for _, name in ipairs({ 'modules.equipment.config', 'modules.equipment.shared', sideModule }) do
      cacheModules[name], loading[name] = nil, nil
    end

    local config = module('modules.equipment.config', equipmentResource, 'config.lua')
    assert(type(config) == 'table' and type(config.slots) == 'table' and type(config.pouchItems) == 'table' and
      type(config.holdMs) == 'number' and config.holdMs >= 0, 'Invalid Equipment configuration')
    local shared = module('modules.equipment.shared', equipmentResource, 'shared.lua')
    assert(type(shared) == 'table' and type(shared.slots) == 'table' and type(shared.byId) == 'table' and
      type(shared.find) == 'function' and type(shared.assignment) == 'function', 'Invalid Equipment rules')
    local factory = module(sideModule, equipmentResource, side .. '.lua')
    assert(type(factory) == 'function', 'Invalid Equipment provider')
    configure(factory)
    return shared
  end)

  if not ok then
    print(('[Pokit] Equipment unavailable: %s'):format(rules))
    rules = nil
  end
  if not rules then configure(nil) end
  environment.StorageEquipmentRules = rules
  activeProviders.equipment = rules and equipmentResource or false
  return rules ~= nil
end

local function publishEquipmentStatus()
  equipmentRevision = equipmentRevision + 1
  GlobalState[equipmentStateKey] = { revision = equipmentRevision, enabled = activeProviders.equipment == equipmentResource }
end

local function initializeInventory()
  local bootstrap = not isServer and GlobalState[bootstrapKey]
  local selected = isServer and {} or bootstrap and bootstrap.providers or readSelection()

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
      local available = GetResourceState(name) == 'started' and (kind ~= 'equipment' or selected.window == windowResource)
      selected[kind] = available and name or false
    end
    selected.akimbo = GetResourceState(akimboResource) == 'started' and akimboResource or false
  end

  for i = 1, #providerNames do
    local name = providerNames[i]
    local folder = ('modules/%s/'):format(name)
    local markerPath = folder .. 'provider.lua'
    if isServer then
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
    environment.AimrkMagazines = environment.require('pockit.magazines.shared')
    environment.PockitMagazines = environment.AimrkMagazines
    local side = isServer and 'server' or 'client'
    handlers['pockit.magazines.' .. side] = { owner = weaponResource, path = 'modules/magazines/' .. side .. '.lua' }
    if not isServer then
      handlers['pockit.magazines.animation'] = { owner = weaponResource, path = 'modules/magazines/animation.lua' }
      handlers['pockit.magazines.overlay'] = { owner = weaponResource, path = 'modules/magazines/overlay.lua' }
      environment.AimrkReloadOverlay = environment.require('pockit.magazines.overlay')
      environment.AimrkReloadAnimation = environment.require('pockit.magazines.animation')
    end
  end

  if selected.akimbo == akimboResource then
    local side = isServer and 'server' or 'client'
    handlers['aimrk.akimbo.config'] = { owner = akimboResource, path = 'config.lua' }
    handlers['aimrk.akimbo.' .. side] = { owner = akimboResource, path = side .. '.lua' }
    environment.AimrkAkimbo = environment.require('aimrk.akimbo.' .. side)
  end

  environment.StorageWeaponConfig = snapshot.weaponStorage

  if isServer then
    environment.StorageWindowEnabled = selected.window == windowResource
  else
    selected.window = GetResourceState(windowResource) == 'started' and windowResource or false
    environment.StorageUiModules = {
      grid = selected.inventory == gridResource and gridResource or nil,
      window = selected.window == windowResource and windowResource or nil,
    }
  end

  activeProviders = selected
  -- Publish the engine selection for the client bootstrap.
  if isServer then SetConvarReplicated(providerConvar, json.encode(selected)) end
  TriggerEvent('ptech_pokit_core:inventoryDefinitionsReady')

  local initPath = legacyPrefix .. 'init.lua'
  run(initPath, assert(LoadResourceFile(resource, initPath), 'Missing ox_inventory engine'))
  if not isServer then
    bootstrap = GlobalState[bootstrapKey] or bootstrap
    bootGridWeights = bootstrap and bootstrap.gridWeights or {}
  end
  local currentGrid = not isServer and GlobalState[gridStateKey]
  local wantGrid = selected.inventory == gridResource
  if currentGrid then
    wantGrid = selected.inventory ~= 'pockit' and currentGrid.enabled and GetResourceState(gridResource) == 'started'
    gridRevision = currentGrid.revision
  end
  local gridEnabled = configureGrid(wantGrid == true, true)
  setGridStatus(gridEnabled)

  local wantEquipment = selected.equipment == equipmentResource
  local currentEquipment = not isServer and GlobalState[equipmentStateKey]
  if currentEquipment then
    wantEquipment = currentEquipment.enabled
    equipmentRevision = currentEquipment.revision
  end
  if not isServer then
    wantEquipment = wantEquipment and selected.window == windowResource and GetResourceState(equipmentResource) == 'started'
  end

  local equipmentEnabled = configureEquipment(wantEquipment)
  if not isServer then
    environment.StorageUiModules.grid = gridEnabled and gridResource or nil
    environment.StorageUiModules.equipment = equipmentEnabled and equipmentResource or nil
  end
  inventoryBooted = true
  if isServer then
    SetConvarReplicated(providerConvar, json.encode(selected))
    local function publishDefinitions()
      GlobalState[bootstrapKey] = { providers = selected, definitions = clientSnapshot, gridWeights = bootGridWeights }
    end

    publishDefinitions()
    publishGridStatus()
    publishEquipmentStatus()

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

if isServer then
  local function updateWindow(name, enabled)
    if name ~= windowResource then return end
    environment.StorageWindowEnabled = enabled
    activeProviders.window = enabled and windowResource or false
  end

  AddEventHandler('onResourceStart', function(name) updateWindow(name, true) end)
  AddEventHandler('onResourceStop', function(name) updateWindow(name, false) end)
  local gridRefreshPending = false
  local function queueGridRefresh(name)
    if name ~= gridResource or gridRefreshPending then return end
    gridRefreshPending = true
    CreateThread(function()
      Wait(250)
      while not inventoryBooted or not environment.CanSwitchInventoryGrid() do Wait(100) end
      gridRefreshPending = false
      if activeProviders.inventory == 'pockit' then return end
      local enabled = GetResourceState(gridResource) == 'started'
      local wasEnabled = environment.StorageGrid ~= nil
      if not enabled and not wasEnabled then return end

      local applied = configureGrid(enabled)
      if applied or wasEnabled then environment.CloseInventoriesForGridSwitch() end
      setGridStatus(applied)
      SetConvarReplicated(providerConvar, json.encode(activeProviders))
      publishGridStatus()
    end)
  end

  AddEventHandler('onResourceStart', queueGridRefresh)
  AddEventHandler('onResourceStop', queueGridRefresh)

  local equipmentRefreshPending, equipmentChanged = false, false
  local function queueEquipmentRefresh(name)
    if name ~= equipmentResource and name ~= windowResource then return end
    if name == equipmentResource then equipmentChanged = true end
    if equipmentRefreshPending then return end
    equipmentRefreshPending = true

    CreateThread(function()
      Wait(250)
      while not inventoryBooted or not environment.CanSwitchInventoryGrid() do Wait(100) end
      local restart = equipmentChanged
      equipmentRefreshPending, equipmentChanged = false, false
      local enabled = GetResourceState(equipmentResource) == 'started' and GetResourceState(windowResource) == 'started'
      local wasEnabled = activeProviders.equipment == equipmentResource
      if enabled == wasEnabled and (not enabled or not restart) then return end

      local applied = configureEquipment(enabled)
      if applied or wasEnabled then environment.CloseInventoriesForGridSwitch() end
      SetConvarReplicated(providerConvar, json.encode(activeProviders))
      publishEquipmentStatus()
    end)
  end

  AddEventHandler('onResourceStart', queueEquipmentRefresh)
  AddEventHandler('onResourceStop', queueEquipmentRefresh)
else
  local refreshPending = false
  local refreshWindow, refreshGrid, refreshEquipment

  local function queueUiRefresh(name)
    if name == windowResource then refreshWindow = true
    elseif name == gridResource then refreshGrid = true
    elseif name == equipmentResource then refreshEquipment = true
    else return end
    if refreshPending then return end
    refreshPending = true

    CreateThread(function()
      -- Let a stop/start pair settle before changing the UI, and finish any open inventory first.
      Wait(250)
      while not inventoryBooted or not environment.client.canReloadInventoryUi() do Wait(100) end

      local modules = environment.StorageUiModules
      local reload = false
      if refreshWindow then
        local enabled = GetResourceState(windowResource) == 'started'
        reload = enabled or modules.window ~= nil
        activeProviders.window = enabled and windowResource or false
        modules.window = enabled and windowResource or nil
        environment.client.setStorageWindowEnabled(enabled)
      end
      if refreshGrid and activeProviders.inventory ~= 'pockit' then
        local state = GlobalState[gridStateKey]
        local enabled = state and state.enabled and GetResourceState(gridResource) == 'started' or false
        if enabled ~= (modules.grid ~= nil) or (enabled and state.revision ~= gridRevision) then
          local applied = configureGrid(enabled)
          reload = reload or applied or modules.grid ~= nil
          modules.grid = applied and gridResource or nil
          setGridStatus(applied)
          if state then gridRevision = state.revision end
        end
      end
      if refreshWindow or refreshEquipment then
        local state = GlobalState[equipmentStateKey]
        local enabled = state and state.enabled and modules.window == windowResource and
          GetResourceState(equipmentResource) == 'started' or false
        if enabled ~= (modules.equipment ~= nil) or (enabled and state.revision ~= equipmentRevision) then
          local applied = configureEquipment(enabled)
          reload = reload or applied or modules.equipment ~= nil
          modules.equipment = applied and equipmentResource or nil
          if state then equipmentRevision = state.revision end
        end
      end
      refreshPending, refreshWindow, refreshGrid, refreshEquipment = false, false, false, false
      if not reload then return end

      reloadInventoryUi()
    end)
  end

  AddEventHandler('onClientResourceStart', queueUiRefresh)
  AddEventHandler('onClientResourceStop', queueUiRefresh)
  AddStateBagChangeHandler(gridStateKey, 'global', function() queueUiRefresh(gridResource) end)
  AddStateBagChangeHandler(equipmentStateKey, 'global', function() queueUiRefresh(equipmentResource) end)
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
