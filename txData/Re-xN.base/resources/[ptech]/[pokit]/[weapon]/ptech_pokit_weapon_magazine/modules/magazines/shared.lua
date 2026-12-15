local config = require 'pockit.magazines.config'
local Magazines = { item = 'pockit_magazine', standard = 'standard' }
local variants = {}

for _, capacities in pairs(config) do
  for variant in pairs(capacities) do
    if variant ~= Magazines.standard and variant ~= 'special' and variant ~= 'specialGroup' then variants[variant] = true end
  end
end

Magazines.ammoTypes = {
  { id = 'tracer', label = '曳光弾' },
  { id = 'incendiary', label = '焼夷弾' },
  { id = 'hollowpoint', label = 'ホローポイント弾' },
  { id = 'fmj', label = 'FMJ弾' },
  { id = 'armorpiercing', label = '徹甲弾' },
  { id = 'explosive', label = '炸裂弾' },
}

local ammoLabels = {}
for _, ammo in ipairs(Magazines.ammoTypes) do ammoLabels[ammo.id] = ammo.label end

local specialGroups = {
  pistol = { tracer = true, incendiary = true, hollowpoint = true, fmj = true },
  rifle = { tracer = true, incendiary = true, armorpiercing = true, fmj = true },
  sniper = { incendiary = true, armorpiercing = true, fmj = true, explosive = true },
}

function Magazines.ammoLabel(ammoType)
  return ammoLabels[ammoType]
end

function Magazines.allowsSpecial(weapon, variant, ammoType)
  local capacities = config[weapon]
  local group = capacities and specialGroups[capacities.specialGroup]
  return variant == Magazines.standard and group and group[ammoType] == true
end

function Magazines.itemName(variant)
  return variant == Magazines.standard and Magazines.item or variant
end

function Magazines.isMagazine(name)
  return name == Magazines.item or variants[name] == true
end

function Magazines.selection(entry)
  local metadata = entry.metadata
  return {
    name = entry.name,
    weapon = metadata.weapon,
    variant = metadata.variant,
    specialAmmo = metadata.specialAmmo,
    ammo = metadata.ammo,
  }
end

function Magazines.matchesSelection(entry, selection)
  if not entry or type(entry.metadata) ~= 'table' or type(selection) ~= 'table' then return false end
  local metadata = entry.metadata
  return entry.name == selection.name and metadata.weapon == selection.weapon and
    metadata.variant == selection.variant and metadata.specialAmmo == selection.specialAmmo and
    metadata.ammo == selection.ammo
end

function Magazines.canSwap(entry, weaponName)
  if not entry or not Magazines.isMagazine(entry.name) or entry.count ~= 1 then return false end
  local metadata = entry.metadata
  if type(metadata) ~= 'table' or metadata.weapon ~= weaponName then return false end
  local capacity = Magazines.capacity(weaponName, metadata.variant, metadata.specialAmmo)
  local rounds = Magazines.rounds(metadata.ammo)
  return type(capacity) == 'number' and rounds > 0 and rounds <= capacity
end

function Magazines.rounds(value)
  return type(value) == 'number' and value >= 0 and value < math.huge and math.floor(value) or 0
end

function Magazines.capacity(weaponName, variant, specialAmmo)
  local capacities = config[weaponName]
  if not capacities or variant ~= Magazines.standard and not variants[variant] then return end
  local capacity = capacities[variant]
  if capacity and type(specialAmmo) == 'string' and capacities.special then
    return specialAmmo:lower() == 'tracer' and capacities.standard or capacities.special
  end
  return capacity
end

function Magazines.supports(weaponName)
  return config[weaponName] ~= nil
end

function Magazines.isLegacyClip(name)
  return variants[name] == true
end

function Magazines.spareWeight(item, metadata, items)
  if not Magazines.isMagazine(item.name) or not metadata.weapon then return 0 end
  local weapon = items(metadata.weapon)
  local ammo = weapon and weapon.ammoname and items(weapon.ammoname)
  local variant = Magazines.isLegacyClip(metadata.variant) and items(metadata.variant)
  return (variant and variant.name ~= item.name and variant.weight or 0) + (ammo and ammo.weight or 0) * Magazines.rounds(metadata.ammo)
end

function Magazines.migrate(weapon, metadata)
  local capacities = config[weapon.name]
  if not capacities or metadata.pockitMagazine then return false end

  local variant = Magazines.standard
  for _, component in ipairs(metadata.components or {}) do
    if variants[component] and capacities[component] then
      variant = component
      break
    end
  end

  metadata.pockitMagazine = { variant = variant, revision = 0 }
  metadata.ammo = Magazines.rounds(metadata.ammo)
  return true
end

function Magazines.spare(weapon, variant, ammo, specialAmmo, items)
  local capacity = Magazines.capacity(weapon.name, variant, specialAmmo)
  local variantLabel = '標準'
  if variant ~= Magazines.standard then
    variantLabel = variant:find('at_clip_drum_', 1, true) and 'ドラム' or '拡張'
  end
  return {
    weapon = weapon.name,
    variant = variant,
    ammo = ammo,
    specialAmmo = specialAmmo,
    label = ('%s / %sマガジン'):format(weapon.label, variantLabel),
    description = ('残弾 %d / %d　弾薬 %s%s'):format(ammo, capacity, items(weapon.ammoname).label,
      specialAmmo and (' / ' .. (Magazines.ammoLabel(specialAmmo) or specialAmmo)) or ''),
  }
end

function Magazines.swap(weapon, metadata, spare, rounds, items)
  local installed = metadata.pockitMagazine
  rounds = math.min(Magazines.rounds(metadata.ammo), rounds)
  local returned = Magazines.spare(weapon, installed.variant, rounds, metadata.specialAmmo, items)
  returned.pockitAutoReload = installed.autoReload
  local updated = {}
  for key, value in pairs(metadata) do updated[key] = value end

  updated.components = {}
  for _, name in ipairs(metadata.components or {}) do
    if name ~= installed.variant then updated.components[#updated.components + 1] = name end
  end
  if spare.variant ~= Magazines.standard then
    updated.components[#updated.components + 1] = spare.variant
  end

  updated.pockitMagazine = { variant = spare.variant, revision = installed.revision + 1, autoReload = spare.pockitAutoReload }
  updated.ammo = spare.ammo
  updated.specialAmmo = spare.specialAmmo
  return updated, returned
end

return Magazines
