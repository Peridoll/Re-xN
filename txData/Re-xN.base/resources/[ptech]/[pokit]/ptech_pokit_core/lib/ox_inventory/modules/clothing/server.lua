local clothingResource = 'ptech_pokit_clothing_catalog'

local function clothingSlot(entry)
  local metadata = entry and entry.metadata
  if not metadata then return end
  if entry.name == 'pokit_outfit' and type(metadata.pokitOutfit) == 'table' then return 'outfit' end
  if entry.name == 'pokit_clothing' then
    local piece = metadata.pokitClothing
    if type(piece) == 'table' then return piece.slot end
  end
end

-- Clothes still occupy their inventory slots when no separate equipment UI is installed.
return function(Inventory, GetLocks)
  function Inventory.IsEquipped(inv, entry)
    if not inv or not inv.player or not entry then return end
    local mark = entry.metadata.pockitEquipment
    if type(mark) == 'table' and mark.owner == inv.owner and mark.id == clothingSlot(entry) then
      return mark.id
    end
  end

  exports('SetClothingEquipment', function(source, id, slot, remove)
    if GetInvokingResource() ~= clothingResource then return false end
    local inv = Inventory(source)
    if not inv or not inv.player or Player(source).state.invBusy then return false end
    local entry = inv.items[slot]
    if not entry or entry.count ~= 1 or clothingSlot(entry) ~= id then return false end
    local alreadyEquipped = Inventory.IsEquipped(inv, entry) == id
    if remove and not alreadyEquipped then return false end
    if alreadyEquipped and not remove then return true end

    local replace = { [id] = true }
    if not remove and id == 'outfit' then
      for _, piece in ipairs(entry.metadata.pokitOutfit) do replace[piece.slot] = true end
    end
    local affected = {}
    for _, item in pairs(inv.items) do
      if replace[Inventory.IsEquipped(inv, item)] then affected[#affected + 1] = item end
    end
    if not remove then affected[#affected + 1] = entry end

    local locks = {}
    for i, item in ipairs(affected) do locks[i] = ('inventory-%s:slot-%s'):format(inv.id, item.slot) end
    local active <close> = GetLocks(locks)
    if not active then return false end

    local updates = {}
    for i, item in ipairs(affected) do
      item.metadata.pockitEquipment = item == entry and not remove and { id = id, owner = inv.owner } or nil
      updates[i] = { item = item, inventory = inv.id }
    end
    inv.changed = true
    if server.syncInventory then server.syncInventory(inv) end
    inv:syncSlotsWithClients(updates, true)
    TriggerEvent('pockit:equipment:changed', source, id, not remove and entry or nil)
    return true
  end)
end
