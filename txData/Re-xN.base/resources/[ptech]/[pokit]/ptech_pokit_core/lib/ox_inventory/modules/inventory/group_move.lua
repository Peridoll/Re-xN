local GetLocks = require 'modules.locks'

local storageTypes = { stash = true, container = true, trunk = true, glovebox = true, drop = true, dumpster = true, temp = true }

local hookBatch = {
  __close = function(batch, err)
    for _, hook in ipairs(batch) do
      hook.success = batch.committed == true and not err
      getmetatable(hook).__close(hook, err)
    end
  end,
}

return function(Inventory, Items, triggerHooks, getClosestStashCoords)
  local function canAccess(player, right)
    if not StorageGrid or not StorageWindowEnabled or Inventory.Lock or Inventory(player.id) ~= player or Inventory(right.id) ~= right or player.inspecting or
        player.open ~= right.id or not right.openedBy[player.id] then return false end

    local ped = GetPlayerPed(player.id)
    if ped == 0 or (right.groups and not server.hasGroup(player, right.groups)) then return false end
    local instance = Player(player.id).state.instance
    if right.instance and instance ~= right.instance then return false end
    if right.coords and not getClosestStashCoords(ped, right, shared.windowDistance) then return false end

    if right.type == 'drop' then
      local drop = Inventory.Drops[right.id]
      if not drop or drop.instance ~= instance or #(GetEntityCoords(ped) - drop.coords) >= shared.windowDistance then return false end
    elseif right.type == 'trunk' or right.type == 'glovebox' then
      local vehicle = right.netid and NetworkGetEntityFromNetworkId(right.netid)
      if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end
      if right.type == 'glovebox' then return GetVehiclePedIsIn(ped, false) == vehicle end
      local lock = GetVehicleDoorLockStatus(vehicle)
      if lock > 1 and lock ~= 8 or #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) > 5 then return false end
    end
    return true
  end

  lib.callback.register('pockitStorageWindow:moveGroup', function(source, data)
    if not StorageGrid or type(data) ~= 'table' or type(data.moves) ~= 'table' or #data.moves < 1 then return false end
    local player = Inventory(source)
    local right = player and player.player and player.open and player.open ~= player.id and Inventory(player.open)
    if not right or not storageTypes[right.type] or not canAccess(player, right) then return false end

    local from, to
    if data.from == player.id and data.to == right.id then
      from, to = player, right
    elseif data.from == right.id and data.to == player.id then
      from, to = right, player
    else
      return false
    end
    if #data.moves > math.min(from.slots, to.slots) then return false end

    local containerSlot = right.type == 'container' and player.containerSlot
    local container = containerSlot and player.items[containerSlot]
    if right.type == 'container' and (not container or container.metadata.container ~= right.id) then return false end
    local containerItems = container and Items.containers[container.name]
    local sourceSlots, targetSlots, locks, moves = {}, {}, {}, {}
    local function addLock(inventory, slot)
      locks[#locks + 1] = ('inventory-%s:slot-%s'):format(inventory.id, slot)
    end

    for _, move in ipairs(data.moves) do
      if type(move) ~= 'table' or not StorageGrid.validSlot(from, move.fromSlot) or not StorageGrid.validSlot(to, move.toSlot) or
          sourceSlots[move.fromSlot] or targetSlots[move.toSlot] or
          from == player and move.fromSlot == containerSlot or to == player and move.toSlot == containerSlot then return false end
      sourceSlots[move.fromSlot], targetSlots[move.toSlot] = true, true
      addLock(from, move.fromSlot)
      addLock(to, move.toSlot)
      moves[#moves + 1] = move
    end
    if containerSlot then addLock(player, containerSlot) end

    local activeSlots <close> = GetLocks(locks)
    if not activeSlots then return false end
    local batch <close> = setmetatable({}, hookBatch)
    local original, moved, delta = {}, {}, 0
    for _, move in ipairs(moves) do
      local entry = from.items[move.fromSlot]
      if not entry or entry.name ~= move.name or entry.count ~= move.count or to.items[move.toSlot] or
          from.weapon == move.fromSlot or from.usingItem and from.usingItem.slot == move.fromSlot or
          Inventory.IsEquipped and Inventory.IsEquipped(from, entry) then return false end
      if to.type == 'container' then
        if Items.containers[entry.name] or entry.metadata.container then return false end
        if containerItems and ((containerItems.whitelist and not containerItems.whitelist[entry.name]) or
            (containerItems.blacklist and containerItems.blacklist[entry.name])) then return false end
      end
      original[move.fromSlot] = entry
      local copy = table.deepclone(entry)
      copy.slot = move.toSlot
      moved[move.toSlot] = copy
      delta = delta + entry.weight
    end

    local function targetFits()
      local projected = table.clone(to.items)
      for slot, entry in pairs(moved) do
        if projected[slot] then return false end
        projected[slot] = entry
      end
      local equipment = StorageEquipmentRules
      local ammoRows = to.player and equipment and equipment.ammoRows(projected, to.owner)
      local function isReserved(entry)
        return equipment.reserves(equipment.assignment(to.owner, entry), ammoRows)
      end
      return (from.type == 'container' or to.weight + delta <= to.maxWeight) and
        StorageWeaponRules.validatePositions(to.slots, projected, Items, data.positions,
          to.player and equipment and isReserved or nil)
    end
    if not targetFits() then return false end

    for _, move in ipairs(moves) do
      local hook = triggerHooks('swapItems', {
        source = source, action = 'move',
        fromInventory = from.id, fromType = from.type, fromSlot = table.deepclone(original[move.fromSlot]),
        toInventory = to.id, toType = to.type, toSlot = move.toSlot, count = move.count,
      })
      batch[#batch + 1] = hook
      if not hook.success then return false end
    end

    if not canAccess(player, right) or (container and (player.containerSlot ~= containerSlot or player.items[containerSlot] ~= container)) or
        not targetFits() then return false end
    for _, move in ipairs(moves) do
      local entry, snapshot = from.items[move.fromSlot], moved[move.toSlot]
      if entry ~= original[move.fromSlot] or entry.count ~= snapshot.count or entry.name ~= snapshot.name or entry.weight ~= snapshot.weight or
          not table.matches(entry.metadata, snapshot.metadata) or from.weapon == move.fromSlot or
          from.usingItem and from.usingItem.slot == move.fromSlot or
          Inventory.IsEquipped and Inventory.IsEquipped(from, entry) then return false end
    end

    local sourceUpdates, targetUpdates = {}, {}
    for _, move in ipairs(moves) do
      from.items[move.fromSlot] = nil
      local entry = moved[move.toSlot]
      to.items[move.toSlot] = entry
      sourceUpdates[#sourceUpdates + 1] = { item = { slot = move.fromSlot }, inventory = from.id }
      targetUpdates[#targetUpdates + 1] = { item = entry, inventory = to.id }
    end
    from.weight, to.weight = from.weight - delta, to.weight + delta
    if from.changed ~= nil then from.changed = true end
    if to.changed ~= nil then to.changed = true end
    if container then
      Inventory.ContainerWeight(container, right.weight, player)
      local playerUpdates = from == player and sourceUpdates or targetUpdates
      playerUpdates[#playerUpdates + 1] = { item = container, inventory = player.id }
    end
    batch.committed = true

    from:syncSlotsWithClients(sourceUpdates, true)
    to:syncSlotsWithClients(targetUpdates, true)
    if server.syncInventory then server.syncInventory(player) end
    return true
  end)
end
