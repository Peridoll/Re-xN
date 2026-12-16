local status = Aimrk
local profiles = status.profiles
local prefix = status.prefix
local command = status.adminCommand
local overrides, revisions = {}, {}

local migrationKey = 'migrated_weapon_status_v1'
local legacyResource = 'ptech_pokit_weapon_status'

-- The archived reader is only needed when importing a database that predates Aimrk.
if GetResourceKvpInt(migrationKey) ~= 1 and GetResourceState(legacyResource) == 'started' then
  local legacy = exports[legacyResource]
  for name in pairs(profiles) do
    if GetResourceKvpString(name) == nil then
      local stored = legacy:GetLegacyProfile(name)
      if stored then
        SetResourceKvp(name, stored)
        assert(GetResourceKvpString(name) == stored, ('[Aimrk] Could not migrate %s'):format(name))
      end
    end
  end

  SetResourceKvpInt(migrationKey, 1)
  assert(GetResourceKvpInt(migrationKey) == 1, '[Aimrk] Could not record the profile migration')
end

exports('GetUsage', status.usage)
exports('GetWeaponProfile', function(name)
  return status.getWeaponProfile(name, overrides)
end)

for name, profile in pairs(profiles) do
  local stored = GetResourceKvpString(name)
  if stored then
    local ok, decoded = pcall(json.decode, stored)
    if ok and type(decoded) == 'table' then
      local values = {}
      for _, field in ipairs(AimrkConfig.fields) do
        if profile.defaults[field.key] ~= nil then
          values[field.key] = status.normalize(field, decoded[field.key])
        end
      end
      if next(values) then overrides[name] = values end
    else
      print(('[Aimrk] Could not read saved parameters for %s'):format(name))
    end
  end
end

lib.callback.register(prefix .. 'snapshot', function()
  return { overrides = overrides, revisions = revisions }
end)

lib.callback.register(prefix .. 'save', function(source, name, revision, values)
  if not IsPlayerAceAllowed(source, 'command.' .. command) then return false, '調整権限がありません。' end

  local profile = type(name) == 'string' and profiles[name]
  if not profile or not next(profile.defaults) or type(values) ~= 'table' then
    return false, '性能を調整できる武器を選んでください。'
  end

  local currentRevision = revisions[name] or 0
  if revision ~= currentRevision then return false, '設定が更新されました。画面を開き直してください。' end

  local changed = {}
  for _, field in ipairs(AimrkConfig.fields) do
    local default = profile.defaults[field.key]
    if default ~= nil then
      local value = status.normalize(field, values[field.key])
      if value == nil then return false, ('%sの値を確認してください。'):format(field.label) end
      if value ~= default then changed[field.key] = value end
    end
  end

  if next(changed) then
    local encoded = json.encode(changed)
    SetResourceKvp(name, encoded)
    if GetResourceKvpString(name) ~= encoded then return false, '設定を保存できませんでした。' end
    overrides[name] = changed
  else
    DeleteResourceKvp(name)
    if GetResourceKvpString(name) ~= nil then return false, '設定を保存できませんでした。' end
    overrides[name] = nil
  end

  revisions[name] = currentRevision + 1
  TriggerClientEvent(prefix .. 'updated', -1, name, changed, revisions[name])
  return true
end)

RegisterCommand(command, function(source)
  if source > 0 then TriggerClientEvent(prefix .. 'admin', source) end
end, true)
