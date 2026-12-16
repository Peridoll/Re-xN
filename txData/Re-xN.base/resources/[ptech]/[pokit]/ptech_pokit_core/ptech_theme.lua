local themeResource = 'ptech_nexory_theme'

RegisterNUICallback('ptechThemeReady', function(_, cb)
  local variables = false
  if GetResourceState(themeResource) == 'started' then
    local ok, result = pcall(function() return exports[themeResource]:getVariables() end)
    if ok then variables = result end
  end
  cb({ variables = variables })
end)

AddEventHandler('ptech:nexory_theme:changed', function(variables)
  if GetInvokingResource() == themeResource then
    SendNUIMessage({ action = 'ptechThemeChanged', variables = variables })
  end
end)

AddEventHandler('onClientResourceStop', function(name)
  if name == themeResource then
    SendNUIMessage({ action = 'ptechThemeChanged', variables = false })
  end
end)
