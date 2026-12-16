RegisterNUICallback('ptechGetCallVolume', function(_, cb)
  if GetResourceState('pma-voice') ~= 'started' then
    cb({})
    return
  end
  local saved
  if GetResourceState('ptech_nexory_soundmixer') == 'started' then
    saved = exports.ptech_nexory_soundmixer:getSavedVoiceVolume('call')
  end
  cb({
    value = exports['pma-voice']:getCallVolume(),
    saved = saved ~= nil,
  })
end)

AddEventHandler('pma-voice:volumeChanged', function(id, value)
  if id == 'call' and GetInvokingResource() == 'pma-voice' then
    SendNUIMessage({ action = 'ptech:callVolume', value = value })
  end
end)
