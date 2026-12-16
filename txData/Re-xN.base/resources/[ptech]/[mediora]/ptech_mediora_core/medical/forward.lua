local legacy = GetCurrentResourceName()
local core = exports.ptech_mediora_core
local event = IsDuplicityVersion() and 'onResourceStart' or 'onClientResourceStart'

AddEventHandler(event, function(resource)
  if resource ~= legacy then return end
  for _, name in ipairs(core:InitializeMedicalIntegration()) do
    exports(name, function(...)
      return core:InvokeMedicalIntegration(GetInvokingResource(), name, ...)
    end)
  end
end)
