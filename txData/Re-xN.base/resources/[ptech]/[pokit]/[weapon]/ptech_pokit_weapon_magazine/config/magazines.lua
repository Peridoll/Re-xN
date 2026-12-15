local pistol = 'at_clip_extended_pistol'
local smg = 'at_clip_extended_smg'
local shotgun = 'at_clip_extended_shotgun'
local rifle = 'at_clip_extended_rifle'
local mg = 'at_clip_extended_mg'
local sniper = 'at_clip_extended_sniper'
local smgDrum = 'at_clip_drum_smg'
local shotgunDrum = 'at_clip_drum_shotgun'
local rifleDrum = 'at_clip_drum_rifle'

return {
  -- A model is enabled by listing it here with its clip capacities.
  WEAPON_APPISTOL = { standard = 18, [pistol] = 36 },
  WEAPON_CERAMICPISTOL = { standard = 12, [pistol] = 17 },
  WEAPON_COMBATPISTOL = { standard = 12, [pistol] = 16 },
  WEAPON_HEAVYPISTOL = { standard = 18, [pistol] = 36 },
  WEAPON_PISTOL = { standard = 12, [pistol] = 16 },
  WEAPON_PISTOL_MK2 = { standard = 12, [pistol] = 16, special = 8, specialGroup = 'pistol' },
  WEAPON_PISTOL50 = { standard = 9, [pistol] = 12 },
  WEAPON_SNSPISTOL = { standard = 6, [pistol] = 12 },
  WEAPON_SNSPISTOL_MK2 = { standard = 6, [pistol] = 12, special = 6, specialGroup = 'pistol' },
  WEAPON_VINTAGEPISTOL = { standard = 7, [pistol] = 14 },
  WEAPON_TECPISTOL = { standard = 33, [pistol] = 60 },
  WEAPON_PISTOLXM3 = { standard = 12 },

  WEAPON_ASSAULTSMG = { standard = 30, [smg] = 60 },
  WEAPON_COMBATPDW = { standard = 30, [smg] = 60, [smgDrum] = 100 },
  WEAPON_MACHINEPISTOL = { standard = 12, [smg] = 20, [smgDrum] = 30 },
  WEAPON_MICROSMG = { standard = 16, [smg] = 30 },
  WEAPON_MINISMG = { standard = 20, [smg] = 30 },
  WEAPON_SMG = { standard = 30, [smg] = 60, [smgDrum] = 100 },
  WEAPON_SMG_MK2 = { standard = 30, [smg] = 60, special = 20, specialGroup = 'pistol' },

  WEAPON_ASSAULTSHOTGUN = { standard = 8, [shotgun] = 32 },
  WEAPON_HEAVYSHOTGUN = { standard = 6, [shotgun] = 12, [shotgunDrum] = 30 },
  WEAPON_ADVANCEDRIFLE = { standard = 30, [rifle] = 60 },
  WEAPON_ASSAULTRIFLE = { standard = 30, [rifle] = 60, [rifleDrum] = 100 },
  WEAPON_ASSAULTRIFLE_MK2 = { standard = 30, [rifle] = 60, special = 20, specialGroup = 'rifle' },
  WEAPON_BATTLERIFLE = { standard = 20, [rifle] = 30 },
  WEAPON_BULLPUPRIFLE = { standard = 30, [rifle] = 60 },
  WEAPON_BULLPUPRIFLE_MK2 = { standard = 30, [rifle] = 60, special = 20, specialGroup = 'rifle' },
  WEAPON_CARBINERIFLE = { standard = 30, [rifle] = 60, [rifleDrum] = 100 },
  WEAPON_CARBINERIFLE_MK2 = { standard = 30, [rifle] = 60, special = 20, specialGroup = 'rifle' },
  WEAPON_COMPACTRIFLE = { standard = 30, [rifle] = 60, [rifleDrum] = 100 },
  WEAPON_HEAVYRIFLE = { standard = 30, [rifle] = 60 },
  WEAPON_MILITARYRIFLE = { standard = 30, [rifle] = 45 },
  WEAPON_SPECIALCARBINE = { standard = 30, [rifle] = 60, [rifleDrum] = 100 },
  WEAPON_SPECIALCARBINE_MK2 = { standard = 30, [rifle] = 60, special = 20, specialGroup = 'rifle' },
  WEAPON_TACTICALRIFLE = { standard = 30, [rifle] = 60 },

  WEAPON_COMBATMG = { standard = 100, [mg] = 200 },
  WEAPON_COMBATMG_MK2 = { standard = 100, [mg] = 200, special = 80, specialGroup = 'rifle' },
  WEAPON_GUSENBERG = { standard = 30, [mg] = 50 },
  WEAPON_MG = { standard = 54, [mg] = 100 },
  WEAPON_HEAVYSNIPER = { standard = 6 },
  WEAPON_HEAVYSNIPER_MK2 = { standard = 6, [sniper] = 8, special = 4, specialGroup = 'sniper' },
  WEAPON_MARKSMANRIFLE = { standard = 8, [sniper] = 16 },
  WEAPON_MARKSMANRIFLE_MK2 = { standard = 8, [sniper] = 16, special = 5, specialGroup = 'rifle' },
  WEAPON_PRECISIONRIFLE = { standard = 10 },
  WEAPON_SNIPERRIFLE = { standard = 10 },
}
