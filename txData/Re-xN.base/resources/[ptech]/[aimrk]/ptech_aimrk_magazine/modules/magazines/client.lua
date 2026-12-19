local Magazines = require 'pockit.magazines.shared'
local Items = require 'modules.items.client'

local errors = {
  mixed = '同じマガジンに異なる弾種は詰められません',
  ammo_type = 'このマガジンには選んだ特殊弾を詰められません',
  busy = '今はマガジンを操作できません',
  invalid = 'マガジンの状態を確認できません',
  equip = '対応する銃を手に持ってください',
  mismatch = 'この銃には対応していないマガジンです',
  full = 'このマガジンは満タンです',
  no_ammo = '対応する弾薬を持っていません',
  empty = 'マガジンが空です。右クリックの「弾を詰める」で補充してください',
  not_equipped = '装備欄のマガジンスロットにセットしてください',
  use_equipment = 'マガジンを装備欄にセットし、リロードキーで装填してください',
  no_spare = '装填済みの予備マガジンがありません',
  space = 'インベントリの空きが足りません',
}

function Magazines.notifyError(reason)
  lib.notify({ type = 'error', description = errors[reason] or errors.invalid })
end

local filling = false
function Magazines.fill(slot, ammoType, selection)
  if filling or lib.progressActive() then return false end
  filling = true
  local overlay = {}
  local ok, success, rounds, capacity = pcall(function()
    local started, plan = lib.callback.await('ptech_pokit_weapon:fillMagazine', false, slot, ammoType, selection)
    if not started then return false, plan end
    overlay.capacity = plan.capacity
    AimrkReloadOverlay.begin(overlay, plan.from, plan.target, plan.duration)
    local finished = lib.progressBar({
      duration = plan.duration,
      label = 'マガジンに弾を詰めています',
      canCancel = true,
      disable = { combat = true, sprint = true },
    })
    if not finished then return false end
    return lib.callback.await('ptech_pokit_weapon:fillMagazine', false, slot, ammoType, selection, plan.id)
  end)
  filling = false
  AimrkReloadOverlay.finish(overlay, ok and success and rounds or nil)
  if ok and success then
    lib.notify({ type = 'success', description = ('マガジンに装填しました (%d/%d)'):format(rounds, capacity) })
  elseif not ok or rounds then
    Magazines.notifyError(ok and rounds or 'invalid')
  end
  return ok and success == true
end

function Magazines.useLooseAmmo()
  lib.notify({ type = 'inform', description = '予備マガジンの「弾を詰める」で補充し、リロードキーで交換してください' })
end

local function changeComponent(weapon, variant, remove)
  if variant == Magazines.standard then
    if not remove then
      local definition = Items[weapon.name]
      local model = definition and definition.model or weapon.name
      local component = ('%s_CLIP_01'):format(model:gsub('WEAPON_', 'COMPONENT_'))
      if DoesWeaponTakeWeaponComponent(weapon.hash, component) then
        GiveWeaponComponentToPed(cache.ped, weapon.hash, component)
      end
    end
    return
  end
  local definition = Items[variant]
  for _, component in ipairs(definition and definition.client and definition.client.component or {}) do
    if DoesWeaponTakeWeaponComponent(weapon.hash, component) then
      if remove then
        RemoveWeaponComponentFromPed(cache.ped, weapon.hash, component)
      else
        GiveWeaponComponentToPed(cache.ped, weapon.hash, component)
      end
    end
  end
end

local function changeSpecialAmmo(weapon, ammoType, remove)
  if not ammoType then return end
  local model = Items[weapon.name].model
  local component = ('%s_CLIP_%s'):format(model:gsub('WEAPON_', 'COMPONENT_'), ammoType:upper())
  if not DoesWeaponTakeWeaponComponent(weapon.hash, component) then return end
  if remove then
    RemoveWeaponComponentFromPed(cache.ped, weapon.hash, component)
  else
    GiveWeaponComponentToPed(cache.ped, weapon.hash, component)
  end
end

function Magazines.applyClip(weapon, before)
  local metadata = weapon.metadata
  local variant = metadata.pockitMagazine.variant
  local specialAmmo = metadata.specialAmmo

  if before then
    local previousVariant = Magazines.installedVariant(weapon.name, before)
    if previousVariant == variant and before.specialAmmo == specialAmmo then return end

    if before.specialAmmo then
      changeSpecialAmmo(weapon, before.specialAmmo, true)
    else
      changeComponent(weapon, previousVariant, true)
    end
  end

  if specialAmmo then
    changeSpecialAmmo(weapon, specialAmmo, false)
  else
    changeComponent(weapon, variant, false)
  end
end

function Magazines.loadedRounds(weapon)
  local ped = cache.ped
  local total = GetAmmoInPedWeapon(ped, weapon.hash)
  local rounds = math.min(Magazines.rounds(weapon.metadata.ammo), Magazines.rounds(total))
  local hasClip, inClip = GetAmmoInClip(ped, weapon.hash)
  return hasClip and math.min(rounds, Magazines.rounds(inClip)) or rounds
end

