local status = Aimrk
local prefix = status.prefix
local fields = AimrkConfig.fields
local inventory = exports.ptech_pokit_core
local overrides, revisions, originals = {}, {}, {}
local isEditing = false
local ready = false
local stopping = false

exports('GetWeaponProfile', function(name)
  if ready then return status.getWeaponProfile(name, overrides) end
end)

local function notify(message, kind)
  lib.notify({ title = 'Aimrk', description = message, type = kind or 'error' })
end

local liveTuning = {
  damage = { get = GetWeaponDamageModifier, set = SetWeaponDamageModifier },
  recoil = { get = GetWeaponRecoilShakeAmplitude, set = SetWeaponRecoilShakeAmplitude },
}

local function applyLive(name, profile)
  if not profile.group.tuneLive then return end

  local hash = joaat(name)
  if not IsWeaponValid(hash) then return end

  local baseline = originals[name] or {}
  local values = status.resolve(profile, overrides[name])
  for key, native in pairs(liveTuning) do
    local percent = values[key]
    if native.get and native.set and percent and (percent ~= 100 or baseline[key] ~= nil) then
      if baseline[key] == nil then baseline[key] = native.get(hash) end
      if baseline[key] ~= nil then native.set(hash, baseline[key] * percent / 100) end
    end
  end
  if next(baseline) then originals[name] = baseline end
end

local function receive(name, values, revision)
  local profile = status.profiles[name]
  if not profile or (revisions[name] or -1) >= revision then return end

  overrides[name] = values
  revisions[name] = revision
  if ready then applyLive(name, profile) end
end

RegisterNetEvent(prefix .. 'updated', function(name, values, revision)
  if source ~= 65535 then return end
  receive(name, values, revision)
end)

local function request(action, ...)
  local ok, result, message = pcall(lib.callback.await, prefix .. action, false, ...)
  if not ok then return nil, 'サーバーと通信できませんでした。' end
  return result, message
end

CreateThread(function()
  local snapshot
  for attempt = 1, 3 do
    snapshot = request('snapshot')
    if snapshot then break end
    if attempt < 3 then Wait(1000) end
  end
  if not snapshot then
    print('[Aimrk] Could not load the tuning snapshot')
    return
  end

  for name, profile in pairs(status.profiles) do
    receive(name, snapshot.overrides[name], snapshot.revisions[name] or 0)
    applyLive(name, profile)
  end
  ready = true
end)

local function canOpen()
  if ready then return true end
  notify('武器の性能設定を読み込めませんでした。')
  return false
end

local function weaponLabel(name)
  local item = inventory:Items(name)
  return item and item.label or name
end

local function showProfile(item)
  local profile = status.profiles[item.name]
  if not profile then return notify('この武器の性能は未設定です。') end

  local options = {}
  local metadata = item.metadata or {}
  local definition = inventory:Items(item.name)
  if definition and definition.ammoname and not definition.throwable then
    local durability = math.max(0, math.min(100, metadata.durability or 100))
    local condition = durability == 0 and '0%　故障中' or ('%.1f%%'):format(durability)
    options[#options + 1] = { title = '耐久度', description = condition, readOnly = true }

    local progress, shots = status.usage(metadata.pockitShotsFired)
    options[#options + 1] = {
      title = '使い込み', description = ('%d%%　累計 %d 発'):format(progress, shots),
      progress = progress, readOnly = true,
    }
  end

  local values = status.resolve(profile, overrides[item.name])
  for _, field in ipairs(fields) do
    local value = values[field.key]
    if value ~= nil then
      local title = field.label
      if not status.isLive(profile, field.key) and (field.key == 'damage' or field.key == 'recoil') then
        title = title .. 'の目標'
      end
      local number = ('%.' .. field.decimals .. 'f'):format(value)
      options[#options + 1] = { title = title, description = number .. field.unit, readOnly = true }
    end
  end
  if #options == 0 then options[1] = { title = '性能項目なし', readOnly = true } end

  lib.registerContext({ id = prefix .. 'view', title = item.label or weaponLabel(item.name), options = options })
  lib.showContext(prefix .. 'view')
end

exports('openFromSlot', function(slot)
  if not canOpen() then return end

  local items = inventory:GetPlayerItems()
  local item = items and items[slot]
  if not item then return end
  local serial = item.metadata and item.metadata.serial

  CreateThread(function()
    inventory:closeInventory()
    if not IsNuiFocused() then
      local current = inventory:GetPlayerItems()
      local updated = current and current[slot]
      if updated and updated.name == item.name and (updated.metadata and updated.metadata.serial) == serial then
        showProfile(updated)
      end
    end
  end)
end)

local function editProfile(name, returnMenu)
  local profile = status.profiles[name]
  local effective = status.resolve(profile, overrides[name])
  local revision = revisions[name] or 0
  local inputFields, keys = {}, {}

  for _, field in ipairs(fields) do
    local value = effective[field.key]
    if value ~= nil then
      local initial = ('初期値 %s%s'):format(profile.defaults[field.key], field.unit)
      inputFields[#inputFields + 1] = {
        type = 'number', label = ('%s（%s）'):format(field.label, field.unit),
        description = initial .. (status.isLive(profile, field.key) and ' • 即時反映' or ' • 目標値'),
        default = value, required = true, min = field.min, max = field.max, step = 10 ^ -field.decimals,
      }
      keys[#keys + 1] = field.key
    end
  end

  inputFields[#inputFields + 1] = { type = 'checkbox', label = 'この武器を初期値に戻す' }
  isEditing = true
  local input = lib.inputDialog(weaponLabel(name), inputFields)
  isEditing = false
  if stopping then return end
  if input then
    local values = {}
    for index, key in ipairs(keys) do
      values[key] = input[#inputFields] and profile.defaults[key] or input[index]
    end
    local saved, message = request('save', name, revision, values)
    notify(saved and '性能設定を保存しました。' or (message or '設定を保存できませんでした。'),
      saved and 'success' or 'error')
  end
  lib.showContext(returnMenu)
end

RegisterNetEvent(prefix .. 'admin', function()
  if source ~= 65535 or IsNuiFocused() or not canOpen() then return end

  local adminMenu = prefix .. 'groups'
  local groupOptions = {}
  for index, group in ipairs(AimrkConfig.groups) do
    local options = {}
    local menu = adminMenu .. ':' .. index
    for name, values in pairs(group.weapons) do
      if next(values) then
        options[#options + 1] = {
          title = weaponLabel(name), description = name,
          onSelect = function() editProfile(name, menu) end,
        }
      end
    end
    if #options > 0 then
      table.sort(options, function(left, right) return left.title < right.title end)
      lib.registerContext({ id = menu, title = group.label, menu = adminMenu, options = options })
      groupOptions[#groupOptions + 1] = { title = group.label, menu = menu }
    end
  end
  lib.registerContext({ id = adminMenu, title = '武器性能を調整', options = groupOptions })
  lib.showContext(adminMenu)
end)

AddEventHandler('onResourceStop', function(resource)
  if resource ~= GetCurrentResourceName() then return end
  stopping = true

  for name, baseline in pairs(originals) do
    local hash = joaat(name)
    for key, value in pairs(baseline) do liveTuning[key].set(hash, value) end
  end

  local opened = lib.getOpenContextMenu()
  if opened and opened:sub(1, #prefix) == prefix then lib.hideContext(false) end
  if isEditing then lib.closeInputDialog() end
end)
