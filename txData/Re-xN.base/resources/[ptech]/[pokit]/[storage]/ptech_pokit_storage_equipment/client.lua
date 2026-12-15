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
  return { slot = entry.slot, label = entry.metadata.label or entry.label or item?.label or entry.name, image = image, count = entry.count }
end

return function(context)
  local Items = require 'modules.items.client'
  local bindings, selections = {}, {}
  local active

  local function find(id)
    for _, entry in pairs(context.inventory() or {}) do
      if equippedId(entry) == id then return entry end
    end
  end

  local function showFigure(ped)
    SendNUIMessage({
      action = 'pockitEquipment:figure',
      data = IsPedMale(ped) and 'male' or 'female',
    })
  end

  local function refreshSlots()
    local visible = {}
    for _, id in ipairs({ 'rightHand', 'leftHand', 'magazineVertical1' }) do
      local slot = Equipment.byId[id]
      if slot and (slot.kind ~= 'magazine' or PockitMagazines) then
        visible[#visible + 1] = {
          id = id,
          label = slot.label,
          kind = slot.kind,
          key = bindings[id] and bindings[id]:getCurrentKey() or slot.key,
          item = preview(find(id), Items),
        }
      end
    end
    SendNUIMessage({ action = 'pockitEquipment:slots', data = visible })
  end

  lib.onCache('ped', showFigure)
  AddEventHandler('ox_inventory:updateInventory', refreshSlots)

  RegisterNUICallback('pockitEquipmentReady', function(_, cb)
    showFigure(PlayerPedId())
    refreshSlots()
    cb(true)
  end)

  RegisterNUICallback('pockitEquipmentSet', function(data, cb)
    if not context.canEdit() or type(data) ~= 'table' then return cb(false) end
    local ok = lib.callback.await('pockit:equipment:set', false, data.id, data.slot, data.remove == true)
    if not ok then lib.notify({ type = 'error', description = locale('pockit_equip_failed') }) end
    cb(ok == true)
  end)

  RegisterNUICallback('pockitEquipmentOpenPouch', function(data, cb)
    if not context.canEdit() or type(data) ~= 'table' then return cb(false) end
    local slot = Equipment.byId[data.id]
    local entry = slot and slot.kind == 'pouch' and find(data.id)
    cb(entry and context.openPouch(entry) or false)
  end)

  local function useHand(id)
    local entry = find(id)
    if entry then context.useHand(entry.slot) end
  end

  local function beginPouch(id)
    if active or not context.canActivate() or not find(id) then return end
    local press = { id = id, started = GetGameTimer() }
    active = press

    CreateThread(function()
      local ok, snapshot = pcall(lib.callback.await, 'pockit:equipment:pouch', false, id)
      if not ok or not snapshot or snapshot.slots < 1 then active = nil return end

      local key = id .. ':' .. snapshot.id
      local selected = selections[key]
      if not selected or selected > snapshot.slots then
        for slot = 1, snapshot.slots do
          if snapshot.items[slot] then selected = slot break end
        end
        selected = selected or 1
      end

      local open = false
      while not press.released and context.canActivate() do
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
      if not press.released or not context.canActivate() then return end

      selections[key] = selected
      if not open and press.released - press.started < Equipment.holdMs then
        local item = snapshot.items[selected]
        if item then context.usePouch({ slot = id, id = snapshot.id }, item) end
      end
    end)
  end

  local function registerBindings()
    for _, slot in ipairs(Equipment.slots) do
      local id = slot.id
      if slot.kind == 'pouch' then
        bindings[id] = lib.addKeybind({
          name = 'pockit_' .. id,
          description = slot.label .. 'のクイック使用・選択',
          defaultKey = slot.key,
          onPressed = function() beginPouch(id) end,
          onReleased = function()
            if active and active.id == id then active.released = GetGameTimer() end
          end,
        })
      end
    end
  end

  return {
    useHand = useHand,
    slots = Equipment.byId,
    registerBindings = registerBindings,
    setBinding = function(id, binding) bindings[id] = binding end,
  }
end
