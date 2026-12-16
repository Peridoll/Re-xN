local resource = GetCurrentResourceName()
local settingsKey = 'theme_profiles_v1'
local opened = false
local session = 0

local encoded = GetResourceKvpString(settingsKey)
local decoded, saved = pcall(json.decode, encoded or '{}')
local state = PtechThemes.restore(decoded and saved)

local function publish()
  TriggerEvent('ptech:nexory_theme:changed', PtechThemes.getVariables(state))
end

local function snapshot()
  return { active = state.active, presets = PtechThemes.presets, profiles = state.profiles, session = session }
end

local function close()
  if not opened then return end
  opened = false
  SetNuiFocus(false, false)
  SendNUIMessage({ action = 'close', session = session })
end

exports('getVariables', function()
  return PtechThemes.getVariables(state)
end)

RegisterCommand('ptech_theme', function()
  if opened then close(); return end
  if IsNuiFocused() or IsPauseMenuActive() then return end
  opened = true
  session = session + 1
  SetNuiFocus(true, true)
  SendNUIMessage({ action = 'open', state = snapshot() })
end, false)

RegisterNUICallback('ready', function(_, cb)
  cb(opened and { state = snapshot() } or {})
end)

RegisterNUICallback('close', function(_, cb)
  close()
  cb({ ok = true })
end)

RegisterNUICallback('changeTheme', function(request, cb)
  if not opened or type(request) ~= 'table' or request.session ~= session then
    cb({ error = 'テーマ設定を開き直してください。' })
    return
  end
  local nextState, errorMessage = PtechThemes.apply(state, request)
  if not nextState then cb({ error = errorMessage }); return end
  local stored = pcall(function()
    SetResourceKvp(settingsKey, json.encode(nextState))
  end)
  if not stored then cb({ error = 'テーマをこの端末に保存できませんでした。' }); return end
  state = nextState
  publish()
  cb({ state = snapshot() })
end)

AddEventHandler('onClientResourceStart', function(name)
  if name == resource then publish() end
end)

AddEventHandler('onClientResourceStop', function(name)
  if name == resource then close() end
end)
