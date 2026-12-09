local Magazines = require 'pockit.magazines.shared'
local Items = require 'modules.items.client'

local errors = {
  busy = '今はマガジンを操作できません',
  invalid = 'マガジンの状態を確認できません',
  equip = '対応する銃を手に持ってください',
  mismatch = 'この銃には対応していないマガジンです',
  full = 'このマガジンは満タンです',
  no_ammo = '対応する弾薬を持っていません',
  no_spare = '装填済みの予備マガジンがありません',
  space = 'インベントリの空きが足りません',
}

local function notifyError(reason)
  lib.notify({ type = 'error', description = errors[reason] or errors.invalid })
end

function Magazines.fill(slot)
  local success, rounds, capacity = lib.callback.await('ptech_pokit_weapon:fillMagazine', 300, slot)
  if success then
    lib.notify({ type = 'success', description = ('マガジンに装填しました (%d/%d)'):format(rounds, capacity) })
  else
    notifyError(rounds)
  end
end

function Magazines.useLooseAmmo()
  lib.notify({ type = 'inform', description = '予備マガジンを使用して弾を詰め、リロードで交換してください' })
end

local function changeComponent(weapon, variant, remove)
  if variant == Magazines.standard then return end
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

function Magazines.requestSwap(weapon, silent)
  local before = weapon.metadata
  local rounds = GetAmmoInPedWeapon(cache.ped, weapon.hash)
  local done, updated = lib.callback.await('ptech_pokit_weapon:swapMagazine', false, weapon.slot,
    before.pockitMagazine.revision, rounds)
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
  changeComponent(weapon, updated.pockitMagazine.variant, false)
  changeSpecialAmmo(weapon, updated.specialAmmo, false)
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

return Magazines
