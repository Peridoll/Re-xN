local Magazines = require 'pockit.magazines.shared'

return function(Inventory, Items, GetLocks)
  local function getWeapon(inventory, slot)
    local entry = inventory.items[slot]
    local weapon = entry and Items(entry.name)
    if weapon and Magazines.supports(weapon.name) then return entry, weapon end
  end

  local function lockSlots(inventory, changes)
    local keys = {}
    for slot in pairs(changes) do
      keys[#keys + 1] = ('inventory-%s:slot-%s'):format(inventory.id, slot)
    end
    return GetLocks(keys)
  end

  local function slotNumber(slot)
    return type(slot) == 'number' and slot >= 1 and slot < math.huge and slot % 1 == 0
  end

  local function usablePlayer(inventory, source)
    if not inventory or not inventory.player or inventory.usingItem or inventory.pockitUsingPouch then return end
    local state = Player(source).state
    return not state.invBusy and not state.dead and not state.isDead
  end

  local function canChangeWeapons(inventory, source)
    return usablePlayer(inventory, source) and Player(source).state.canUseWeapons ~= false
  end

  local function entry(name, metadata, count)
    return { name = name, count = count or 1, metadata = metadata }
  end

  local function commitChanges(inventory, changes)
    local weight, layoutChanged = inventory.weight, false
    local updates = {}
    for slot, replacement in pairs(changes) do
      local current = inventory.items[slot]
      if current then weight = weight - current.weight end
      local updated
      if replacement then
        local item = Items(replacement.name)
        local previous = current and Items(current.name)
        if not previous or previous.storage ~= item.storage then layoutChanged = true end
        updated = {
          name = item.name, label = item.label, description = item.description,
          slot = slot, count = replacement.count, metadata = replacement.metadata,
          stack = item.stack, close = item.close,
        }
        updated.weight = Inventory.SlotWeight(item, updated)
        weight = weight + updated.weight
      end
      updates[#updates + 1] = { item = updated or { slot = slot }, inventory = inventory.id }
    end

    if weight > inventory.maxWeight and weight > inventory.weight or
      StorageGrid and layoutChanged and not StorageGrid.fits(inventory, Items, changes) then return false end

    -- Both the weapon and the spare magazine belong to this inventory save.
    for _, update in ipairs(updates) do
      local slot = update.item.slot
      inventory.items[slot] = update.item.name and update.item or nil
    end
    inventory.weight = weight
    inventory.changed = true
    inventory:syncSlotsWithClients(updates, true)
    if server.syncInventory then server.syncInventory(inventory) end
    return true
  end

  local function planFill(inventory, slot, requestedType, selection, target)
    local magazine = inventory.items[slot]
    if not magazine or not Magazines.isMagazine(magazine.name) or
      (selection ~= nil and not Magazines.matchesSelection(magazine, selection)) then
      return false, 'invalid'
    end

    local saved = magazine.metadata
    local definition = Items(magazine.name).magazine
    local weaponName = definition and definition.weapon or saved.weapon
    local weapon = weaponName and Items(weaponName)
    local variant = definition and definition.variant or magazine.name
    if not weaponName then
      local _, held = getWeapon(inventory, inventory.weapon)
      weapon = held
    end

    if not weapon or not weapon.ammoname then return false, 'equip' end
    local rounds = Magazines.rounds(saved.ammo)
    local ammoType = saved.specialAmmo
    if requestedType == 'standard' then
      ammoType = nil
    elseif type(requestedType) == 'string' then
      ammoType = requestedType
    elseif requestedType ~= nil then
      return false, 'invalid'
    end
    if rounds > 0 and saved.specialAmmo ~= ammoType then return false, 'mixed' end
    if ammoType and not Magazines.allowsSpecial(weapon.name, variant, ammoType) then return false, 'ammo_type' end
    local capacity = Magazines.capacity(weapon.name, variant, ammoType)
    if not capacity then return false, 'mismatch' end
    local fillTo = math.min(capacity, target or capacity)
    if rounds >= fillTo then return false, 'full' end
    local changes = {}
    local needed = fillTo - rounds
    for ammoSlot = 1, inventory.slots do
      local ammo = inventory.items[ammoSlot]
      if ammo and ammo.name == weapon.ammoname and ammo.metadata.type == ammoType then
        local used = math.min(needed, ammo.count)
        changes[ammoSlot] = used < ammo.count and entry(ammo.name, ammo.metadata, ammo.count - used)
        needed = needed - used
        if needed == 0 then break end
      end
    end

    local filled = fillTo - needed
    if filled == rounds then return false, 'no_ammo' end
    local destination = slot
    if magazine.count > 1 then
      for candidate = 1, inventory.slots do
        if not inventory.items[candidate] or changes[candidate] == false then
          destination = candidate
          break
        end
      end
      if destination == slot then return false, 'space' end
      changes[slot] = entry(magazine.name, saved, magazine.count - 1)
    end
    local updated = Magazines.spare(weapon, variant, filled, ammoType, Items)
    updated.pockitEquipment = saved.pockitEquipment
    changes[destination] = entry(Magazines.itemName(weapon.name, variant), updated)
    return { changes = changes, magazine = magazine, from = rounds, target = filled, capacity = capacity }
  end

  local fills, nextFill = {}, 0
  lib.callback.register('ptech_pokit_weapon:fillMagazine', function(source, slot, requestedType, selection, ticket)
    local inventory = Inventory(source)
    if not usablePlayer(inventory, source) or not slotNumber(slot) then return false, 'busy' end

    local now = GetGameTimer()
    if ticket == nil then
      local plan, reason = planFill(inventory, slot, requestedType, selection)
      if not plan then return false, reason end
      local duration = Magazines.fillDuration(plan.target - plan.from)
      nextFill = nextFill + 1
      fills[source] = {
        id = nextFill, inventory = inventory, slot = slot, magazine = plan.magazine,
        selection = Magazines.selection(plan.magazine), requestedType = requestedType,
        target = plan.target, readyAt = now + duration,
      }
      return true, { id = nextFill, from = plan.from, target = plan.target, capacity = plan.capacity, duration = duration }
    end

    local pending = fills[source]
    if not pending or pending.id ~= ticket or pending.slot ~= slot or pending.inventory ~= inventory or
        inventory.items[slot] ~= pending.magazine or now < pending.readyAt or now > pending.readyAt + 5000 then
      return false, 'invalid'
    end
    fills[source] = nil
    local plan, reason = planFill(inventory, slot, pending.requestedType, pending.selection, pending.target)
    if not plan then return false, reason end
    local locks <close> = lockSlots(inventory, plan.changes)
    if not locks then return false, 'busy' end
    if not commitChanges(inventory, plan.changes) then return false, 'space' end
    return true, plan.target, plan.capacity
  end)

  AddEventHandler('playerDropped', function()
    fills[source] = nil
  end)

  local function restoreOverflow(inventory, changes, ammoName, ammoType, remaining)
    if remaining == 0 then return true end
    local item = Items(ammoName)
    if not item then return false end
    local metadata = { type = ammoType }
    local limit = StorageWeaponRules and StorageWeaponRules.stackLimit(item, metadata) or math.huge

    for slot = 1, inventory.slots do
      local current = inventory.items[slot]
      if not changes[slot] and current and current.name == ammoName and current.metadata.type == ammoType and current.count < limit then
        local added = math.min(remaining, limit - current.count)
        changes[slot] = entry(ammoName, current.metadata, current.count + added)
        remaining = remaining - added
        if remaining == 0 then return true end
      end
    end
    for slot = 1, inventory.slots do
      if not changes[slot] and not inventory.items[slot] then
        local added = math.min(remaining, limit)
        changes[slot] = entry(ammoName, metadata, added)
        remaining = remaining - added
        if remaining == 0 then return true end
      end
    end
    return false
  end

  local function findSpare(equipment, ammoRows, inventory, weaponName, ammoType, requestedSlot, mode, cursor)
    if equipment and mode == 'manual' then return nil, nil, 'use_equipment' end
    local first, firstIndex
    if mode == 'auto' and equipment then
      for index, slot in ipairs(equipment.slots) do
        if slot.kind == 'magazine' and slot.orientation == 'vertical' and equipment.available(slot.id, ammoRows) then
          local candidate = equipment.find(inventory.owner, inventory.items, slot.id)
          if Magazines.canSwap(candidate, weaponName) and candidate.metadata.specialAmmo == ammoType then
            if not first then first, firstIndex = candidate, index end
            if index > cursor then return candidate, index end
          end
        end
      end
    elseif mode == 'auto' then
      for slot = 1, inventory.slots do
        local candidate = inventory.items[slot]
        if Magazines.canSwap(candidate, weaponName) and candidate.metadata.specialAmmo == ammoType and
          (not first or candidate.metadata.ammo > first.metadata.ammo) then
          first, firstIndex = candidate, slot
        end
      end
    elseif slotNumber(requestedSlot) then
      local candidate = inventory.items[requestedSlot]
      if equipment and candidate then
        local id = equipment.assignment(inventory.owner, candidate)
        local slot = id and equipment.byId[id]
        if not slot or slot.kind ~= 'magazine' or not equipment.available(id, ammoRows) then
          return nil, nil, 'not_equipped'
        end
        if mode == 'horizontal' and slot.orientation ~= 'horizontal' then return end
      elseif mode ~= 'manual' then
        return
      end
      if not Magazines.canSwap(candidate, weaponName) then
        if mode == 'manual' and candidate and Magazines.isMagazine(candidate.name) then
          local rounds = Magazines.rounds(candidate.metadata and candidate.metadata.ammo)
          return nil, nil, rounds == 0 and 'empty' or 'mismatch'
        end
        return
      end

      return candidate
    end
    return first, firstIndex
  end

  local function stageSwap(inventory, changes, weaponSlot, weapon, metadata, spare, rounds, cursor, equipment)
    local updated, returned, remaining, overflow, spareOverflow = Magazines.swap(weapon, metadata, spare.metadata, rounds, Items)
    updated.pockitMagazine.reloadCursor = cursor
    updated.pockitMagazine.cursorEquipped = equipment ~= nil
    returned.pockitEquipment = equipment and spare.metadata.pockitEquipment or nil
    changes[weaponSlot] = entry(weapon.name, updated)
    changes[spare.slot] = entry(Magazines.itemName(weapon.name, returned.variant), returned)
    if metadata.specialAmmo == spare.metadata.specialAmmo then
      overflow, spareOverflow = overflow + spareOverflow, 0
    end
    if not restoreOverflow(inventory, changes, weapon.ammoname, metadata.specialAmmo, overflow) or
        not restoreOverflow(inventory, changes, weapon.ammoname, spare.metadata.specialAmmo, spareOverflow) then return end
    Items.RecordWeaponShots(weapon, updated, Magazines.rounds(metadata.ammo) - remaining)
    return updated
  end

  function Magazines.findAkimboSpare(inventory, weaponName, excluded)
    local equipment = StorageEquipmentRules
    if not equipment then return end
    local ammoRows = equipment.ammoRows(inventory.items, inventory.owner)
    local horizontal, horizontalIndex
    for index, slot in ipairs(equipment.slots) do
      if slot.kind == 'magazine' and equipment.available(slot.id, ammoRows) then
        local spare = equipment.find(inventory.owner, inventory.items, slot.id)
        if Magazines.canSwap(spare, weaponName) and not spare.metadata.specialAmmo and not (excluded and excluded[spare.slot]) then
          if slot.orientation == 'vertical' then return spare, index end
          if not horizontal and slot.orientation == 'horizontal' then horizontal, horizontalIndex = spare, index end
        end
      end
    end
    return horizontal, horizontalIndex
  end

  function Magazines.swapAkimbo(inventory, hands)
    local changes = {}
    local first, second = hands[1], hands[2]
    if Magazines.rounds(second.entry.metadata.ammo) < Magazines.rounds(first.entry.metadata.ammo) then
      first, second = second, first
    end
    for _, hand in ipairs({ first, second }) do
      local equipped, weapon = hand.entry, hand.item
      local variant = Magazines.installedVariant(weapon.name, equipped.metadata)
      if Magazines.capacity(weapon.name, variant) and (equipped.metadata.durability or 0) > 0 then
        local spare, cursor = Magazines.findAkimboSpare(inventory, weapon.name, changes)
        if spare and not stageSwap(inventory, changes, equipped.slot, weapon, equipped.metadata,
            spare, Magazines.rounds(equipped.metadata.ammo), cursor, StorageEquipmentRules) then
          return nil, nil, 'storage'
        end
      end
    end
    if not next(changes) then return nil, nil, 'no_spare' end
    local locks <close> = lockSlots(inventory, changes)
    if not locks then return nil, nil, 'busy' end
    if not commitChanges(inventory, changes) then return nil, nil, 'storage' end
    return inventory.items[hands[1].entry.slot], inventory.items[hands[2].entry.slot]
  end

  lib.callback.register('ptech_pokit_weapon:swapMagazine', function(source, weaponSlot, revision, reportedRounds, requestedSlot, mode, selection)
    local inventory = Inventory(source)
    if not canChangeWeapons(inventory, source) or not slotNumber(weaponSlot) or inventory.weapon ~= weaponSlot then
      return false, 'busy'
    end

    local equipped, weapon = getWeapon(inventory, weaponSlot)
    local metadata = equipped and equipped.metadata
    local installed = metadata and metadata.pockitMagazine
    if not metadata or not Magazines.capacity(weapon.name, Magazines.installedVariant(weapon.name, metadata), metadata.specialAmmo) or
      (installed and installed.revision) ~= revision or (metadata.durability or 0) <= 0 or
      (mode ~= 'auto' and mode ~= 'manual' and mode ~= 'horizontal') or
      type(reportedRounds) ~= 'number' or reportedRounds < 0 or reportedRounds >= math.huge then
      return false, 'invalid'
    end

    local equipment = StorageEquipmentRules
    local ammoRows = equipment and equipment.ammoRows(inventory.items, inventory.owner) or 0
    local wasEquipped = equipment ~= nil
    local cursor = installed and installed.cursorEquipped == wasEquipped and Magazines.rounds(installed.reloadCursor) or 0
    local spare, nextCursor, reason = findSpare(equipment, ammoRows, inventory, weapon.name, metadata.specialAmmo, requestedSlot, mode, cursor)
    if not spare then return false, reason or 'no_spare' end
    if mode ~= 'auto' and not Magazines.matchesSelection(spare, selection) then
      return false, 'no_spare'
    end

    local changes = {}
    local updated = stageSwap(inventory, changes, weaponSlot, weapon, metadata, spare, math.floor(reportedRounds),
      nextCursor or cursor, equipment)
    if not updated then return false, 'space' end

    local locks <close> = lockSlots(inventory, changes)
    if not locks then return false, 'busy' end
    if not commitChanges(inventory, changes) then return false, 'space' end
    return true, updated
  end)
end
