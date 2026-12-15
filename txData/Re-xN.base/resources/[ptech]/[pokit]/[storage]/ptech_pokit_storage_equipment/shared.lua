local settings = require 'modules.equipment.config'
local Equipment = { slots = settings.slots, holdMs = settings.holdMs, byId = {} }

for _, slot in ipairs(Equipment.slots) do Equipment.byId[slot.id] = slot end

function Equipment.accepts(id, item, entry, isContainer)
  local slot = Equipment.byId[id]
  if not slot or not item or not entry then return false end
  if slot.kind == 'hand' then return item.weapon == true end
  if slot.kind == 'magazine' then
    return PockitMagazines and PockitMagazines.isMagazine(item.name) and entry.count == 1 and not isContainer
  end
  if slot.kind == 'pouch' then
    return isContainer and type(entry.metadata.container) == 'string' and
      (settings.pouchItems[item.name] == true or item.equipmentSlot == 'pouch')
  end
  if isContainer then return false end
  if item.name == 'pokit_clothing' then
    local piece = entry.metadata.pokitClothing
    return type(piece) == 'table' and piece.slot == id and id ~= 'outfit'
  end
  if item.name == 'pokit_outfit' then
    return id == 'outfit' and type(entry.metadata.pokitOutfit) == 'table'
  end
  return item.equipmentSlot == id
end

function Equipment.assignment(owner, entry)
  local mark = entry and entry.metadata and entry.metadata.pockitEquipment
  if type(mark) == 'table' and mark.owner == owner and Equipment.byId[mark.id] then return mark.id end
end

function Equipment.find(owner, entries, id)
  for _, entry in pairs(entries or {}) do
    if Equipment.assignment(owner, entry) == id then return entry end
  end
end

return Equipment
