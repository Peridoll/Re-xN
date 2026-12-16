local Rules = require 'pockit.grid.rules'
local Grid = {}

function Grid.validSlot(inv, slot)
  return type(slot) == 'number' and slot % 1 == 0 and slot >= 1 and slot <= inv.slots
end

function Grid.fits(inv, items, changes)
  local equipment = inv.player and StorageEquipmentRules
  if not equipment then return Rules.canFit(inv.slots, inv.items, items, changes) end

  local projected = inv.items
  if changes then
    projected = table.clone(inv.items)
    for slot, entry in pairs(changes) do projected[slot] = entry or nil end
  end
  local ammoRows = equipment.ammoRows(projected, inv.owner)
  return Rules.canFit(inv.slots, inv.items, items, changes, function(entry)
    return equipment.reserves(equipment.assignment(inv.owner, entry), ammoRows)
  end)
end

-- Build the complete plan before adding or updating any slots.
function Grid.planAdd(inv, item, count, metadata, preferred, items, createMetadata)
  if count < 1 then return end
  local plan, changes, visited = {}, {}, {}
  local slotMetadata, generated
  local function consider(slot)
    if visited[slot] or count < 1 then return end
    visited[slot] = true
    if not slotMetadata then
      slotMetadata, generated = createMetadata(table.deepclone(metadata), count)
      if not slotMetadata or type(generated) ~= 'number' or generated < 1 then return end
    end
    local entry = inv.items[slot]
    if entry and (not item.stack or entry.name ~= item.name or not table.matches(entry.metadata, slotMetadata)) then return end
    local limit = Rules.stackLimit(item, slotMetadata)
    local available = limit - (entry and entry.count or 0)
    if available < 1 then return end
    local add = math.min(count, generated, available)
    plan[#plan + 1] = { slot = slot, count = add, metadata = slotMetadata }
    if not entry then changes[slot] = item end
    count, slotMetadata = count - add, nil
  end
  if preferred and Grid.validSlot(inv, preferred) then consider(preferred) end
  if item.stack then
    for slot = 1, inv.slots do
      if inv.items[slot] then consider(slot) end
      if count == 0 then break end
    end
  end
  for slot = 1, inv.slots do
    if count == 0 then break end
    if not inv.items[slot] then consider(slot) end
  end
  if count == 0 and (not next(changes) or Grid.fits(inv, items, changes)) then return plan end
end

function Grid.afterConsumption(inv, ingredients)
  local projected = { slots = inv.slots, items = table.clone(inv.items), player = inv.player, owner = inv.owner }
  for slot, count in pairs(ingredients) do
    local entry = inv.items[slot]
    if not entry or count >= 1 and count > entry.count then return end
    if count == entry.count then
      projected.items[slot] = nil
    elseif count >= 1 then
      local remaining = table.clone(entry)
      remaining.count = entry.count - count
      projected.items[slot] = remaining
    end
  end
  return projected
end

function Grid.canExchange(from, to, fromSlot, toSlot, items)
  if not Grid.validSlot(from, fromSlot) or not Grid.validSlot(to, toSlot) then return false end
  if from == to then return true end
  return Grid.fits(from, items, { [fromSlot] = to.items[toSlot] or false }) and
    Grid.fits(to, items, { [toSlot] = from.items[fromSlot] or false })
end

function Grid.moveCount(from, to, fromSlot, toSlot, count, items)
  if not Grid.validSlot(from, fromSlot) or not Grid.validSlot(to, toSlot) then return end
  local entry, target = from.items[fromSlot], to.items[toSlot]
  local item = entry and items(entry.name)
  if not item then return end
  if target then
    if not target.stack or target.name ~= entry.name or not table.matches(target.metadata, entry.metadata) then
      return Grid.canExchange(from, to, fromSlot, toSlot, items) and count or nil
    end
    local available = Rules.stackLimit(item, entry.metadata) - target.count
    return available > 0 and math.min(count, available) or nil
  end
  count = math.min(count, Rules.stackLimit(item, entry.metadata))
  if from == to and count == entry.count then return count end
  if Grid.fits(to, items, { [toSlot] = item }) then return count end
end

return Grid
