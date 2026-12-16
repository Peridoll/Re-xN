local legacyResource = 'illenium-appearance'

RobelleAppearance = {
  registerExport = function(name, handler)
    exports(name, handler)
    AddEventHandler(('__cfx_export_%s_%s'):format(legacyResource, name), function(resolve)
      resolve(handler)
    end)
  end,
  notify = function(event)
    TriggerEvent('ptech_robelle_core:' .. event)
    TriggerEvent('ptech_pokit_clothing:' .. event)
  end,
  setUiVisible = function(visible, asynchronous)
    SetNuiFocus(visible, visible)
    if visible then SetNuiFocusKeepInput(false) end
    SendNUIMessage({
      type = visible and 'appearance_display' or 'appearance_hide',
      payload = { asynchronous = asynchronous },
    })
  end,
}
