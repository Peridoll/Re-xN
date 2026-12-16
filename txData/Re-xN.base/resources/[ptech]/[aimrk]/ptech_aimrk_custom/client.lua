local config = WeaponCustom
local prefix = 'ptech_aimrk_custom:'
local inventory = exports.ptech_pokit_core
local target
local isOpening = false
local uiReady = false
local pending = false

local function notify(message)
  lib.notify({ title = 'Weapon Custom', description = message, type = 'error' })
end

local function fail(message)
  return { ok = false, message = message }
end

local function weaponAt(slot)
  local items = inventory:GetPlayerItems()
  return items and items[slot]
end

local function matches(weapon, expected)
  return type(weapon) == 'table' and weapon.slot == expected.slot and weapon.name == expected.name
    and type(weapon.metadata) == 'table' and weapon.metadata.serial == expected.serial
end

local function releaseFocus()
  if not target then return end
  target = nil
  SetNuiFocus(false, false)
  SendNUIMessage({ action = 'close' })
  TriggerServerEvent(prefix .. 'close')
end

local function compatibleComponents(weaponHash, parts)
  local compatible = {}
  for _, name in ipairs(parts) do
    local item = inventory:Items(name)
    for _, component in ipairs(item and item.client and item.client.component or {}) do
      if DoesWeaponTakeWeaponComponent(weaponHash, component) then
        compatible[name] = component
        break
      end
    end
  end
  return compatible
end

local function prepareState(ped, selected, state)
  local weaponHash = selected.weaponHash
  local equipped = PlayerPedId() == ped and not IsEntityDead(ped) and GetSelectedPedWeapon(ped) == weaponHash
    and matches(inventory:getCurrentWeapon(), selected)
  local parts = {}
  for _, part in ipairs(state.parts) do
    local component = selected.components[part.name]
    if component then
      parts[#parts + 1] = part
      if equipped and HasPedGotWeaponComponent(ped, weaponHash, component) ~= part.attached then
        if part.attached then
          GiveWeaponComponentToPed(ped, weaponHash, component)
        else
          RemoveWeaponComponentFromPed(ped, weaponHash, component)
        end
        TriggerEvent('ox_inventory:updateWeaponComponent', part.attached and 'added' or 'removed', component, part.name)
      end
    end
  end
  state.parts = parts
  return #parts > 0
end

local function openCustom(weapon, fromInventory)
  if target or isOpening or pending or (not fromInventory and IsNuiFocused()) then return end
  if not uiReady then return notify('画面の読み込み中です。') end

  local parts = weapon and config.weapons[weapon.name]
  if not parts then return notify('対応する武器を選んでください。') end

  local ped = PlayerPedId()
  if IsEntityDead(ped) then return end
  local serial = weapon.metadata and weapon.metadata.serial
  if type(serial) ~= 'string' or serial == '' then
    return notify('シリアル付きの武器を選んでください。')
  end

  local weaponHash = joaat(weapon.name)
  local components = compatibleComponents(weaponHash, parts)
  if not next(components) then return notify('この武器に対応するパーツがありません。') end

  local selected = {
    slot = weapon.slot, serial = serial, name = weapon.name,
    weaponHash = weaponHash, components = components,
  }

  isOpening = true
  if fromInventory then
    local closed = pcall(function() inventory:closeInventory() end)
    if not closed or IsNuiFocused() then
      isOpening = false
      return notify('インベントリを閉じてから開き直してください。')
    end
  end

  local ok, result = pcall(lib.callback.await, prefix .. 'open', false, selected.slot, selected.serial, selected.name)
  isOpening = false
  if not ok or not result or not result.ok then
    return notify(ok and result and result.message or 'インベントリに接続できません。')
  end

  if not matches(weaponAt(selected.slot), selected) or IsNuiFocused()
    or PlayerPedId() ~= ped or IsEntityDead(ped) then
    TriggerServerEvent(prefix .. 'close')
    return
  end

  if not prepareState(ped, selected, result.state) then
    TriggerServerEvent(prefix .. 'close')
    return notify('この武器に対応するパーツがありません。')
  end
  target = selected
  SetNuiFocusKeepInput(false)
  SetNuiFocus(true, true)
  SendNUIMessage({ action = 'open', state = result.state })

  CreateThread(function()
    while target == selected do
      if PlayerPedId() ~= ped or IsEntityDead(ped) then
        releaseFocus()
        break
      end
      Wait(200)
    end
  end)
end

RegisterCommand(config.command, function()
  openCustom(inventory:getCurrentWeapon(), false)
end, false)

exports('supportsWeapon', function(name)
  return config.weapons[name] ~= nil
end)

exports('openFromSlot', function(slot)
  if type(slot) ~= 'number' then return end
  local weapon = weaponAt(slot)
  CreateThread(function()
    openCustom(weapon, true)
  end)
end)

AddEventHandler('ox_inventory:updateInventory', function(changes)
  if target and type(changes) == 'table' and changes[target.slot] ~= nil
    and not matches(changes[target.slot], target) then
    releaseFocus()
  end
end)

RegisterNUICallback('ready', function(_, reply)
  uiReady = true
  reply({ ok = true })
end)

RegisterNUICallback('apply', function(data, reply)
  local selected = target
  if not selected or pending or type(data) ~= 'table'
    or type(data.name) ~= 'string' or not selected.components[data.name]
    or (data.action ~= 'attach' and data.action ~= 'detach') then
    return reply(fail('現在は操作できません。'))
  end

  local ped = PlayerPedId()
  if not matches(weaponAt(selected.slot), selected) or IsEntityDead(ped) then
    releaseFocus()
    return reply(fail('対象の武器が移動しました。'))
  end

  pending = true
  local ok, result = pcall(lib.callback.await, prefix .. 'apply', false, data.action, data.name)
  pending = false

  if ok and result and result.state then
    prepareState(ped, selected, result.state)
  end
  reply(ok and result or fail('結果を確認できません。画面を開き直してください。'))
end)

RegisterNUICallback('close', function(_, reply)
  releaseFocus()
  reply({ ok = true })
end)

AddEventHandler('onResourceStop', function(name)
  if name == GetCurrentResourceName() or name == 'ptech_pokit_core' then releaseFocus() end
end)
