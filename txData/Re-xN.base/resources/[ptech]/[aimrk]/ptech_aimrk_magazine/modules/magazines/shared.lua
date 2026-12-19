local definitions = require 'pockit.magazines.config'
local config = definitions.profiles
local Magazines = { standard = 'standard' }
local variants = {}

for _, item in pairs(definitions.items) do
  local variant = item.magazine.variant
  if variant ~= Magazines.standard then variants[variant] = true end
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

function Magazines.itemName(weaponName, variant)
  local profile = config[weaponName]
  return profile and profile.items[variant]
end

function Magazines.isMagazine(name)
  return definitions.items[name] ~= nil or variants[name] == true
end

function Magazines.legacyItem(name, metadata)
  local weapon = metadata.weapon
  if name == 'pockit_magazine' or name == 'at_clip_extended_pistol' and metadata.variant == Magazines.standard then
    return Magazines.itemName(weapon or 'WEAPON_APPISTOL', Magazines.standard)
  end
  if weapon and variants[name] and metadata.variant == name then return Magazines.itemName(weapon, name) end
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
  if Magazines.itemName(weaponName, metadata.variant) ~= entry.name and
      not (metadata.variant == entry.name and variants[entry.name]) then return false end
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
  if capacity and type(specialAmmo) == 'string' and capacities.special then
    if specialAmmo:lower() == 'tracer' then return capacities.standard end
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

function Magazines.spareWeight(item, metadata, items, count)
  if not Magazines.isMagazine(item.name) then return 0 end
  local clip = item.magazine and items(item.magazine.variant)
  local weaponName = item.magazine and item.magazine.weapon or metadata.weapon
  local weapon = weaponName and items(weaponName)
  local ammo = weapon and weapon.ammoname and items(weapon.ammoname)
  return (clip and clip.weight * count or 0) + (ammo and ammo.weight or 0) * Magazines.rounds(metadata.ammo)
end

function Magazines.installedVariant(weaponName, metadata)
  local current = metadata.pockitMagazine
  if type(current) == 'table' and Magazines.itemName(weaponName, current.variant) then return current.variant end
  local capacities = config[weaponName]
  if capacities then
    for _, component in ipairs(metadata.components or {}) do
      if variants[component] and capacities[component] then return component end
    end
  end
  return Magazines.standard
end

function Magazines.migrate(weapon, metadata)
  if not config[weapon.name] then return false end
  local variant = Magazines.installedVariant(weapon.name, metadata)
  local item = Magazines.itemName(weapon.name, variant)
  local magazine = metadata.pockitMagazine
  if type(magazine) ~= 'table' then
    metadata.pockitMagazine = { variant = variant, item = item, revision = 0 }
    return true
  end
  local revision = Magazines.rounds(magazine.revision)
  if magazine.revision == revision and magazine.variant == variant and magazine.item == item then return false end
  magazine.variant = variant
  magazine.item = item
  magazine.revision = revision
  return true
end

function Magazines.spare(weapon, variant, ammo, specialAmmo, items)
  local capacity = Magazines.capacity(weapon.name, variant, specialAmmo)
  return {
    weapon = weapon.name,
    variant = variant,
    ammo = ammo,
    specialAmmo = specialAmmo,
    description = ('残弾 %d / %d　弾薬 %s%s'):format(ammo, capacity, items(weapon.ammoname).label,
      specialAmmo and (' / ' .. (Magazines.ammoLabel(specialAmmo) or specialAmmo)) or ''),
  }
end

function Magazines.refreshItem(item, metadata, items)
  local magazine = item.magazine
  local weapon = items(magazine.weapon)
  local rounds = Magazines.rounds(metadata.ammo)
  local changed = metadata.weapon ~= magazine.weapon or metadata.variant ~= magazine.variant or metadata.ammo ~= rounds
  metadata.weapon, metadata.variant, metadata.ammo = magazine.weapon, magazine.variant, rounds
  local label = metadata.label
  if label == 'マガジン' or label == '低級マガジン' or weapon and
      (label == weapon.label .. ' / マガジン' or label == weapon.label .. ' / 低級マガジン' or
       label == weapon.label .. ' / 拡張マガジン' or label == weapon.label .. ' / ドラムマガジン') then
    metadata.label = nil
    changed = true
  end
  local description = metadata.description
  if weapon and weapon.ammoname and items(weapon.ammoname) and
      (description == nil or type(description) == 'string' and
        (description:find('残弾 ', 1, true) == 1 or description:find('最大', 1, true) == 1)) then
    local nextDescription = Magazines.spare(weapon, magazine.variant, rounds, metadata.specialAmmo, items).description
    metadata.description = nextDescription
    changed = changed or description ~= nextDescription
  end
  return changed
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

  updated.pockitMagazine = {
    variant = spare.variant, item = Magazines.itemName(weapon.name, spare.variant),
    revision = Magazines.rounds(installed.revision) + 1,
  }
  updated.ammo = math.min(spare.ammo, Magazines.capacity(weapon.name, spare.variant, spare.specialAmmo))
  updated.specialAmmo = spare.specialAmmo
  return updated, returned, rounds, rounds - kept, spare.ammo - updated.ammo
end

return Magazines
