return function(Inventory, Items, GetLocks)
  local function findPart(inv, name)
    for slot = 1, inv.slots do
      local entry = inv.items[slot]
      if entry and entry.name == name and entry.count > 0 and next(entry.metadata or {}) == nil then
        return slot
      end
    end
  end

  local function returnSlot(inv, part)
    if not StorageGrid then return Inventory.GetSlotForItem(inv, part.name, {}) end

    local plan = StorageGrid.planAdd(inv, part, 1, {}, nil, Items, function(metadata, count)
      return metadata, count
    end)
    return plan and plan[1].slot
  end

  exports('SetInventoryWeaponComponent', function(source, slot, serial, componentName, attach)
    if GetInvokingResource() ~= 'ptech_pokit_weapon_custom' or type(attach) ~= 'boolean' then return false end

    local inv = Inventory(source)
    if not inv or not inv.player or inv.usingItem or inv.pockitUsingPouch then return false, 'busy' end
    local state = Player(source).state
    if state.invBusy or state.dead or state.isDead or state.canUseWeapons == false then return false, 'busy' end

    local weapon = inv.items[slot]
    local item = weapon and Items(weapon.name)
    if not item or not item.weapon or weapon.count ~= 1 or
      type(serial) ~= 'string' or serial == '' or weapon.metadata.serial ~= serial then
      return false, 'weapon_changed'
    end

    local part = Items(componentName)
    if not part or not part.component then return false, 'unavailable' end

    local components = table.clone(weapon.metadata.components or {})
    local installed
    for index, name in ipairs(components) do
      local existing = Items(name)
      if name == componentName then
        installed = index
      elseif attach and existing and existing.type == part.type then
        return false, 'occupied'
      end
    end
    if (installed ~= nil) == attach then return true end

    local partSlot = attach and findPart(inv, part.name) or nil
    if not attach then partSlot = returnSlot(inv, part) end
    if not partSlot then return false, attach and 'no_part' or 'inventory_full' end

    local lock <close> = GetLocks({
      ('inventory-%s:slot-%s'):format(inv.id, slot),
      ('inventory-%s:slot-%s'):format(inv.id, partSlot),
    })
    if not lock then return false, 'busy' end

    if attach then
      components[#components + 1] = part.name
    else
      table.remove(components, installed)
    end

    local updatedWeapon = table.clone(weapon)
    updatedWeapon.metadata = table.clone(weapon.metadata)
    updatedWeapon.metadata.components = components
    updatedWeapon.weight = Inventory.SlotWeight(item, updatedWeapon)

    local loose = inv.items[partSlot]
    local looseCount = (loose and loose.count or 0) + (attach and -1 or 1)
    local updatedPart
    if looseCount > 0 then
      updatedPart = loose and table.clone(loose) or {
        name = part.name, label = part.label, description = part.description,
        slot = partSlot, metadata = {}, stack = part.stack, close = part.close,
      }
      updatedPart.count = looseCount
      updatedPart.weight = Inventory.SlotWeight(part, updatedPart)
    end

    -- Move the part between slots as a single inventory update.
    local weight = inv.weight - weapon.weight - (loose and loose.weight or 0)
      + updatedWeapon.weight + (updatedPart and updatedPart.weight or 0)
    if weight > inv.maxWeight and weight > inv.weight then return false, 'inventory_full' end

    inv.items[slot], inv.items[partSlot] = updatedWeapon, updatedPart
    inv.weight = weight
    inv.changed = true
    inv:syncSlotsWithClients({
      { item = updatedWeapon, inventory = inv.id },
      { item = updatedPart or { slot = partSlot }, inventory = inv.id },
    }, true)
    if server.syncInventory then server.syncInventory(inv) end
    return true
  end)
end