function Magazines.requestSwap(weapon, mode, entry)
  local before = weapon.metadata
  local rounds = Magazines.loadedRounds(weapon)
  local done, updated = lib.callback.await('ptech_pokit_weapon:swapMagazine', false, weapon.slot,
    before.pockitMagazine and before.pockitMagazine.revision, rounds, entry and entry.slot, mode or 'auto',
    entry and Magazines.selection(entry))
  if not done then return nil, updated end
  return before, updated
end

function Magazines.applySwap(weapon, before, updated)
  local ped = cache.ped
  if GetSelectedPedWeapon(ped) ~= weapon.hash then return end
  weapon.pockitReloading = true
  weapon.metadata = updated
  weapon.timer = 0
  SetWeaponsNoAutoreload(true)
  Magazines.applyClip(weapon, before)
  SetPedAmmo(ped, weapon.hash, updated.ammo)
  SetAmmoInClip(ped, weapon.hash, 0)
  TaskReloadWeapon(ped, true)

  local deadline = GetGameTimer() + 3000
  Wait(150)
  while cache.ped == ped and weapon.timer and IsPedReloading(ped) and GetGameTimer() < deadline do Wait(0) end
  if cache.ped == ped and weapon.timer and GetSelectedPedWeapon(ped) == weapon.hash then
    SetPedAmmo(ped, weapon.hash, updated.ammo)
    SetAmmoInClip(ped, weapon.hash, updated.ammo)
  end
end

local standaloneButtons = {}

function Magazines.setEquipmentAvailable(available)
  for item, buttons in pairs(standaloneButtons) do
    for i = #item.buttons, 1, -1 do
      if item.buttons[i] == buttons.button then
        table.remove(item.buttons, i)
      end
    end
    if not available then
      local index = math.min(buttons.index, #item.buttons + 1)
      table.insert(item.buttons, index, buttons.button)
    end
  end
end

function Magazines.registerButtons(inventory, manualSwap)
  for name, item in pairs(Items) do
    if Magazines.isMagazine(name) then
      item.buttons = item.buttons or {}
      standaloneButtons[item] = {
        index = #item.buttons + 1,
        button = { label = '装填', action = function(slot)
          manualSwap(inventory()[slot])
        end },
      }

      item.buttons[#item.buttons + 1] = { group = '弾を詰める', label = '通常弾', action = function(slot)
        local magazine = inventory()[slot]
        if magazine then Magazines.fill(slot, 'standard', Magazines.selection(magazine)) end
      end }
    end
  end
  Magazines.setEquipmentAvailable(StorageEquipmentRules ~= nil)
end

local function horizontalMagazines(equipment, weapon, inventory)
  local choices, previews = {}, {}
  local ammoRows = equipment.ammoRows(inventory)
  for _, slot in ipairs(equipment.slots) do
    if slot.orientation == 'horizontal' and equipment.available(slot.id, ammoRows) then
      for _, entry in pairs(inventory) do
        local equipped = entry.metadata.pockitEquipment
        if equipped and equipped.id == slot.id and Magazines.canSwap(entry, weapon.name) then
          choices[#choices + 1] = entry
          previews[#previews + 1] = {
            slot = entry.slot,
            image = Items[entry.name].client and Items[entry.name].client.image,
            label = entry.metadata.label or entry.label,
            count = entry.metadata.ammo,
          }
          break
        end
      end
    end
  end
  return choices, previews
end

local reloadPress

function Magazines.press(weapon, inventory, canContinue, swap)
  if reloadPress then return end
  local equipment = StorageEquipmentRules
  if not equipment or equipment.ammoRows(inventory()) < 2 then return swap(false) end
  local press = { started = GetGameTimer() }
  reloadPress = press

  CreateThread(function()
    local choices, selected
    while equipment == StorageEquipmentRules and equipment.ammoRows(inventory()) >= 2 and not press.released and canContinue(weapon) do
      if not choices and GetGameTimer() - press.started >= equipment.holdMs then
        local previews
        choices, previews = horizontalMagazines(equipment, weapon, inventory())
        selected = 1
        if #choices > 0 then
          SendNUIMessage({ action = 'pockitEquipment:wheel', data = {
            label = 'マガジン選択', slots = previews, selected = selected,
          } })
        else
          Magazines.notifyError('no_spare')
        end
      end
      if choices and #choices > 0 then
        for control = 14, 17 do DisableControlAction(0, control, true) end
        local step = IsDisabledControlJustPressed(0, 15) and -1 or
          (IsDisabledControlJustPressed(0, 14) and 1 or 0)
        if step ~= 0 then
          selected = (selected + step - 1) % #choices + 1
          SendNUIMessage({ action = 'pockitEquipment:select', data = selected })
        end
      end
      Wait(0)
    end

    if choices and #choices > 0 then SendNUIMessage({ action = 'pockitEquipment:closeWheel' }) end
    reloadPress = nil
    if equipment ~= StorageEquipmentRules or not press.released or not canContinue(weapon) then return end
    if choices then
      if choices[selected] then swap(false, 'horizontal', choices[selected]) end
    else
      swap(false)
    end
  end)
end

function Magazines.release()
  if reloadPress then reloadPress.released = true end
end

return Magazines
