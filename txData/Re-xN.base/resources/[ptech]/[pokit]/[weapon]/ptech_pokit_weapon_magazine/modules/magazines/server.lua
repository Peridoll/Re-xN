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

  lib.callback.register('ptech_pokit_weapon:fillMagazine', function(source, slot)
    local inventory = Inventory(source)
    if not usablePlayer(inventory, source) or not slotNumber(slot) then return false, 'busy' end

    local magazine = inventory.items[slot]
    if not magazine or magazine.name ~= Magazines.item and not Magazines.isLegacyClip(magazine.name) then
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
    local capacity = Magazines.capacity(weapon.name, variant, saved.specialAmmo)
    if not capacity then return false, 'mismatch' end

    local rounds = Magazines.rounds(saved.ammo)
    if rounds >= capacity then return false, 'full' end
    local changes = {}
    local needed = capacity - rounds
    for ammoSlot = 1, inventory.slots do
      local ammo = inventory.items[ammoSlot]
      if ammo and ammo.name == weapon.ammoname and ammo.metadata.type == saved.specialAmmo then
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
    changes[destination] = entry(Magazines.item, Magazines.spare(weapon, variant, filled, saved.specialAmmo, Items))

    local locks <close> = lockSlots(inventory, changes)
    if not locks then return false, 'busy' end
    if not commitChanges(inventory, changes) then return false, 'space' end
    return true, filled, capacity
  end)

  lib.callback.register('ptech_pokit_weapon:swapMagazine', function(source, weaponSlot, revision, reportedRounds)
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

    local spareSlot, spare
    for slot = 1, inventory.slots do
      local candidate = inventory.items[slot]
      if candidate and candidate.name == Magazines.item and candidate.count == 1 then
        local data = candidate.metadata
        if data.weapon == weapon.name and Magazines.capacity(weapon.name, data.variant, data.specialAmmo) and
          Magazines.rounds(data.ammo) > (spare and spare.ammo or 0) then
          spareSlot, spare = slot, data
        end
      end
    end
    if not spare then return false, 'no_spare' end

    local updated, returned = Magazines.swap(weapon, metadata, spare, math.floor(reportedRounds), Items)
    local changes = {
      [weaponSlot] = entry(weapon.name, updated),
      [spareSlot] = entry(Magazines.item, returned),
    }

    local locks <close> = lockSlots(inventory, changes)
    if not locks then return false, 'busy' end
    if not commitChanges(inventory, changes) then return false, 'space' end
    return true, updated
  end)
end
