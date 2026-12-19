local skinResource = 'ptech_nexory_phone'

RegisterNUICallback('ptechGetPhoneSkin', function(_, cb)
  cb({ enabled = GetResourceState(skinResource) == 'started' })
end)

AddEventHandler('onClientResourceStart', function(resource)
  if resource == skinResource then
    SendNUIMessage({ action = 'ptech:phoneSkin', enabled = true })
  end
end)

AddEventHandler('onClientResourceStop', function(resource)
  if resource == skinResource then
    SendNUIMessage({ action = 'ptech:phoneSkin', enabled = false })
  end
end)
