local Magazines = require 'pockit.magazines.shared'

return function(Inventory, Items, GetLocks)
  local Equipment = StorageEquipment and require 'modules.equipment.shared'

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

  lib.callback.register('ptech_pokit_weapon:fillMagazine', function(source, slot, requestedType)
    local inventory = Inventory(source)
    if not usablePlayer(inventory, source) or not slotNumber(slot) then return false, 'busy' end

    local magazine = inventory.items[slot]
    if not magazine or not Magazines.isMagazine(magazine.name) then
      return false, 'invalid'
    end

    local saved = magazine.metadata
    local weapon = saved.weapon and Items(saved.weapon)
    local variant = saved.variant
    if not saved.weapon then
      local _, held = getWeapon(inventory, inventory.weapon)
      weapon = held
      variant = magazine.name == Magazines.item and Magazines.standard or magazine.name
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
    if rounds >= capacity then return false, 'full' end
    local changes = {}
    local needed = capacity - rounds
    for ammoSlot = 1, inventory.slots do
      local ammo = inventory.items[ammoSlot]
      if ammo and ammo.name == weapon.ammoname and ammo.metadata.type == ammoType then
        local used = math.min(needed, ammo.count)
        changes[ammoSlot] = used < ammo.count and entry(ammo.name, ammo.metadata, ammo.count - used)
        needed = needed - used
        if needed == 0 then break end
      end
    end

    local filled = capacity - needed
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
    updated.pockitAutoReload = saved.pockitAutoReload
    updated.pockitEquipment = saved.pockitEquipment
    changes[destination] = entry(Magazines.itemName(variant), updated)

    local locks <close> = lockSlots(inventory, changes)
    if not locks then return false, 'busy' end
    if not commitChanges(inventory, changes) then return false, 'space' end
    return true, filled, capacity
  end)

  lib.callback.register('ptech_pokit_weapon:setMagazineAutoReload', function(source, slot, selection, enabled)
    local inventory = Inventory(source)
    if Equipment or not usablePlayer(inventory, source) or not slotNumber(slot) then return false, 'busy' end
    if type(enabled) ~= 'boolean' then return false, 'invalid' end

    local magazine = inventory.items[slot]
    if not Magazines.matchesSelection(magazine, selection) or not Magazines.isMagazine(magazine.name)
      or magazine.count ~= 1 then
      return false, 'invalid'
    end
    if (magazine.metadata.pockitAutoReload == true) == enabled then return true, enabled end

    local metadata = table.clone(magazine.metadata)
    metadata.pockitAutoReload = enabled or nil
    local changes = { [slot] = entry(magazine.name, metadata) }
    local locks <close> = lockSlots(inventory, changes)
    if not locks then return false, 'busy' end
    if not commitChanges(inventory, changes) then return false, 'space' end
    return true, enabled
  end)

  local function findSpare(inventory, weaponName, requestedSlot, mode, cursor)
    local first, firstIndex
    if mode == 'auto' and Equipment then
      for index, slot in ipairs(Equipment.slots) do
        if slot.orientation == 'vertical' then
          local candidate = Equipment.find(inventory.owner, inventory.items, slot.id)
          if Magazines.canSwap(candidate, weaponName) then
            if not first then first, firstIndex = candidate, index end
            if index > cursor then return candidate, index end
          end
        end
      end
    elseif mode == 'auto' then
      for slot = 1, inventory.slots do
        local candidate = inventory.items[slot]
        if Magazines.canSwap(candidate, weaponName) and candidate.metadata.pockitAutoReload == true then
          if not first then first, firstIndex = candidate, slot end
          if slot > cursor then return candidate, slot end
        end
      end
    elseif slotNumber(requestedSlot) then
      local candidate = inventory.items[requestedSlot]
      if not Magazines.canSwap(candidate, weaponName) then
        if mode == 'manual' and candidate and Magazines.isMagazine(candidate.name) then
          local rounds = Magazines.rounds(candidate.metadata and candidate.metadata.ammo)
          return nil, nil, rounds == 0 and 'empty' or 'mismatch'
        end
        return
      end

      if not Equipment and mode == 'manual' then return candidate end
      if Equipment then
        local id = Equipment.assignment(inventory.owner, candidate)
        local slot = id and Equipment.byId[id]
        if slot and slot.kind == 'magazine' and
          (mode == 'manual' or mode == 'horizontal' and slot.orientation == 'horizontal') then
          return candidate
        end
        if mode == 'manual' then return nil, nil, 'not_equipped' end
      end
    end
    return first, firstIndex
  end

  lib.callback.register('ptech_pokit_weapon:swapMagazine', function(source, weaponSlot, revision, reportedRounds, requestedSlot, mode, selection)
    local inventory = Inventory(source)
    if not canChangeWeapons(inventory, source) or not slotNumber(weaponSlot) or inventory.weapon ~= weaponSlot then
      return false, 'busy'
    end

    local equipped, weapon = getWeapon(inventory, weaponSlot)
    local metadata = equipped and equipped.metadata
    local installed = metadata and metadata.pockitMagazine
    if not installed or not Magazines.capacity(weapon.name, installed.variant, metadata.specialAmmo) or
      installed.revision ~= revision or (metadata.durability or 0) <= 0 or
      type(reportedRounds) ~= 'number' or reportedRounds < 0 or reportedRounds >= math.huge then
      return false, 'invalid'
    end

    local wasEquipped = not not Equipment
    local cursor = installed.cursorEquipped == wasEquipped and Magazines.rounds(installed.reloadCursor) or 0
    local spare, nextCursor, reason = findSpare(inventory, weapon.name, requestedSlot, mode, cursor)
    if not spare then return false, reason or 'no_spare' end
    if mode ~= 'auto' and not Magazines.matchesSelection(spare, selection) then
      return false, 'no_spare'
    end

    local updated, returned = Magazines.swap(weapon, metadata, spare.metadata, math.floor(reportedRounds), Items)
    Items.RecordWeaponShots(weapon, updated, Magazines.rounds(metadata.ammo) - returned.ammo)
    updated.pockitMagazine.reloadCursor = nextCursor or cursor
    updated.pockitMagazine.cursorEquipped = wasEquipped
    returned.pockitEquipment = spare.metadata.pockitEquipment
    local changes = {
      [weaponSlot] = entry(weapon.name, updated),
      [spare.slot] = entry(Magazines.itemName(returned.variant), returned),
    }

    local locks <close> = lockSlots(inventory, changes)
    if not locks then return false, 'busy' end
    if not commitChanges(inventory, changes) then return false, 'space' end
    return true, updated
  end)
end
