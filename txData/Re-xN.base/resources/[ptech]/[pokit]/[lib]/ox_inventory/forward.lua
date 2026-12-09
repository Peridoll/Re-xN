local core = exports.ptech_pokit_core
local registered = {}

local function register(name)
  if registered[name] then return end
  registered[name] = true
  exports(name, function(...)
    return core:InvokeLegacyInventory(GetInvokingResource(), name, ...)
  end)
end

local function registerAll()
  for _, name in ipairs(core:GetInventoryExports()) do register(name) end
end

AddEventHandler('ptech_pokit_core:inventoryExportRegistered', function()
  if GetInvokingResource() ~= 'ptech_pokit_core' then return end
  registerAll()
end)

registerAll()
