local config = WeaponCustom
local prefix = 'ptech_aimrk_custom:'
local inventory = exports.ptech_pokit_core
local opened = {}

local messages = {
  busy = 'インベントリを操作中です。少し待ってから試してください。',
  weapon_changed = '武器が変更されました。画面を開き直してください。',
  occupied = '同じ取り付け枠に別のパーツが付いています。',
  unavailable = 'この武器に対応するパーツを確認できません。',
  no_part = '持ち物に対応するパーツがありません。',
  inventory_full = '持ち物に空きがなく、パーツを取り外せません。',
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
  local counts, installed, occupied = {}, {}, {}
  for _, item in pairs(inventory:GetInventoryItems(source) or {}) do
    if config.parts[item.name] and next(item.metadata or {}) == nil then
      counts[item.name] = (counts[item.name] or 0) + item.count
    end
  end
  for _, name in ipairs(weapon.metadata.components or {}) do
    installed[name] = true
    local part = inventory:Items(name)
    if part and part.type then occupied[part.type] = true end
  end

  local parts = {}
  for _, name in ipairs(config.weapons[weapon.name]) do
    local part = inventory:Items(name)
    if part and part.component then
      local definition = config.parts[name]
      parts[#parts + 1] = {
        name = name,
        label = definition.label,
        image = definition.image,
        attached = installed[name] == true,
        occupied = not installed[name] and occupied[part.type] == true,
        count = counts[name] or 0,
      }
    end
  end
  if #parts == 0 then return end

  return {
    weaponName = weapon.name,
    weaponLabel = weapon.label,
    weaponWeight = weapon.weight,
    parts = parts,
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

lib.callback.register(prefix .. 'apply', function(source, action, name)
  local session = opened[source]
  if not session or not playerWeapon(source, session.slot, session.serial, session.name) then
    return fail(messages.weapon_changed)
  end
  if (action ~= 'attach' and action ~= 'detach') or type(name) ~= 'string'
    or not lib.table.contains(config.weapons[session.name], name) then
    return fail(messages.unavailable)
  end

  local attach = action == 'attach'
  local ok, reason = inventory:SetInventoryWeaponComponent(source, session.slot, session.serial, name, attach)

  local updated = playerWeapon(source, session.slot, session.serial, session.name)
  if not updated then return fail(messages.weapon_changed) end
  local state = snapshot(source, updated)
  if not state then return fail(messages.unavailable) end

  if not ok then return fail(messages[reason] or 'パーツを変更できませんでした。', state) end
  local label = config.parts[name].label
  return {
    ok = true,
    state = state,
    message = attach and (label .. 'を取り付けました。') or (label .. 'を持ち物に戻しました。'),
  }
end)

RegisterNetEvent(prefix .. 'close', function()
  opened[source] = nil
end)

AddEventHandler('playerDropped', function()
  opened[source] = nil
end)
