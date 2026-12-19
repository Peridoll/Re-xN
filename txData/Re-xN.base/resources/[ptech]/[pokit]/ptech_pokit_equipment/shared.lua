local settings = require 'modules.equipment.config'
local Items = require 'modules.items.shared'
local Equipment = { slots = settings.slots, holdMs = settings.holdMs, byId = {} }

local maxExtraRows = 0
for _, rows in pairs(settings.ammoPouchRows) do maxExtraRows = math.max(maxExtraRows, rows) end
for row = 1, 2 + maxExtraRows do
  local orientation = row == 1 and 'vertical' or 'horizontal'
  local prefix = row == 1 and 'magazineVertical' or 'magazineHorizontal'
  local label = row == 1 and '自動' or '選択'
  for column = 1, 2 do
    local number = row == 1 and column or (row - 2) * 2 + column
    Equipment.slots[#Equipment.slots + 1] = {
      id = prefix .. number, label = ('%s %d'):format(label, number), kind = 'magazine',
      orientation = orientation, row = row, column = column,
    }
  end
  Equipment.slots[#Equipment.slots + 1] = {
    id = 'ammo' .. row, label = ('弾薬 %d'):format(row), kind = 'ammo', row = row, column = 3,
  }
end

for _, slot in ipairs(Equipment.slots) do Equipment.byId[slot.id] = slot end

function Equipment.hands(item)
  if not item or not item.weapon then return end
  local name = item.name
  local override = settings.handOverrides[name]
  if override then return override end
  if item.throwable or name:find('PISTOL', 1, true) or name:find('REVOLVER', 1, true) or
      name == 'WEAPON_FLAREGUN' or not item.ammoname then return 1 end
  return 2
end

function Equipment.isPouchItem(item)
  return item and not Equipment.isAmmoPouchItem(item) and
    (settings.pouchItems[item.name] == true or item.equipmentSlot == 'pouch')
end

function Equipment.isAmmoPouchItem(item)
  return item and settings.ammoPouchRows[item.name] ~= nil
end

function Equipment.extraAmmoRows(entries, owner)
  for _, entry in pairs(entries or {}) do
    local rows = settings.ammoPouchRows[entry.name]
    local mark = entry.metadata and entry.metadata.pockitEquipment
    if rows and type(mark) == 'table' and mark.id == 'ammoPouch' and (entry.count or 0) > 0 and
        (owner == nil or mark.owner == owner) then return rows end
  end
  return 0
end

function Equipment.isHandSlot(id)
  local slot = Equipment.byId[id]
  return slot and slot.kind == 'hand'
end

function Equipment.hasEquippedFirearm(entries, owner)
  for _, entry in pairs(entries or {}) do
    local mark = entry.metadata and entry.metadata.pockitEquipment
    if type(mark) == 'table' and Equipment.isHandSlot(mark.id) and (entry.count or 0) > 0 and
        (owner == nil or mark.owner == owner) then
      local item = Items[entry.name]
      local ammo = item and item.weapon and not item.throwable and Items[item.ammoname]
      if ammo and ammo.ammo then return true end
    end
  end
  return false
end

function Equipment.ammoRows(entries, owner)
  local extraRows = Equipment.extraAmmoRows(entries, owner)
  local handRows = 0
  local hands = {}
  for _, entry in pairs(entries or {}) do
    local mark = entry.metadata and entry.metadata.pockitEquipment
    if type(mark) == 'table' and Equipment.isHandSlot(mark.id) and (entry.count or 0) > 0 and
        (owner == nil or mark.owner == owner) then
      if Equipment.hands(Items[entry.name]) == 2 then return extraRows + 1 end
      if not hands[mark.id] then
        hands[mark.id] = true
        handRows = handRows + 1
      end
    end
  end
  return extraRows + handRows
end

function Equipment.available(id, ammoRows)
  local slot = Equipment.byId[id]
  return slot and (not slot.row or slot.kind == 'ammoPouch' or slot.row <= (ammoRows or 0))
end

function Equipment.accepts(id, item, entry, isContainer)
  local slot = Equipment.byId[id]
  if not slot or not item or not entry then return false end
  if item.weapon or slot.kind == 'hand' then return item.weapon == true and slot.kind == 'hand' end
  if slot.kind == 'magazine' then
    return PockitMagazines and PockitMagazines.isMagazine(item.name) and entry.count == 1 and not isContainer
  end
  if slot.kind == 'ammo' then return item.ammo == true and not isContainer end
  if slot.kind == 'ammoPouch' then
    return isContainer and Equipment.isAmmoPouchItem(item) and type(entry.metadata.container) == 'string'
  end
  if slot.kind == 'pouch' then
    return isContainer and Equipment.isPouchItem(item) and type(entry.metadata.container) == 'string'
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

function Equipment.reserves(id, ammoRows)
  local slot = Equipment.byId[id]
  return slot and slot.kind ~= nil and (ammoRows == nil or Equipment.available(id, ammoRows))
end

function Equipment.find(owner, entries, id)
  for _, entry in pairs(entries or {}) do
    if Equipment.assignment(owner, entry) == id then return entry end
  end
end

local retiredSlots = { pouch1 = true, pouch2 = true, magazineVertical3 = true, magazineHorizontal3 = true }

function Equipment.clearUnavailableSlots(owner, entries)
  local updated = {}
  local ammoRows = Equipment.ammoRows(entries, owner)
  for _, entry in pairs(entries) do
    local mark = entry.metadata and entry.metadata.pockitEquipment
    if type(mark) == 'table' and mark.owner == owner then
      local id = mark.id
      local slot = Equipment.byId[id]
      if retiredSlots[id] and not slot or slot and not Equipment.available(id, ammoRows) then
        entry.metadata.pockitEquipment = nil
        updated[#updated + 1] = entry
      end
    end
  end
  return updated
end

return Equipment
