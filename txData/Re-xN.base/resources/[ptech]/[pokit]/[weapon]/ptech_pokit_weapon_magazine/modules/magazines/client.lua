local Magazines = require 'pockit.magazines.shared'
local Items = require 'modules.items.client'

local Equipment = StorageEquipment and require 'modules.equipment.shared'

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
  no_spare = '装填済みの予備マガジンがありません',
  space = 'インベントリの空きが足りません',
}

local function notifyError(reason)
  lib.notify({ type = 'error', description = errors[reason] or errors.invalid })
end

function Magazines.fill(slot, ammoType)
  local success, rounds, capacity = lib.callback.await('ptech_pokit_weapon:fillMagazine', 300, slot, ammoType)
  if success then
    lib.notify({ type = 'success', description = ('マガジンに装填しました (%d/%d)'):format(rounds, capacity) })
  else
    notifyError(rounds)
  end
end

function Magazines.useLooseAmmo()
  lib.notify({ type = 'inform', description = '予備マガジンを右クリックして「弾を詰める」を選び、使用するとリロードできます' })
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

function Magazines.requestSwap(weapon, silent, mode, entry)
  local before = weapon.metadata
  local rounds = GetAmmoInPedWeapon(cache.ped, weapon.hash)
  local done, updated = lib.callback.await('ptech_pokit_weapon:swapMagazine', false, weapon.slot,
    before.pockitMagazine.revision, rounds, entry and entry.slot, mode or 'auto',
    entry and Magazines.selection(entry))
  if not done then
    if not silent then notifyError(updated) end
    return
  end
  return before, updated
end

function Magazines.applySwap(weapon, before, updated)
  local ped = cache.ped
  if GetSelectedPedWeapon(ped) ~= weapon.hash then return end
  weapon.pockitReloading = true
  weapon.metadata = updated
  weapon.timer = 0
  changeSpecialAmmo(weapon, before.specialAmmo, true)
  changeComponent(weapon, before.pockitMagazine.variant, true)
  if updated.specialAmmo then
    changeSpecialAmmo(weapon, updated.specialAmmo, false)
  else
    changeComponent(weapon, updated.pockitMagazine.variant, false)
  end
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
  weapon.pockitReloading = nil
end

function Magazines.registerButtons(inventory, manualSwap)
  for name, item in pairs(Items) do
    if Magazines.isMagazine(name) then
      item.buttons = item.buttons or {}
      if not Equipment then
        item.buttons[#item.buttons + 1] = { label = '装填', action = function(slot)
          manualSwap(inventory()[slot])
        end }
        item.buttons[#item.buttons + 1] = { label = 'R自動選択を切り替え', action = function(slot)
          local magazine = inventory()[slot]
          if not magazine then return end
          local enabled = magazine.metadata.pockitAutoReload ~= true
          local ok, result = lib.callback.await('ptech_pokit_weapon:setMagazineAutoReload', false, slot,
            Magazines.selection(magazine), enabled)
          if not ok then return notifyError(result) end
          lib.notify({
            type = 'success',
            description = result and 'R自動選択をオンにしました' or 'R自動選択をオフにしました',
          })
        end }
      end

      item.buttons[#item.buttons + 1] = { group = '弾を詰める', label = '通常弾', action = function(slot)
        Magazines.fill(slot, 'standard')
      end }
      for _, ammo in ipairs(Magazines.ammoTypes) do
        item.buttons[#item.buttons + 1] = { group = '弾を詰める', label = ammo.label, action = function(slot)
          Magazines.fill(slot, ammo.id)
        end }
      end
    end
  end
end

local function horizontalMagazines(weapon, inventory)
  local choices, previews = {}, {}
  for _, slot in ipairs(Equipment.slots) do
    if slot.orientation == 'horizontal' then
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
  if not Equipment then return swap(false) end
  if reloadPress then return end
  local press = { started = GetGameTimer() }
  reloadPress = press

  CreateThread(function()
    local choices, selected
    while not press.released and canContinue(weapon) do
      if not choices and GetGameTimer() - press.started >= Equipment.holdMs then
        local previews
        choices, previews = horizontalMagazines(weapon, inventory())
        selected = 1
        if #choices > 0 then
          SendNUIMessage({ action = 'pockitEquipment:wheel', data = {
            label = 'マガジン選択', slots = previews, selected = selected,
          } })
        else
          notifyError('no_spare')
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
    if not press.released or not canContinue(weapon) then return end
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
