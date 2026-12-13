local resource = GetCurrentResourceName()
local legacyResource = 'qbx_vehicles'
local vehicleExports = {}
local exportNames = {}
local legacyCallers = setmetatable({}, { __mode = 'k' })
local environment = setmetatable({}, { __index = _ENV })

environment.exports = function(name, callback)
  assert(not vehicleExports[name], ('Duplicate vehicle export "%s"'):format(name))
  vehicleExports[name] = callback
  exportNames[#exportNames + 1] = name
  exports(name, callback)
end

-- Hooks must belong to the resource that called the bridge.
environment.GetInvokingResource = function()
  return legacyCallers[coroutine.running()] or GetInvokingResource()
end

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

exports('GetVehicleExports', function()
  return exportNames
end)

exports('InvokeLegacyVehicle', function(caller, name, ...)
  assert(GetInvokingResource() == legacyResource, 'Only qbx_vehicles can forward vehicle exports')
  local callback = assert(vehicleExports[name], ('Unknown vehicle export "%s"'):format(tostring(name)))
  local thread = coroutine.running()
  local previous = legacyCallers[thread]
  legacyCallers[thread] = caller or previous
  local result = table.pack(pcall(callback, ...))
  legacyCallers[thread] = previous
  if not result[1] then error(result[2], 0) end
  return table.unpack(result, 2, result.n)
end)

-- The bridge depends on Motive, so start it after Motive has finished starting.
AddEventHandler('onServerResourceStart', function(resourceName)
  if resourceName ~= resource or GetResourceState(legacyResource) == 'started' then return end

  if not StartResource(legacyResource) then
    lib.print.error(('Could not start vehicle compatibility resource %s.'):format(legacyResource))
  end
end)
