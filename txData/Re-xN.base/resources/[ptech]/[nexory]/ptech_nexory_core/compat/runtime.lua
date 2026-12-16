local core = GetCurrentResourceName()
local server = IsDuplicityVersion()
local side = server and 'server' or 'client'
local stateKey = 'nexory:featureOwners'
local runtimeExports = exports
local definitions = assert(load(LoadResourceFile(core, 'smallresources/features.lua'), '@nexory/features', 't'))()
local groups, running = {}, {}
local clientOwners

local scripts = {
  qbx_hud = {
    client = { 'client/main.lua', 'client/custom_indicators.lua' },
    server = { 'server/main.lua' }
  },
  qbx_radialmenu = {
    client = { 'client/clothing.lua', 'client/main.lua', 'client/trunk.lua' },
    server = { 'server/main.lua', 'server/trunk.lua' }
  }
}

for _, feature in ipairs(definitions) do
  local legacy = feature.legacy or 'qbx_smallresources'
  groups[legacy] = groups[legacy] or {}
  table.insert(groups[legacy], feature)
end

local function transport(legacy, ...)
  return runtimeExports[legacy]:NexoryClientTransport(...)
end

local function newRuntime(legacy)
  local prefix = 'lib/' .. legacy .. '/'
  local scope = setmetatable({}, { __index = _ENV })
  local app = { handlers = {}, callbacks = {}, controls = {}, starts = {}, routes = {} }
  local modules, loading = {}, {}
  local callers = setmetatable({}, { __mode = 'k' })

  function app.invoke(name, caller, ...)
    local handler = app.handlers[name]
    if not handler then return end
    local thread = coroutine.running()
    local previous = callers[thread]
    callers[thread] = caller or previous
    local result = table.pack(pcall(handler, ...))
    callers[thread] = previous
    if not result[1] then error(result[2], 0) end
    return table.unpack(result, 2, result.n)
  end

  scope._G = scope
  scope.GetCurrentResourceName = function() return legacy end
  scope.GetInvokingResource = function() return callers[coroutine.running()] or GetInvokingResource() end
  scope.cache = setmetatable({ resource = legacy }, { __index = cache })
  scope.LoadResourceFile = function(owner, file)
    if owner == legacy then return LoadResourceFile(core, prefix .. file) end
    return LoadResourceFile(owner, file)
  end
  scope.load = function(code, name, mode, environment)
    return load(code, name, mode, environment or scope)
  end
  scope.exports = setmetatable({}, {
    __index = function(_, name) return runtimeExports[name] end,
    __call = function(_, name, callback) app.handlers[name] = callback end
  })

  local function loadFile(file)
    local source = assert(scope.LoadResourceFile(legacy, file), ('Missing %s/%s'):format(legacy, file))
    return assert(load(source, '@@' .. core .. '/' .. prefix .. file, 't', scope))()
  end
  app.loadFile = loadFile
  scope.require = function(name)
    if name:sub(1, 1) == '@' then return require(name) end
    if modules[name] ~= nil then return modules[name] end
    assert(not loading[name], ('Circular module %s/%s'):format(legacy, name))
    loading[name] = true
    local module = loadFile(name:gsub('%.', '/') .. '.lua')
    loading[name] = nil
    if module == nil then module = true end
    modules[name] = module
    return module
  end
  scope.lib = setmetatable({
    load = function(name)
      if name:sub(1, 1) == '@' then return lib.load(name) end
      return loadFile(name:gsub('%.', '/') .. '.lua')
    end,
    loadJson = function(name)
      if name:sub(1, 1) == '@' then return lib.loadJson(name) end
      local file = name:gsub('%.', '/') .. '.json'
      return json.decode(assert(scope.LoadResourceFile(legacy, file), file))
    end,
  }, {
    __index = lib,
    __call = function(_, ...) return lib(...) end
  })
  scope.AddEventHandler = function(event, callback)
    if event == 'onResourceStart' then
      app.starts[#app.starts + 1] = callback
    elseif event == 'onResourceStop' then
      return AddEventHandler(event, function(name, ...)
        if name == core then return callback(legacy, ...) end
        if name ~= legacy then return callback(name, ...) end
      end)
    elseif not event:find('__cfx_export_qb-radialmenu_', 1, true) then
      return AddEventHandler(event, callback)
    end
  end

  if not server then
    local function registerControl(operation, ...)
      app.controls[#app.controls + 1] = table.pack(operation, ...)
      return transport(legacy, operation, ...)
    end
    scope.lib.addKeybind = function(options)
      local proxy = setmetatable({}, {
        __index = function(_, key)
          if key == 'currentKey' then return transport(legacy, 'keybindCurrentKey', options.name) end
        end
      })
      function proxy:disable(disabled)
        return transport(legacy, 'keybindDisable', options.name, disabled)
      end
      local binding = {}
      for key, value in pairs(options) do binding[key] = value end
      for _, event in ipairs({ 'onPressed', 'onReleased' }) do
        local callback = options[event]
        if callback then binding[event] = function() callback(proxy) end end
      end
      registerControl('keybind', binding)
      return proxy
    end
    scope.RegisterCommand = function(...)
      return registerControl('command', ...)
    end
    scope.RegisterKeyMapping = function(...)
      return registerControl('mapping', ...)
    end

    if legacy == 'qbx_hud' then
      scope.RegisterNUICallback = function(name, callback)
        app.callbacks[name] = callback
      end
      scope.SendNUIMessage = function(message) return transport(legacy, 'message', message) end
      scope.SetNuiFocus = function(...) return transport(legacy, 'focus', ...) end
      scope.GetResourceKvpString = function(key) return transport(legacy, 'readKvp', key) end
      scope.SetResourceKvp = function(key, value) return transport(legacy, 'writeKvp', key, value) end
    end
  end

  local localeFile = 'imports/locale/shared.lua'
  local localeSource = assert(LoadResourceFile('ox_lib', localeFile), localeFile)
  assert(load(localeSource, '@@ox_lib/' .. localeFile, 't', scope))()()
  return app
end

exports('InitializeLegacyIntegration', function()
  local legacy = GetInvokingResource()
  local features = groups[legacy]
  if not features then return end
  local app = running[legacy]
  if not app then
    local owners = NexoryFeatureOwners
    if not server then
      clientOwners = clientOwners or GlobalState[stateKey] or lib.callback.await('ptech_nexory_core:featureOwners', false)
      owners = clientOwners
    end
    assert(type(owners) == 'table', 'Nexory feature ownership is unavailable')
    app = newRuntime(legacy)
    running[legacy] = app

    for _, feature in ipairs(features) do
      local names = feature[side]
      if names then
        local featureName = feature[1]
        local provider = owners[featureName]
        assert(provider, ('Missing Nexory owner for %s'):format(featureName))
        if provider == legacy then
          local files = scripts[legacy] and scripts[legacy][side] or { featureName .. '/' .. side .. '.lua' }
          for _, file in ipairs(files) do
            local ok, err = xpcall(app.loadFile, debug.traceback, file)
            if not ok then print(('[Nexory] Could not load %s/%s: %s'):format(legacy, file, err)) end
          end
        end
        for _, name in ipairs(names) do app.routes[name] = provider end
      end
    end
    app.routes.getLocale = legacy
    for _, callback in ipairs(app.starts) do
      CreateThread(function() callback(legacy) end)
    end
  else
    for _, args in ipairs(app.controls) do
      transport(legacy, table.unpack(args, 1, args.n))
    end
  end

  local names, nui = {}, {}
  for name in pairs(app.routes) do names[#names + 1] = name end
  for name in pairs(app.callbacks) do nui[#nui + 1] = name end
  return names, nui
end)

exports('InvokeLegacyIntegration', function(caller, name, ...)
  local legacy = GetInvokingResource()
  local app = running[legacy]
  local provider = app and app.routes[name]
  if not provider then return end
  if provider == legacy then return app.invoke(name, caller, ...) end
  if GetResourceState(provider) == 'started' then
    return runtimeExports[provider][name](nil, ...)
  end
end)

exports('InvokeLegacyHudCallback', function(name, data, reply)
  local app = running.qbx_hud
  local callback = GetInvokingResource() == 'qbx_hud' and app and app.callbacks[name]
  if callback then return callback(data, reply) end
  reply(false)
end)
