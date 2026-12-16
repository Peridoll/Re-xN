local core = GetCurrentResourceName()
local legacy = 'qbx_medical'
local prefix = 'lib/' .. legacy .. '/'
local server = IsDuplicityVersion()
local ownerCallback = 'ptech_mediora_core:medicalOwner'
local owner, bundledExports, initializationError
local callers = setmetatable({}, { __mode = 'k' })

local names = server and {
  'ResetHungerAndThirst', 'Revive', 'Heal', 'HealPartially', 'GetPlayerStatus',
  'registerHook', 'removeHooks', 'getLocale'
} or {
  'PlayDeadAnimation', 'KillPlayer', 'AllowRespawn', 'DisableRespawn', 'StartLastStand',
  'IsDead', 'IsLaststand', 'GetDeathTime', 'GetLaststandTime', 'IncrementDeathTime',
  'IncrementLaststandTime', 'GetRespawnHoldTimeDeprecated', 'MakePedLimp',
  'ResetMinorInjuries', 'SendBleedAlert', 'MakePlayerBlackout', 'MakePlayerFadeOut',
  'RemoveBleed', 'EnableBleeding', 'DisableBleeding', 'EnableDamageEffects',
  'DisableDamageEffects', 'getLocale'
}
local allowed = {}
for _, name in ipairs(names) do allowed[name] = true end

if server then
  local function isProvider(resource)
    for index = 0, GetNumResourceMetadata(resource, 'mediora_core_feature') - 1 do
      if GetResourceMetadata(resource, 'mediora_core_feature', index) == legacy then return true end
    end
  end

  local candidates = {}
  for index = 0, GetNumResources() - 1 do
    local resource = GetResourceByFindIndex(index)
    if resource and resource ~= core and resource ~= legacy and isProvider(resource) then
      candidates[#candidates + 1] = resource
    end
  end
  owner = #candidates == 1 and candidates[1] or legacy
  if #candidates > 1 then
    print(('[Mediora] Conflicting qbx_medical providers: %s'):format(table.concat(candidates, ', ')))
  end

  lib.callback.register(ownerCallback, function() return owner end)
  AddEventHandler('onResourceStarting', function(resource)
    if resource == core or resource == legacy or resource == owner or not isProvider(resource) then return end
    print(('[Mediora] Cannot start %s: %s provides qbx_medical for this session.'):format(resource, owner))
    CancelEvent()
  end)
end

local function loadBundled()
  local scope = setmetatable({}, { __index = _ENV })
  local handlers, modules, starts = {}, {}, {}

  scope._G = scope
  scope.GetCurrentResourceName = function() return legacy end
  scope.GetInvokingResource = function() return callers[coroutine.running()] or GetInvokingResource() end
  scope.cache = setmetatable({ resource = legacy }, { __index = cache })
  scope.lib = setmetatable({}, { __index = lib })
  scope.LoadResourceFile = function(resource, file)
    if resource == legacy then return LoadResourceFile(core, prefix .. file) end
    return LoadResourceFile(resource, file)
  end
  scope.exports = setmetatable({}, {
    __index = exports,
    __call = function(_, name, callback) handlers[name] = callback end
  })
  scope.AddEventHandler = function(event, callback)
    if event == 'onResourceStart' then
      starts[#starts + 1] = callback
      return
    end
    return AddEventHandler(event, callback)
  end

  local function run(resource, path)
    local label = resource .. '/' .. path
    local code = assert(LoadResourceFile(resource, path), 'Missing ' .. label)
    return assert(load(code, '@@' .. label, 't', scope))()
  end

  scope.require = function(name)
    if modules[name] ~= nil then return modules[name] end
    local result
    if name == '@qbx_core.modules.hooks' then
      -- Give medical a hook registry and exports scoped to the compatibility resource.
      result = run('qbx_core', 'modules/hooks.lua')
    elseif name:sub(1, 1) == '@' then
      return require(name)
    else
      result = run(core, prefix .. name:gsub('%.', '/') .. '.lua')
    end
    modules[name] = result == nil and true or result
    return modules[name]
  end

  run('ox_lib', 'imports/locale/shared.lua')()
  run(core, prefix .. 'shared/main.lua')
  local scripts = server and { 'server/main.lua' } or {
    'client/damage/apply-damage-effects.lua', 'client/damage/damage.lua',
    'client/dead.lua', 'client/laststand.lua', 'client/load-unload.lua',
    'client/main.lua', 'client/setdownedstate.lua', 'client/wounding.lua'
  }
  for _, file in ipairs(scripts) do run(core, prefix .. file) end
  for _, callback in ipairs(starts) do CreateThread(function() callback(legacy) end) end
  return handlers
end

exports('InitializeMedicalIntegration', function()
  if GetInvokingResource() ~= legacy then return end
  if not server then owner = owner or lib.callback.await(ownerCallback, false) end
  assert(type(owner) == 'string', 'Mediora medical provider is unavailable')
  if owner == legacy and not bundledExports then
    assert(not initializationError, initializationError)
    local ok, result = xpcall(loadBundled, debug.traceback)
    if not ok then
      initializationError = result
      error(result, 0)
    end
    bundledExports = result
  end
  return names
end)

exports('InvokeMedicalIntegration', function(caller, name, ...)
  if GetInvokingResource() ~= legacy or not allowed[name] then return end
  if owner ~= legacy then
    if owner and GetResourceState(owner) == 'started' then return exports[owner][name](nil, ...) end
    return
  end
  local handler = bundledExports and bundledExports[name]
  if not handler then return end
  local thread = coroutine.running()
  local previous = callers[thread]
  callers[thread] = caller or previous
  local result = table.pack(pcall(handler, ...))
  callers[thread] = previous
  if not result[1] then error(result[2], 0) end
  return table.unpack(result, 2, result.n)
end)
