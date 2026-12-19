local pistol = 'at_clip_extended_pistol'
local smg = 'at_clip_extended_smg'
local shotgun = 'at_clip_extended_shotgun'
local rifle = 'at_clip_extended_rifle'
local mg = 'at_clip_extended_mg'
local sniper = 'at_clip_extended_sniper'
local smgDrum = 'at_clip_drum_smg'
local shotgunDrum = 'at_clip_drum_shotgun'
local rifleDrum = 'at_clip_drum_rifle'

local profiles = {
  -- A model is enabled by listing it here with its clip capacities.
  WEAPON_APPISTOL = { label = "AP Pistol", standard = 18, [pistol] = 36 },
  WEAPON_CERAMICPISTOL = { label = "Ceramic Pistol", standard = 12, [pistol] = 17 },
  WEAPON_COMBATPISTOL = { label = "Combat Pistol", standard = 12, [pistol] = 16 },
  WEAPON_HEAVYPISTOL = { label = "Heavy Pistol", standard = 18, [pistol] = 36 },
  WEAPON_PISTOL = { label = "Pistol", standard = 12, [pistol] = 16 },
  WEAPON_PISTOL_MK2 = { label = "Pistol MK2", standard = 12, [pistol] = 16, special = 8, specialGroup = 'pistol' },
  WEAPON_PISTOL50 = { label = "Pistol .50", standard = 9, [pistol] = 12 },
  WEAPON_SNSPISTOL = { label = "SNS Pistol", standard = 6, [pistol] = 12 },
  WEAPON_SNSPISTOL_MK2 = { label = "SNS Pistol MK2", standard = 6, [pistol] = 12, special = 6, specialGroup = 'pistol' },
  WEAPON_VINTAGEPISTOL = { label = "Vintage Pistol", standard = 7, [pistol] = 14 },
  WEAPON_TECPISTOL = { label = "Tactical SMG", standard = 33, [pistol] = 60 },
  WEAPON_PISTOLXM3 = { label = "WM 29 Pistol", standard = 12 },

  WEAPON_ASSAULTSMG = { label = "Assault SMG", standard = 30, [smg] = 60 },
  WEAPON_COMBATPDW = { label = "Combat PDW", standard = 30, [smg] = 60, [smgDrum] = 100 },
  WEAPON_MACHINEPISTOL = { label = "Machine Pistol", standard = 12, [smg] = 20, [smgDrum] = 30 },
  WEAPON_MICROSMG = { label = "Micro SMG", standard = 16, [smg] = 30 },
  WEAPON_MINISMG = { label = "Mini SMG", standard = 20, [smg] = 30 },
  WEAPON_SMG = { label = "SMG", standard = 30, [smg] = 60, [smgDrum] = 100 },
  WEAPON_SMG_MK2 = { label = "SMG Mk2", standard = 30, [smg] = 60, special = 20, specialGroup = 'pistol' },

  WEAPON_ASSAULTSHOTGUN = { label = "Assault Shotgun", standard = 8, [shotgun] = 32 },
  WEAPON_HEAVYSHOTGUN = { label = "Heavy Shotgun", standard = 6, [shotgun] = 12, [shotgunDrum] = 30 },
  WEAPON_ADVANCEDRIFLE = { label = "Advanced Rifle", standard = 30, [rifle] = 60 },
  WEAPON_ASSAULTRIFLE = { label = "Assault Rifle", standard = 30, [rifle] = 60, [rifleDrum] = 100 },
  WEAPON_ASSAULTRIFLE_MK2 = { label = "Assault Rifle MK2", standard = 30, [rifle] = 60, special = 20, specialGroup = 'rifle' },
  WEAPON_BATTLERIFLE = { label = "Battle Rifle", standard = 20, [rifle] = 30 },
  WEAPON_BULLPUPRIFLE = { label = "Bullpup Rifle", standard = 30, [rifle] = 60 },
  WEAPON_BULLPUPRIFLE_MK2 = { label = "Bullpup Rifle MK2", standard = 30, [rifle] = 60, special = 20, specialGroup = 'rifle' },
  WEAPON_CARBINERIFLE = { label = "Carbine Rifle", standard = 30, [rifle] = 60, [rifleDrum] = 100 },
  WEAPON_CARBINERIFLE_MK2 = { label = "Carbine Rifle MK2", standard = 30, [rifle] = 60, special = 20, specialGroup = 'rifle' },
  WEAPON_COMPACTRIFLE = { label = "Compact Rifle", standard = 30, [rifle] = 60, [rifleDrum] = 100 },
  WEAPON_HEAVYRIFLE = { label = "Heavy Rifle", standard = 30, [rifle] = 60 },
  WEAPON_MILITARYRIFLE = { label = "Military Rifle", standard = 30, [rifle] = 45 },
  WEAPON_SPECIALCARBINE = { label = "Special Carbine", standard = 30, [rifle] = 60, [rifleDrum] = 100 },
  WEAPON_SPECIALCARBINE_MK2 = { label = "Special Carbine MK2", standard = 30, [rifle] = 60, special = 20, specialGroup = 'rifle' },
  WEAPON_TACTICALRIFLE = { label = "Tactical Rifle", standard = 30, [rifle] = 60 },

  WEAPON_COMBATMG = { label = "Combat MG", standard = 100, [mg] = 200 },
  WEAPON_COMBATMG_MK2 = { label = "Combat MG MK2", standard = 100, [mg] = 200, special = 80, specialGroup = 'rifle' },
  WEAPON_GUSENBERG = { label = "Gusenberg", standard = 30, [mg] = 50 },
  WEAPON_MG = { label = "Machine Gun", standard = 54, [mg] = 100 },
  WEAPON_HEAVYSNIPER = { label = "Heavy Sniper", standard = 6 },
  WEAPON_HEAVYSNIPER_MK2 = { label = "Heavy Sniper MK2", standard = 6, [sniper] = 8, special = 4, specialGroup = 'sniper' },
  WEAPON_MARKSMANRIFLE = { label = "Marksman Rifle", standard = 8, [sniper] = 16 },
  WEAPON_MARKSMANRIFLE_MK2 = { label = "Marksman Rifle MK2", standard = 8, [sniper] = 16, special = 5, specialGroup = 'rifle' },
  WEAPON_PRECISIONRIFLE = { label = "Precision Rifle", standard = 10 },
  WEAPON_SNIPERRIFLE = { label = "Sniper Rifle", standard = 10 },
}

local items = {}
for weapon, profile in pairs(profiles) do
  local names = {}
  for variant, capacity in pairs(profile) do
    local kind = variant == 'standard' and 'standard' or variant:match('^at_clip_(%a+)_')
    if kind then
      local suffix = kind == 'standard' and '' or '_' .. kind
      local label = kind == 'standard' and ' Magazine' or kind == 'drum' and ' Drum Magazine' or ' Extended Magazine'
      local name = 'aimrk_magazine_' .. weapon:sub(8):lower() .. suffix
      names[variant] = name
      items[name] = {
        label = profile.label .. label,
        description = ('最大%d発。右クリックの「弾を詰める」で補充できます。'):format(capacity),
        category = 'ammo',
        weight = 0,
        stack = false,
        close = false,
        consume = 0,
        allowArmed = true,
        magazine = { weapon = weapon, variant = variant, capacity = capacity },
        client = { image = kind == 'drum' and 'at_clip_drum.png' or 'at_clip_extended.png' },
      }
    end
  end
  profile.items = names
end

return { profiles = profiles, items = items }
