local defaultGun = { interval = 400 }
local config = {
  stateKey = 'aimrk:akimboWeapon',
  reloadMs = 3400,
  spread = 0.033,
  bracedSpread = 0.021,
  -- Per-gun overrides. Eligibility comes from Equipment's hand count.
  weapons = {
    WEAPON_APPISTOL = { interval = 100, standard = 18, extended = 36, automatic = true },
    WEAPON_CERAMICPISTOL = { interval = 350, standard = 12, extended = 17 },
    WEAPON_COMBATPISTOL = { interval = 330, standard = 12, extended = 16 },
    WEAPON_DOUBLEACTION = { interval = 420, standard = 6 },
    WEAPON_GADGETPISTOL = { interval = 900, standard = 1 },
    WEAPON_COMPACTLAUNCHER = { interval = 900, standard = 1 },
    WEAPON_FLAREGUN = { interval = 1200, standard = 1 },
    WEAPON_HEAVYPISTOL = { interval = 400, standard = 18, extended = 36 },
    WEAPON_MACHINEPISTOL = { interval = 100, standard = 12, extended = 20, drum = 30, automatic = true },
    WEAPON_MARKSMANPISTOL = { interval = 900, standard = 1 },
    WEAPON_MICROSMG = { interval = 100, standard = 16, extended = 30, automatic = true },
    WEAPON_MINISMG = { interval = 90, standard = 20, extended = 30, automatic = true },
    WEAPON_NAVYREVOLVER = { interval = 800, standard = 6 },
    WEAPON_PISTOL = { interval = 366, standard = 12, extended = 16 },
    WEAPON_PISTOL_MK2 = { interval = 350, standard = 12, extended = 16 },
    WEAPON_PISTOL50 = { interval = 500, standard = 9, extended = 12 },
    WEAPON_PISTOLXM3 = { interval = 366, standard = 12 },
    WEAPON_RAYPISTOL = { interval = 2200, rechargeable = true },
    WEAPON_REVOLVER = { interval = 900, standard = 6 },
    WEAPON_REVOLVER_MK2 = { interval = 850, standard = 6 },
    WEAPON_SAWNOFFSHOTGUN = { interval = 650, standard = 8 },
    WEAPON_SNSPISTOL = { interval = 340, standard = 6, extended = 12 },
    WEAPON_SNSPISTOL_MK2 = { interval = 340, standard = 6, extended = 12 },
    WEAPON_STUNGUN = { interval = 3000, rechargeable = true },
    WEAPON_STUNGUN_MP = { interval = 3000, rechargeable = true },
    WEAPON_TECPISTOL = { interval = 95, standard = 33, extended = 60, automatic = true },
    WEAPON_VINTAGEPISTOL = { interval = 400, standard = 7, extended = 14 },
  },
}

function config.profile(item)
  if not item or not item.weapon or item.throwable then return end
  local profile = config.weapons[item.name]
  if item.ammoname then return profile or defaultGun end
  if profile and profile.rechargeable then return profile end
end

function config.shotSpacing(left, right, allowLeft, allowRight)
  if allowLeft and allowRight then return math.ceil(math.min(left.interval, right.interval) / 2) end
  return allowLeft and left.interval or right.interval
end

return config
