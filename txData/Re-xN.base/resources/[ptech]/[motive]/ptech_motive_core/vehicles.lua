local resource = GetCurrentResourceName()
local legacyResource = 'qbx_vehicles'
local environment = setmetatable({}, { __index = _ENV })

environment.exports = setmetatable({}, {
  __index = exports,
  __call = function(_, name, callback)
    exports(name, callback)

    -- Share the original reference so hooks see the real calling resource.
    AddEventHandler(('__cfx_export_%s_%s'):format(legacyResource, name), function(setCallback)
      setCallback(callback)
    end)
  end
})

local function loadScript(owner, path)
  local chunkName = ('@%s/%s'):format(owner, path)
  local source = assert(LoadResourceFile(owner, path), ('Missing vehicle script %s'):format(chunkName))
  return assert(load(source, chunkName, 't', environment))()
end

environment.require = function(name)
  if name == '@qbx_core.modules.hooks' then
    return loadScript('qbx_core', 'modules/hooks.lua')
  end
  return require(name)
end

loadScript(resource, 'lib/qbx_vehicles/server/main.lua')
