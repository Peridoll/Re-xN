local config = require 'pockit.magazines.config'
local Magazines = { item = 'pockit_magazine', standard = 'standard', lowGradeCapacity = 18 }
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
  if type(metadata) ~= 'table' or metadata.weapon ~= weaponName or Magazines.itemName(metadata.variant) ~= entry.name then return false end
  local capacity = Magazines.capacity(weaponName, metadata.variant, metadata.specialAmmo)
  local rounds = Magazines.rounds(metadata.ammo)
  return type(capacity) == 'number' and rounds > 0 and (rounds <= capacity or metadata.variant == Magazines.standard)
end

function Magazines.rounds(value)
  return type(value) == 'number' and value >= 0 and value < math.huge and math.floor(value) or 0
end

function Magazines.fillDuration(rounds)
  return math.max(600, rounds * 250)
end

function Magazines.capacity(weaponName, variant, specialAmmo)
  local capacities = config[weaponName]
  if not capacities or variant ~= Magazines.standard and not variants[variant] then return end
  local capacity = capacities[variant]
  if variant == Magazines.standard then capacity = math.min(capacity, Magazines.lowGradeCapacity) end
  if capacity and type(specialAmmo) == 'string' and capacities.special then
    if specialAmmo:lower() == 'tracer' then return math.min(capacities.standard, Magazines.lowGradeCapacity) end
    return variant == Magazines.standard and math.min(capacity, capacities.special) or capacities.special
  end
  return capacity
end

function Magazines.supports(weaponName)
  return config[weaponName] ~= nil
end

function Magazines.standardCapacity(weaponName, metadata, ammoType)
  if ammoType or metadata.specialAmmo or Magazines.installedVariant(weaponName, metadata) ~= Magazines.standard then return end
  return Magazines.capacity(weaponName, Magazines.standard)
end

function Magazines.uiCapacities(weaponName, nativeCapacity)
  local configured = config[weaponName]
  local standard = configured and Magazines.capacity(weaponName, Magazines.standard)
  if nativeCapacity > 0 then standard = math.min(nativeCapacity, standard or nativeCapacity) end
  if not standard then return end

  local capacities = { standard = standard }
  if configured then
    capacities.components = {}
    for name, capacity in pairs(configured) do
      if variants[name] then capacities.components[name] = capacity end
    end
    capacities.special = {}
    for _, ammo in ipairs(Magazines.ammoTypes) do
      if Magazines.allowsSpecial(weaponName, Magazines.standard, ammo.id) then
        capacities.special[ammo.id] = Magazines.capacity(weaponName, Magazines.standard, ammo.id)
      end
    end
  end
  return capacities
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

function Magazines.installedVariant(weaponName, metadata)
  if metadata.pockitMagazine then return metadata.pockitMagazine.variant end
  local capacities = config[weaponName]
  if capacities then
    for _, component in ipairs(metadata.components or {}) do
      if variants[component] and capacities[component] then return component end
    end
  end
  return Magazines.standard
end

function Magazines.migrate(weapon, metadata)
  local capacities = config[weapon.name]
  local magazine = metadata.pockitMagazine
  if not capacities or type(magazine) ~= 'table' then return false end
  local revision = Magazines.rounds(magazine.revision)
  if magazine.revision == revision then return false end
  magazine.revision = revision
  return true
end

function Magazines.spare(weapon, variant, ammo, specialAmmo, items)
  local capacity = Magazines.capacity(weapon.name, variant, specialAmmo)
  local variantLabel = '低級'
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

function Magazines.refreshLowGradeDescription(metadata, items)
  local weapon = metadata.weapon and items(metadata.weapon)
  if not weapon or not weapon.ammoname or not items(weapon.ammoname) or
      not Magazines.capacity(weapon.name, Magazines.standard, metadata.specialAmmo) then return false end
  if metadata.description and (type(metadata.description) ~= 'string' or metadata.description:find('残弾 ', 1, true) ~= 1) then return false end
  local description = Magazines.spare(weapon, Magazines.standard, Magazines.rounds(metadata.ammo), metadata.specialAmmo, items).description
  if metadata.description == description then return false end
  metadata.description = description
  return true
end

function Magazines.swap(weapon, metadata, spare, rounds, items)
  local installed = metadata.pockitMagazine or { variant = Magazines.installedVariant(weapon.name, metadata), revision = 0 }
  rounds = math.min(Magazines.rounds(metadata.ammo), rounds)
  local capacity = Magazines.capacity(weapon.name, installed.variant, metadata.specialAmmo)
  local kept = math.min(rounds, capacity or rounds)
  local returned = Magazines.spare(weapon, installed.variant, kept, metadata.specialAmmo, items)
  local updated = {}
  for key, value in pairs(metadata) do updated[key] = value end

  updated.components = {}
  for _, name in ipairs(metadata.components or {}) do
    if not Magazines.isLegacyClip(name) then updated.components[#updated.components + 1] = name end
  end
  if spare.variant ~= Magazines.standard then
    updated.components[#updated.components + 1] = spare.variant
  end

  updated.pockitMagazine = { variant = spare.variant, revision = Magazines.rounds(installed.revision) + 1 }
  updated.ammo = math.min(spare.ammo, Magazines.capacity(weapon.name, spare.variant, spare.specialAmmo))
  updated.specialAmmo = spare.specialAmmo
  return updated, returned, rounds, rounds - kept, spare.ammo - updated.ammo
end

return Magazines
