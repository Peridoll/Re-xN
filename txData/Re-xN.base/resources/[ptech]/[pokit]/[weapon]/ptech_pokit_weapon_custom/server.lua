local config = WeaponCustom
local prefix = 'ptech_pokit_weapon_custom:'
local inventory = exports.ptech_pokit_core
local opened = {}

local messages = {
  busy = 'インベントリを操作中です。少し待ってから試してください。',
  weapon_changed = '武器が変更されました。画面を開き直してください。',
  occupied = 'ライト枠にはすでに別のパーツが付いています。',
  unavailable = 'ライトの定義を確認できません。',
  no_part = '持ち物に装着できるライトがありません。',
  inventory_full = '持ち物に空きがないため、ライトは装着したままです。',
}

local function fail(message, state)
  return { ok = false, message = message, state = state }
end

local function playerWeapon(source, slot, serial, name)
  if type(slot) ~= 'number' or slot < 1 or slot % 1 ~= 0
    or type(serial) ~= 'string' or serial == '' or type(name) ~= 'string' or not config.weapons[name] then return end

  local weapon = inventory:GetSlot(source, slot)
  local metadata = weapon and weapon.metadata
  if weapon and weapon.name == name and weapon.count == 1
    and metadata and metadata.serial == serial then
    return weapon
  end
end

local function snapshot(source, weapon)
  local light = inventory:Items(config.light)
  if not light or not light.component then return end

  local count = 0
  for _, item in pairs(inventory:GetInventoryItems(source) or {}) do
    if item.name == config.light and next(item.metadata or {}) == nil then count = count + item.count end
  end

  local attached = false
  for _, name in ipairs(weapon.metadata.components or {}) do
    if name == config.light then
      attached = true
      break
    end
  end

  return {
    weaponName = weapon.name,
    weaponLabel = config.weapons[weapon.name].title,
    wearSeed = weapon.metadata.serial,
    usage = exports.ptech_pokit_weapon_status:GetUsage(weapon.metadata.pockitShotsFired),
    partLabel = config.partTitle,
    weaponWeight = weapon.weight,
    partWeight = light.weight,
    attached = attached,
    partCount = count,
  }
end

lib.callback.register(prefix .. 'open', function(source, slot, serial, name)
  opened[source] = nil
  local weapon = playerWeapon(source, slot, serial, name)
  if not weapon then return fail(messages.weapon_changed) end

  local state = snapshot(source, weapon)
  if not state then return fail(messages.unavailable) end
  opened[source] = { slot = weapon.slot, serial = weapon.metadata.serial, name = weapon.name }
  return { ok = true, state = state }
end)

lib.callback.register(prefix .. 'apply', function(source, action)
  if action ~= 'attach' and action ~= 'detach' then return fail('操作を確認できません。') end

  local session = opened[source]
  if not session or not playerWeapon(source, session.slot, session.serial, session.name) then
    return fail(messages.weapon_changed)
  end

  local attach = action == 'attach'
  local ok, reason = inventory:SetInventoryWeaponComponent(source, session.slot, session.serial, config.light, attach)

  local updated = playerWeapon(source, session.slot, session.serial, session.name)
  if not updated then return fail(messages.weapon_changed) end
  local state = snapshot(source, updated)
  if not state then return fail(messages.unavailable) end

  if not ok then return fail(messages[reason] or 'ライトを変更できませんでした。', state) end
  return {
    ok = true,
    state = state,
    message = attach and 'ライトを取り付けました。' or 'ライトを持ち物に戻しました。',
  }
end)

RegisterNetEvent(prefix .. 'close', function()
  opened[source] = nil
end)

AddEventHandler('playerDropped', function()
  opened[source] = nil
end)
