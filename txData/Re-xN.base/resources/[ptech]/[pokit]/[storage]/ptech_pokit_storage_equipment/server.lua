local Equipment = require 'modules.equipment.shared'
local clothingResource = 'ptech_pokit_clothing_catalog'

local function isClothing(entry)
  return entry and (entry.name == 'pokit_clothing' or entry.name == 'pokit_outfit')
end

return function(Inventory, Items, GetLocks)
  function Inventory.IsEquipped(inv, entry)
    return inv and inv.player and Equipment.assignment(inv.owner, entry)
  end

  local function accepts(id, entry)
    return entry and Equipment.accepts(id, Items(entry.name), entry, Items.containers[entry.name] ~= nil)
  end

  function Inventory.GetEquippedPouch(player, id)
    local slot = Equipment.byId[id]
    if not player or not player.player or not slot or slot.kind ~= 'pouch' then return end
    local bag = Equipment.find(player.owner, player.items, id)
    if not accepts(id, bag) then return end
    local container = Inventory.GetContainerFromSlot(player, bag.slot)
    if container and container.type == 'container' then return container, bag end
  end

  local function resolve(source, id)
    local inv = Inventory(source)
    if not inv or not inv.player or not Equipment.byId[id] or Player(source).state.invBusy then return end
    return inv, Equipment.find(inv.owner, inv.items, id)
  end

  local function slotLock(inv, slot)
    return ('inventory-%s:slot-%s'):format(inv.id, slot)
  end

  local function assign(source, id, slot, remove)
    if type(id) ~= 'string' then return false end
    local inv, previous = resolve(source, id)
    if not inv then return false end

    local entry
    if remove then
      if not previous or (slot ~= nil and previous.slot ~= slot) then return false end
      entry = previous
    else
      if type(slot) ~= 'number' or slot % 1 ~= 0 or slot < 1 or slot > inv.slots then return false end
      entry = inv.items[slot]
      if not accepts(id, entry) then return false end
      if entry == previous then return true end
      if Inventory.IsEquipped(inv, entry) then return false end
    end

    local replaced = {}
    if previous then replaced[#replaced + 1] = previous end
    if not remove and entry.name == 'pokit_outfit' then
      for _, piece in ipairs(entry.metadata.pokitOutfit) do
        local worn = type(piece) == 'table' and Equipment.find(inv.owner, inv.items, piece.slot)
        if worn and worn.name == 'pokit_clothing' then replaced[#replaced + 1] = worn end
      end
    end
    local locks = { slotLock(inv, entry.slot) }
    for _, old in ipairs(replaced) do
      if old ~= entry then locks[#locks + 1] = slotLock(inv, old.slot) end
    end
    local active <close> = GetLocks(locks)
    if not active then return false end

    local changes = {}
    for _, old in ipairs(replaced) do
      old.metadata.pockitEquipment = nil
      changes[#changes + 1] = { item = old, inventory = inv.id }
      if inv.weapon == old.slot then
        inv.weapon = nil
        TriggerClientEvent('ox_inventory:disarm', source, true)
      end
    end
    if not remove then
      entry.metadata.pockitEquipment = { id = id, owner = inv.owner }
      changes[#changes + 1] = { item = entry, inventory = inv.id }
    end

    inv.changed = true
    if server.syncInventory then server.syncInventory(inv) end
    inv:syncSlotsWithClients(changes, true)
    TriggerEvent('pockit:equipment:changed', source, id, not remove and entry or nil)
    return true
  end

  if exports then
    exports('SetClothingEquipment', function(source, id, slot, remove)
      if GetInvokingResource() ~= clothingResource then return false end
      local slotDefinition = Equipment.byId[id]
      if not slotDefinition or slotDefinition.kind then return false end
      return assign(source, id, slot, remove)
    end)
  end
  lib.callback.register('pockit:equipment:set', function(source, id, slot, remove)
    if type(id) ~= 'string' or (remove ~= true and (type(slot) ~= 'number' or slot % 1 ~= 0)) then return false end
    local inv, previous = resolve(source, id)
    if not inv then return false end
    local entry = inv.items[slot]
    if remove == true then entry = previous end
    if isClothing(entry) then
      if not accepts(id, entry) or GetResourceState(clothingResource) ~= 'started' then return false end
      return exports[GetCurrentResourceName()]:EquipClothing(source, entry.slot, remove == true)
    end
    return assign(source, id, slot, remove == true)
  end)
  lib.callback.register('pockit:equipment:pouch', function(source, id)
    if type(id) ~= 'string' then return end
    local inv = resolve(source, id)
    if not inv then return end
    local pouch = Inventory.GetEquippedPouch(inv, id)
    if not pouch then return end
    return { id = pouch.id, slots = pouch.slots, items = pouch.items }
  end)
end
