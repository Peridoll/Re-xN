local Equipment = require 'modules.equipment.shared'
local clothingResource = 'ptech_robelle_catalog'

local function isClothing(entry)
  return entry and (entry.name == 'pokit_clothing' or entry.name == 'pokit_outfit')
end

return function(Inventory, Items, GetLocks)
  local function isEquipped(inv, entry)
    if not inv or not inv.player then return end
    local id = Equipment.assignment(inv.owner, entry)
    if not id then return end
    if Equipment.available(id) or Equipment.available(id, Equipment.ammoRows(inv.items, inv.owner)) then return id end
  end

  local function accepts(id, entry)
    return entry and Equipment.accepts(id, Items(entry.name), entry, Items.containers[entry.name] ~= nil)
  end

  local function getEquippedPouch(player, id)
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

  local function syncEquipment(inv, changes)
    inv.changed = true
    inv:syncSlotsWithClients(changes, true)
    if server.syncInventory then server.syncInventory(inv) end
  end

  local function assign(source, id, slot, remove, destination)
    if type(id) ~= 'string' then return false end
    local inv, previous = resolve(source, id)
    if not inv then return false end

    local entry
    if remove then
      if not previous or (slot ~= nil and previous.slot ~= slot) then return false end
      entry = previous
      if destination ~= nil and (type(destination) ~= 'number' or destination % 1 ~= 0 or destination < 1 or
          destination > inv.slots or inv.items[destination] and inv.items[destination] ~= entry) then return false end
      if Equipment.byId[id].kind == 'hand' and destination == nil then return false end
    else
      if type(slot) ~= 'number' or slot % 1 ~= 0 or slot < 1 or slot > inv.slots then return false end
      if id == 'ammoPouch' and not Equipment.hasEquippedFirearm(inv.items, inv.owner) then return false end
      entry = inv.items[slot]
      if not Equipment.available(id, Equipment.ammoRows(inv.items, inv.owner)) or not accepts(id, entry) then return false end
      if entry == previous then return true end
      if Inventory.IsEquipped(inv, entry) then return false end
    end

    local replaced = {}
    if not remove and Equipment.byId[id].kind == 'hand' then
      local twoHanded = Equipment.hands(Items(entry.name)) == 2
      if twoHanded then id = 'leftHand' end
      for _, hand in ipairs({ 'leftHand', 'rightHand' }) do
        local old = Equipment.find(inv.owner, inv.items, hand)
        if old and (hand == id or twoHanded or Equipment.hands(Items(old.name)) == 2) then
          replaced[#replaced + 1] = old
        end
      end
    elseif previous then
      replaced[#replaced + 1] = previous
    end
    if not remove and entry.name == 'pokit_outfit' then
      for _, piece in ipairs(entry.metadata.pokitOutfit) do
        local worn = type(piece) == 'table' and Equipment.find(inv.owner, inv.items, piece.slot)
        if worn and worn.name == 'pokit_clothing' then replaced[#replaced + 1] = worn end
      end
    end
    local locks = { slotLock(inv, entry.slot) }
    if destination and destination ~= entry.slot then locks[#locks + 1] = slotLock(inv, destination) end
    for _, old in ipairs(replaced) do
      if old ~= entry then locks[#locks + 1] = slotLock(inv, old.slot) end
    end
    local active <close> = GetLocks(locks)
    if not active then return false end

    if #replaced > 0 and StorageGrid then
      local projected = {}
      for _, old in ipairs(replaced) do
        local returned = table.clone(old)
        returned.metadata = table.clone(old.metadata)
        returned.metadata.pockitEquipment = nil
        if remove and destination and destination ~= old.slot then
          projected[old.slot] = false
          returned.slot = destination
        end
        projected[returned.slot] = returned
      end
      if not remove then
        local equipped = table.clone(entry)
        equipped.metadata = table.clone(entry.metadata)
        equipped.metadata.pockitEquipment = { id = id, owner = inv.owner }
        projected[entry.slot] = equipped
      end
      if not StorageGrid.fits(inv, Items, projected) then return false end
    end

    local changes = {}
    for _, old in ipairs(replaced) do
      old.metadata.pockitEquipment = nil
      if inv.weapon == old.slot then
        inv.weapon = nil
        TriggerClientEvent('ox_inventory:disarm', source, true)
      end
      if remove and destination and destination ~= old.slot then
        changes[#changes + 1] = { item = { slot = old.slot }, inventory = inv.id }
        inv.items[old.slot] = nil
        old.slot = destination
        inv.items[destination] = old
      end
      changes[#changes + 1] = { item = old, inventory = inv.id }
    end
    if not remove then
      entry.metadata.pockitEquipment = { id = id, owner = inv.owner }
      changes[#changes + 1] = { item = entry, inventory = inv.id }
    end

    syncEquipment(inv, changes)
    TriggerEvent('pockit:equipment:changed', source, id, not remove and entry or nil)
    return true
  end

  local function setClothing(source, id, slot, remove)
    local slotDefinition = Equipment.byId[id]
    if not slotDefinition or slotDefinition.kind then return false end
    return assign(source, id, slot, remove)
  end

  local function moveEquipment(source, inv, id, entry, previous, move)
    if type(move) ~= 'table' or type(move.fromId) ~= 'string' or move.fromId == id or not entry or
        Equipment.assignment(inv.owner, entry) ~= move.fromId then return false end
    local kind = Equipment.byId[id].kind
    local fromKind = Equipment.byId[move.fromId].kind
    local ammoRows = Equipment.ammoRows(inv.items, inv.owner)
    if not kind or kind ~= fromKind or not accepts(id, entry) or
        not Equipment.available(id, ammoRows) or not Equipment.available(move.fromId, ammoRows) then return false end
    if previous then
      if previous.slot ~= move.targetSlot or previous.name ~= move.targetName or
          not accepts(move.fromId, previous) then return false end
    elseif move.targetSlot ~= false then
      return false
    end
    if kind == 'hand' and (Equipment.hands(Items(entry.name)) ~= 1 or
        previous and Equipment.hands(Items(previous.name)) ~= 1) then return false end

    local locks = { slotLock(inv, entry.slot) }
    if previous then locks[#locks + 1] = slotLock(inv, previous.slot) end
    local active <close> = GetLocks(locks)
    if not active then return false end

    local assignment = { id = id, owner = inv.owner }
    local previousAssignment = { id = move.fromId, owner = inv.owner }
    entry.metadata.pockitEquipment = assignment
    local changes = { { item = entry, inventory = inv.id } }
    if previous then
      previous.metadata.pockitEquipment = previousAssignment
      changes[#changes + 1] = { item = previous, inventory = inv.id }
    end
    syncEquipment(inv, changes)
    TriggerEvent('pockit:equipment:changed', source, move.fromId, previous)
    TriggerEvent('pockit:equipment:changed', source, id, entry)
    return true
  end

  local function setEquipment(source, id, slot, remove, expectedName, destination)
    if type(id) ~= 'string' or (remove ~= true and (type(slot) ~= 'number' or slot % 1 ~= 0)) then return false end
    local inv, previous = resolve(source, id)
    if not inv then return false end
    local entry = inv.items[slot]
    if remove == true then entry = previous end
    if expectedName ~= nil and (not entry or entry.name ~= expectedName) then return false end
    if type(destination) == 'table' then
      if remove or type(expectedName) ~= 'string' or Inventory.Lock or not inv.open or inv.inspecting then return false end
      return moveEquipment(source, inv, id, entry, previous, destination)
    end
    if isClothing(entry) then
      if not accepts(id, entry) or GetResourceState(clothingResource) ~= 'started' then return false end
      return exports[GetCurrentResourceName()]:EquipClothing(source, entry.slot, remove == true)
    end
    return assign(source, id, slot, remove == true, remove == true and destination or nil)
  end

  local function readPouch(source, id)
    if type(id) ~= 'string' then return end
    local inv = resolve(source, id)
    if not inv then return end
    local pouch = getEquippedPouch(inv, id)
    if not pouch then return end
    return { id = pouch.id, slots = pouch.slots, items = pouch.items }
  end

  return {
    isEquipped = isEquipped,
    getEquippedPouch = getEquippedPouch,
    setClothing = setClothing,
    setEquipment = setEquipment,
    readPouch = readPouch,
  }
end
