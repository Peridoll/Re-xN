local coreResource = 'ptech_pokit_core'
local core = exports[coreResource]

for _, name in ipairs(core:GetAppearanceExports()) do
  exports(name, function(...)
    return core[name](nil, ...)
  end)
end

for _, name in ipairs(core:GetAppearanceNuiCallbacks()) do
  RegisterNUICallback(name, function(data, reply)
    core:InvokeAppearanceNuiCallback(name, data, reply)
  end)
end

exports('SetAppearanceNuiVisible', function(visible, asynchronous)
  if GetInvokingResource() ~= coreResource then return end
  SetNuiFocus(visible, visible)
  if visible then SetNuiFocusKeepInput(false) end
  SendNUIMessage({
    type = visible and 'appearance_display' or 'appearance_hide',
    payload = { asynchronous = asynchronous },
  })
end)
