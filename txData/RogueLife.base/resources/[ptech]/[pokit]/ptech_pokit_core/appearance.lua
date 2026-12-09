local legacyResource = 'illenium-appearance'
local appearanceExports = {}
local nuiCallbacks = {}

PokitAppearance = {
  registerExport = function(name, handler)
    appearanceExports[#appearanceExports + 1] = name
    exports(name, handler)
  end,
  registerNuiCallback = function(name, handler)
    nuiCallbacks[name] = handler
  end,
  isUiAvailable = function()
    return GetResourceState(legacyResource) == 'started'
  end,
  setUiVisible = function(visible, asynchronous)
    if GetResourceState(legacyResource) == 'started' then
      exports[legacyResource]:SetAppearanceNuiVisible(visible, asynchronous)
    end
  end,
}

exports('GetAppearanceExports', function()
  return appearanceExports
end)

exports('GetAppearanceNuiCallbacks', function()
  local names = {}
  for name in pairs(nuiCallbacks) do names[#names + 1] = name end
  return names
end)

exports('InvokeAppearanceNuiCallback', function(name, data, reply)
  if GetInvokingResource() ~= legacyResource then return end
  local handler = nuiCallbacks[name]
  if not handler then return reply(false) end
  handler(data, reply)
end)
