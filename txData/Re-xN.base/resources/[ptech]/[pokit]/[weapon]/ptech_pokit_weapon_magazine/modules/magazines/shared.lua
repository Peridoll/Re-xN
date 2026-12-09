local config = require 'pockit.magazines.config'
local Magazines = { item = 'pockit_magazine', standard = 'standard' }
local variants = {}

for _, capacities in pairs(config) do
  for variant in pairs(capacities) do
    if variant ~= Magazines.standard and variant ~= 'special' then variants[variant] = true end
  end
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
  if item.name ~= Magazines.item or not metadata.weapon then return 0 end
  local weapon = items(metadata.weapon)
  local ammo = weapon and weapon.ammoname and items(weapon.ammoname)
  local variant = Magazines.isLegacyClip(metadata.variant) and items(metadata.variant)
  return (variant and variant.weight or 0) + (ammo and ammo.weight or 0) * Magazines.rounds(metadata.ammo)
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
      specialAmmo and (' / ' .. specialAmmo) or ''),
  }
end

function Magazines.swap(weapon, metadata, spare, rounds, items)
  local installed = metadata.pockitMagazine
  rounds = math.min(Magazines.rounds(metadata.ammo), rounds)
  local returned = Magazines.spare(weapon, installed.variant, rounds, metadata.specialAmmo, items)
  local updated = {}
  for key, value in pairs(metadata) do updated[key] = value end

  updated.components = {}
  for _, name in ipairs(metadata.components or {}) do
    if name ~= installed.variant then updated.components[#updated.components + 1] = name end
  end
  if spare.variant ~= Magazines.standard then
    updated.components[#updated.components + 1] = spare.variant
  end

  updated.pockitMagazine = { variant = spare.variant, revision = installed.revision + 1 }
  updated.ammo = spare.ammo
  updated.specialAmmo = spare.specialAmmo
  updated.durability = math.max(0, (metadata.durability or 100) -
    weapon.durability * (Magazines.rounds(metadata.ammo) - rounds))
  return updated, returned
end

return Magazines
