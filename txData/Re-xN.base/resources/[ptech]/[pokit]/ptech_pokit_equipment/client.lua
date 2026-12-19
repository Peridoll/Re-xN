local Equipment = require 'modules.equipment.shared'

local function equippedId(entry)
  local mark = entry and entry.metadata and entry.metadata.pockitEquipment
  if type(mark) == 'table' and Equipment.byId[mark.id] then return mark.id end
end

local function preview(entry, Items)
  if not entry then return end
  local item = Items[entry.name]
  local image = entry.metadata.imageurl or item?.client?.image
  if not image then
    image = ('%s/%s.png'):format(client.imagepath, entry.metadata.image or entry.name)
  end
  return {
    slot = entry.slot, name = entry.name, label = entry.metadata.label or entry.label or item?.label or entry.name,
    image = image, count = entry.count, rounds = entry.metadata.ammo,
    storage = item and item.storage and {
      width = item.storage.width, height = item.storage.height, mask = item.storage.cells,
    },
  }
end

return function(context)
  local Items = require 'modules.items.client'
  local selections, customKeys = {}, {}
  local keyActions = { 'leftHand', 'rightHand', 'quick3', 'quick4', 'quick5', 'akimbo' }
  local quickSlots = { quick3 = 3, quick4 = 4, quick5 = 5 }
  local keyCodes = {}
  local active, stopped
  for code = 48, 57 do keyCodes[string.char(code)] = code end
  for code = 65, 90 do keyCodes[string.char(code)] = code end
  for number = 1, 12 do keyCodes['F' .. number] = 111 + number end

  local keyLayoutStore = 'pokit.equipment.keys.v2'
  local ok, savedLayout = pcall(json.decode, GetResourceKvpString(keyLayoutStore) or '')
  savedLayout = ok and type(savedLayout) == 'table' and savedLayout or nil
  for _, id in ipairs(keyActions) do
    local key
    if savedLayout then key = savedLayout[id] else key = GetResourceKvpString('pokit.equipment.key.' .. id) end
    if key == '' or keyCodes[key] then customKeys[id] = key end
  end

  local function find(id)
    for _, entry in pairs(context.inventory() or {}) do
      if equippedId(entry) == id then return entry end
    end
  end

  local function canAkimbo(left, right)
    return left and right and Equipment.hands(Items[left.name]) == 1 and Equipment.hands(Items[right.name]) == 1 and
      type(context.canAkimbo) == 'function' and context.canAkimbo(left, right) == true
  end

  local function hasAkimbo()
    return canAkimbo(find('leftHand'), find('rightHand')) == true
  end

  local function defaultKey(id)
    return Equipment.byId[id] and Equipment.byId[id].key or quickSlots[id] and tostring(quickSlots[id])
  end

  local function assignedKey(id)
    local key = customKeys[id]
    if key == '' then return end
    return key or defaultKey(id)
  end

  -- On migration, keep explicit settings ahead of defaults and keep the legacy Akimbo override.
  local occupied = {}
  if keyCodes[customKeys.akimbo] then occupied[customKeys.akimbo] = 'akimbo' end
  for _, id in ipairs(keyActions) do
    local key = customKeys[id]
    if keyCodes[key] then
      if occupied[key] and occupied[key] ~= id then customKeys[id] = '' else occupied[key] = id end
    end
  end
  for _, id in ipairs(keyActions) do
    local key = defaultKey(id)
    if customKeys[id] == nil and key and occupied[key] then customKeys[id] = '' end
  end

  local function showFigure(ped)
    SendNUIMessage({
      action = 'pockitEquipment:figure',
      data = IsPedMale(ped) and 'male' or 'female',
    })
  end

  local function refreshSlots()
    local slots = {}
    local inventory = context.inventory()
    local ammoRows = Equipment.ammoRows(inventory)
    local showAmmoPouch = Equipment.hasEquippedFirearm(inventory)
    local left, right = find('leftHand'), find('rightHand')
    local only = left or right
    local twoHanded = only and not (left and right) and Equipment.hands(Items[only.name]) == 2
    local function add(id, entry, combined, hidden)
      local slot = Equipment.byId[id]
      if Equipment.available(id, ammoRows) then
        local bindingId = combined and 'leftHand' or id
        slots[#slots + 1] = {
          id = id,
          label = slot.label,
          kind = slot.kind,
          combined = combined,
          hidden = hidden,
          bindingId = bindingId,
          row = slot.row,
          column = slot.column,
          key = assignedKey(bindingId),
          item = preview(entry, Items),
        }
      end
    end
    if twoHanded then
      add(equippedId(only), only, true)
    else
      add('leftHand', left)
      add('rightHand', right)
    end
    local akimboAvailable = canAkimbo(left, right)
    local akimboKey = assignedKey('akimbo')
    if akimboAvailable then
      slots[#slots + 1] = { id = 'akimbo', kind = 'akimbo', label = 'アキンボ', key = akimboKey,
        canDraw = type(context.drawAkimbo) == 'function' }
    end
    local akimboTakesThird = akimboKey and akimboAvailable
    for index = 3, 5 do
      local id = 'quick' .. index
      slots[#slots + 1] = {
        id = id, kind = 'quickKey', slot = index,
        key = (index ~= 3 or not akimboTakesThird) and assignedKey(id) or nil,
      }
    end
    for _, slot in ipairs(Equipment.slots) do
      if slot.row then add(slot.id, find(slot.id), nil, slot.kind == 'ammoPouch' and not showAmmoPouch) end
    end
    SendNUIMessage({ action = 'pockitEquipment:slots', data = slots })
  end

  local function ready(_, cb)
    showFigure(PlayerPedId())
    refreshSlots()
    cb(true)
  end

  local function set(data, cb)
    if not context.canEdit() or type(data) ~= 'table' then return cb(false) end
    local ok = lib.callback.await('pockit:equipment:set', false, data.id, data.slot, data.remove == true,
      data.name, data.move or data.toSlot)
    if not ok then lib.notify({ type = 'error', description = locale('pockit_equip_failed') }) end
    cb(ok == true)
  end

  local function refill(data, cb)
    if not context.canEdit() or type(data) ~= 'table' then return cb(false) end
    local definition = Equipment.byId[data.id]
    local item = definition and definition.kind == 'magazine' and find(data.id)
    if not item or not Equipment.available(data.id, Equipment.ammoRows(context.inventory())) or item.slot ~= data.slot or
        item.name ~= data.name or item.metadata.ammo ~= 0 then return cb(false) end
    cb(context.refillMagazine(item) == true)
  end

  local function openPouch(data, cb)
    if not context.canEdit() or type(data) ~= 'table' then return cb(false) end
    local slot = Equipment.byId[data.id]
    local entry = slot and (slot.kind == 'pouch' or slot.kind == 'ammoPouch') and find(data.id)
    cb(entry and context.openPouch(entry) or false)
  end

  local function bindHand(data, cb)
    if not context.canEdit() or type(data) ~= 'table' then return cb(false) end
    local id, key = data.id, data.key
    local slot = Equipment.byId[id]
    local editable = id == 'akimbo' or quickSlots[id] or slot and slot.kind == 'hand'
    if not editable or key ~= false and key ~= '' and not keyCodes[key] then return cb(false) end
    if id == 'akimbo' and keyCodes[key] and not hasAkimbo() then return cb(false) end
    if keyCodes[key] and quickSlots[id] then
      local inventory = context.inventory()
      local entry = inventory and inventory[quickSlots[id]]
      if not entry or equippedId(entry) then return cb(false) end
    elseif keyCodes[key] and slot and slot.kind == 'hand' then
      if not find(id) then return cb(false) end
    end
    local effectiveKey = key == false and defaultKey(id) or key
    local nextKeys = table.clone(customKeys)
    if keyCodes[effectiveKey] then
      for _, other in ipairs(keyActions) do
        if other ~= id and assignedKey(other) == effectiveKey then nextKeys[other] = '' end
      end
    end
    nextKeys[id] = key or nil
    local saved = pcall(function() SetResourceKvp(keyLayoutStore, json.encode(nextKeys)) end)
    if not saved then return cb(false) end
    customKeys = nextKeys
    refreshSlots()
    cb(true)
  end

  local function useHand(id)
    if not context.canActivate(true) then return end
    if id == 'akimbo' and not hasAkimbo() then return end
    if context.handleHands and context.handleHands(id, find('leftHand'), find('rightHand')) then return end
    local entry = find(id)
    if id == 'leftHand' and not entry then
      local right = find('rightHand')
      if right and Equipment.hands(Items[right.name]) == 2 then entry = right end
    elseif id == 'rightHand' and entry and not find('leftHand') and Equipment.hands(Items[entry.name]) == 2 then
      return
    end
    if entry then context.useHand(entry.slot) end
  end

  local function drawAkimbo(_, cb)
    if type(context.drawAkimbo) ~= 'function' or not context.canEdit() or not hasAkimbo() then return cb(false) end
    context.drawAkimbo(function() useHand('akimbo') end)
    cb(true)
  end

  local function beginPouch(id, input)
    if active or not context.canActivate() or not find(id) then return end
    local press = { id = id, input = input, started = GetGameTimer() }
    active = press

    CreateThread(function()
      local ok, snapshot = pcall(lib.callback.await, 'pockit:equipment:pouch', false, id)
      if press.cancelled or not ok or not snapshot or snapshot.slots < 1 then active = nil return end

      local key = id .. ':' .. snapshot.id
      local selected = selections[key]
      if not selected or selected > snapshot.slots then
        for slot = 1, snapshot.slots do
          if snapshot.items[slot] then selected = slot break end
        end
        selected = selected or 1
      end

      local open = false
      while not press.cancelled and not press.released and context.canActivate() do
        if not open and GetGameTimer() - press.started >= Equipment.holdMs then
          local slots = {}
          for slot = 1, snapshot.slots do slots[slot] = preview(snapshot.items[slot], Items) or { slot = slot } end
          SendNUIMessage({ action = 'pockitEquipment:wheel', data = {
            label = Equipment.byId[id].label, slots = slots, selected = selected,
          } })
          open = true
        end

        if open then
          DisableControlAction(0, 14, true)
          DisableControlAction(0, 15, true)
          DisableControlAction(0, 16, true)
          DisableControlAction(0, 17, true)
          local offset = IsDisabledControlJustPressed(0, 15) and -1 or
            (IsDisabledControlJustPressed(0, 14) and 1 or 0)
          if offset ~= 0 then
            selected = (selected + offset - 1) % snapshot.slots + 1
            SendNUIMessage({ action = 'pockitEquipment:select', data = selected })
          end
        end
        Wait(0)
      end

      if open then SendNUIMessage({ action = 'pockitEquipment:closeWheel' }) end
      active = nil
      if press.cancelled or not press.released or not context.canActivate() then return end

      selections[key] = selected
      if not open and press.released - press.started < Equipment.holdMs then
        local item = snapshot.items[selected]
        if item then context.usePouch({ slot = id, id = snapshot.id }, item) end
      end
    end)
  end

  local function useQuickSlot(slot, input)
    if not context.canActivate() or slot == 3 and assignedKey('akimbo') and hasAkimbo() then return end
    local inventory = context.inventory()
    local id = inventory and equippedId(inventory[slot])
    if id and Equipment.byId[id].kind == 'pouch' then
      beginPouch(id, input)
    elseif not id then
      context.useHand(slot)
    end
  end

  CreateThread(function()
    local observed, held = {}, {}
    while not stopped do
      for _, id in ipairs(keyActions) do
        local key = assignedKey(id)
        local down = key and IsRawKeyDown(keyCodes[key]) or false
        if observed[id] == key and down and not held[id] then
          local slot = quickSlots[id]
          if slot then useQuickSlot(slot, key) else useHand(id) end
        end
        observed[id], held[id] = key, down
      end
      if active and not active.released and not IsRawKeyDown(keyCodes[active.input]) then
        active.released = GetGameTimer()
      end
      Wait(0)
    end
  end)

  return {
    slots = Equipment.byId,
    ready = ready,
    set = set,
    bindHand = bindHand,
    drawAkimbo = drawAkimbo,
    refill = refill,
    openPouch = openPouch,
    showFigure = showFigure,
    refreshSlots = refreshSlots,
    cancel = function()
      stopped = true
      if active then active.cancelled = true end
    end,
  }
end
