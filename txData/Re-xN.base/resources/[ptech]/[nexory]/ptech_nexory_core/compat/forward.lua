local legacy = GetCurrentResourceName()
local core = exports.ptech_nexory_core
local event = IsDuplicityVersion() and 'onResourceStart' or 'onClientResourceStart'

AddEventHandler(event, function(name)
  if name ~= legacy then return end
  local names, callbacks = core:InitializeLegacyIntegration()
  for _, exportName in ipairs(names) do
    local function forward(...)
      return core:InvokeLegacyIntegration(GetInvokingResource(), exportName, ...)
    end
    exports(exportName, forward)
    if legacy == 'qbx_radialmenu' and (exportName == 'AddOption' or exportName == 'RemoveOption') then
      AddEventHandler('__cfx_export_qb-radialmenu_' .. exportName, function(resolve)
        resolve(forward)
      end)
    end
  end
  for _, callback in ipairs(callbacks) do
    RegisterNUICallback(callback, function(data, reply)
      core:InvokeLegacyHudCallback(callback, data, reply)
    end)
  end
end)
