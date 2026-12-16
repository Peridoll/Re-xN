local features = {}
local prefix = 'mediora_v2:preferences:'

local function copy(value)
  return json.decode(json.encode(value))
end

local function validValue(setting, value)
  for _, option in ipairs(setting.options or {}) do
    if value == option.value then return true end
  end
  return false
end

local function citizen(source)
  local player = exports.qbx_core:GetPlayer(source)
  return player and player.PlayerData and player.PlayerData.citizenid
end

local function readPreferences(id)
  local raw = GetResourceKvpString(prefix .. id)
  if not raw then return { revision = 0, values = {} } end
  local ok, value = pcall(json.decode, raw)
  if not ok or type(value) ~= 'table' or type(value.values) ~= 'table'
      or type(value.revision) ~= 'number' or value.revision ~= value.revision
      or value.revision < 0 or value.revision % 1 ~= 0 then
    return nil, '設定データを読み込めません。管理者に連絡してください。'
  end
  for _, saved in pairs(value.values) do
    if type(saved) ~= 'table' then return nil, '設定データの形式を確認してください。' end
  end
  return value
end

local function snapshot(source)
  local id = citizen(source)
  if type(id) ~= 'string' or id == '' then return { ok = false, error = 'キャラクターを確認できません。' } end
  local preferences, err = readPreferences(id)
  if not preferences then return { ok = false, error = err } end
  local result = { ok = true, revision = preferences.revision, features = {} }
  for name, definition in pairs(Config.Features) do
    local feature = { label = definition.label, available = false, settings = {} }
    local owner = features[name]
    feature.available = owner ~= nil and GetResourceState(owner) == 'started'
    for key, setting in pairs(definition.settings) do
      local saved = preferences.values[name] and preferences.values[name][key]
      feature.settings[key] = {
        label = setting.label, default = setting.default, options = copy(setting.options),
        value = validValue(setting, saved) and saved or setting.default,
      }
    end
    result.features[name] = feature
  end
  return result
end

exports('registerFeature', function(name)
  local owner = GetInvokingResource()
  if not owner or not Config.Features[name] then return false, 'unknown_feature' end
  if features[name] and features[name] ~= owner then return false, 'feature_owned' end
  features[name] = owner
  TriggerClientEvent('ptech_mediora_core:featuresChanged', -1)
  return true
end)

exports('unregisterFeature', function(name)
  if features[name] ~= GetInvokingResource() then return false end
  features[name] = nil
  TriggerClientEvent('ptech_mediora_core:featuresChanged', -1)
  return true
end)

-- 他のサーバーリソースからも、Tabletを経由せず本人の設定を取得できる。
exports('getPreference', function(source, feature, key)
  local definition = Config.Features[feature]
  local setting = definition and definition.settings[key]
  if not setting then return nil end
  local result = snapshot(source)
  return result.ok and result.features[feature].settings[key].value or setting.default
end)
exports('getFeatureDefaults', function(name)
  return Config.Features[name] and copy(Config.Features[name]) or nil
end)

lib.callback.register('ptech_mediora_core:settings:get', snapshot)
lib.callback.register('ptech_mediora_core:settings:set', function(source, data)
  if type(data) ~= 'table' then return { ok = false, error = '設定内容を確認してください。' } end
  local definition = Config.Features[data.feature]
  local setting = definition and definition.settings[data.key]
  local owner = features[data.feature]
  if not setting or not owner or GetResourceState(owner) ~= 'started' then
    return { ok = false, error = '対象の機能は稼働していません。' }
  end
  if not validValue(setting, data.value) then return { ok = false, error = '設定値を確認してください。' } end
  local id = citizen(source)
  if type(id) ~= 'string' or id == '' then return { ok = false, error = 'キャラクターを確認できません。' } end
  local record, err = readPreferences(id)
  if not record then return { ok = false, error = err } end
  if data.revision ~= record.revision then return { ok = false, error = '設定が更新されています。開き直してください。' } end
  record.values[data.feature] = record.values[data.feature] or {}
  record.values[data.feature][data.key] = data.value
  record.revision = record.revision + 1
  local encoded = json.encode(record)
  local ok = pcall(SetResourceKvp, prefix .. id, encoded)
  if not ok or GetResourceKvpString(prefix .. id) ~= encoded then
    return { ok = false, error = '設定を保存できませんでした。' }
  end
  return snapshot(source)
end)

AddEventHandler('onResourceStop', function(resource)
  local changed = false
  for name, owner in pairs(features) do
    if owner == resource then features[name] = nil; changed = true end
  end
  if changed then TriggerClientEvent('ptech_mediora_core:featuresChanged', -1) end
end)

AddEventHandler('onResourceStart', function(name)
  for _, owner in pairs(features) do
    if owner == name then TriggerClientEvent('ptech_mediora_core:featuresChanged', -1); break end
  end
  if name == GetCurrentResourceName() then TriggerEvent('ptech_mediora_core:registrationRequested') end
end)
