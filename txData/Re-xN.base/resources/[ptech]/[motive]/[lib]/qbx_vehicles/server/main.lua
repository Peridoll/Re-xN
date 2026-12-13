local core = exports.ptech_motive_core

for _, name in ipairs(core:GetVehicleExports()) do
  exports(name, function(...)
    return core:InvokeLegacyVehicle(GetInvokingResource(), name, ...)
  end)
end
