local resource = GetCurrentResourceName()
local settingsKey = 'voice_levels_v1'
local pma = exports['pma-voice']
local channels = {
  radio = { get = 'getRadioVolume', set = 'setRadioVolume', convar = 'voice_defaultRadioVolume', default = 60 },
  call = { get = 'getCallVolume', set = 'setCallVolume', convar = 'voice_defaultCallVolume', default = 60 },
  click_on = { get = 'getMicClickOnVolume', set = 'setMicClickOnVolume', convar = 'voice_onClickVolume', default = 10 },
  click_off = { get = 'getMicClickOffVolume', set = 'setMicClickOffVolume', convar = 'voice_offClickVolume', default = 3 },
}
local levels = {}
local opened = false
local saving = false

local function volume(value)
  if type(value) ~= 'number' or value ~= value or value < 0 or value > 100 then return end
  return math.floor(value + 0.5)
end

local encoded = GetResourceKvpString(settingsKey)
if encoded == nil and type(GetExternalKvpString) == 'function' then
  encoded = GetExternalKvpString('ptech_soundmixer', settingsKey)
end
if encoded then
  local ok, saved = pcall(json.decode, encoded)
  if ok and type(saved) == 'table' then
    for id in pairs(channels) do
      levels[id] = volume(saved[id])
    end
  end
end

local function save()
  if not saving then return end
  saving = false
  SetResourceKvp(settingsKey, json.encode(levels))
end

local function queueSave()
  if saving then return end
  saving = true
  SetTimeout(250, save)
end

local function sendState(action)
  local available = GetResourceState('pma-voice') == 'started'
  local values = {}
  for id, channel in pairs(channels) do
    values[id] = available and volume(pma[channel.get](pma))
      or levels[id] or GetConvarInt(channel.convar, channel.default)
  end
  SendNUIMessage({
    action = action,
    values = values,
    voiceAvailable = available,
    micClicks = available and pma:getMicClicks(),
  })
end

local function restoreVoice()
  if GetResourceState('pma-voice') ~= 'started' then return end
  for id, value in pairs(levels) do
    pma[channels[id].set](pma, value)
  end
end

local function close()
  if not opened then return end
  opened = false
  SetNuiFocus(false, false)
  SendNUIMessage({ action = 'hide' })
  save()
end

exports('getSavedVoiceVolume', function(id)
  return levels[id]
end)

AddEventHandler('pma-voice:volumeChanged', function(id, value)
  if GetInvokingResource() ~= 'pma-voice' or not channels[id] then return end
  value = volume(value)
  if not value then return end
  if levels[id] ~= value then
    levels[id] = value
    queueSave()
  end
  if opened then
    SendNUIMessage({ action = 'level', id = id, value = value })
  end
end)

AddEventHandler('pma-voice:micClicksChanged', function(enabled)
  if opened and GetInvokingResource() == 'pma-voice' then
    SendNUIMessage({ action = 'micClicks', enabled = enabled })
  end
end)

RegisterCommand('soundmixer', function()
  if opened then
    close()
    return
  end
  if IsNuiFocused() or IsPauseMenuActive() then return end
  opened = true
  SetNuiFocus(true, true)
  sendState('show')
end, false)

RegisterNUICallback('ready', function(_, cb)
  if opened then sendState('show') end
  cb({})
end)

RegisterNUICallback('close', function(_, cb)
  close()
  cb({})
end)

RegisterNUICallback('setVoice', function(data, cb)
  local channel = type(data) == 'table' and channels[data.id]
  local value = channel and volume(data.value)
  if not opened or not value or GetResourceState('pma-voice') ~= 'started' then
    cb({ ok = false })
    return
  end
  pma[channel.set](pma, value)
  cb({ ok = true })
end)

RegisterNUICallback('resetVoice', function(_, cb)
  if not opened or GetResourceState('pma-voice') ~= 'started' then
    cb({ ok = false })
    return
  end
  for _, channel in pairs(channels) do
    pma[channel.set](pma, GetConvarInt(channel.convar, channel.default))
  end
  cb({ ok = true })
end)

AddEventHandler('onClientResourceStart', function(name)
  if name ~= resource and name ~= 'pma-voice' then return end
  restoreVoice()
  if opened then sendState('state') end
end)

AddEventHandler('onClientResourceStop', function(name)
  if name == resource then
    close()
    save()
  elseif name == 'pma-voice' and opened then
    SendNUIMessage({ action = 'voiceStopped' })
  end
end)
