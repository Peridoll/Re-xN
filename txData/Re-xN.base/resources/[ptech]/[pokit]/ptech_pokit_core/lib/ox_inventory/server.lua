if not lib then return end

-- Publish shop and stash registration before the framework bridge waits for the database.
local Inventory = require 'modules.inventory.server'
require 'modules.shops.server'
require 'modules.bridge.server'
require 'modules.crafting.server'
require 'modules.pefcl.server'

if GetConvar('inventory:versioncheck', 'true') == 'true' then
    lib.versionCheck('overextended/ox_inventory')
end

local TriggerEventHooks = require 'modules.hooks.server'
local db = require 'modules.mysql.server'
local Items = require 'modules.items.server'
local Utils = require 'modules.utils.server'

do
  local getLocks = require 'modules.locks'
  require('modules.inventory.window_catalog')(Items)

  lib.callback.register('pockitStorageWindow:grant', function(source, data)
    if not StorageWindowEnabled then return { ok = false } end
    if not IsPlayerAceAllowed(source, 'admin') then return { ok = false, denied = true } end

    local inv = Inventory(source)
    if Inventory.Lock or not inv or not inv.player or not inv.open or inv.inspecting or type(data) ~= 'table' then
      return { ok = false }
    end

    local item = Items(data.name)
    local count, slot = data.count == 0 and 1 or data.count, data.slot
    if not item or item.name ~= data.name or type(count) ~= 'number' or count < 1 or count % 1 ~= 0 or
        count > 9007199254740991 or type(slot) ~= 'number' or slot < 1 or slot > inv.slots or slot % 1 ~= 0 then
      return { ok = false }
    end
    if PockitMagazines and PockitMagazines.isLegacyClip(item.name) then return { ok = false } end

    local target = inv.items[slot]
    if target and (target.name ~= item.name or not target.stack) then return { ok = false } end
    local slots <close> = getLocks({ ('inventory-%s:slot-%s'):format(inv.id, slot) })
    if not slots then return { ok = false } end
    if not Inventory.CanCarryItem(inv, item, count) then return { ok = false, full = true } end

    local ok = Inventory.AddItem(inv, item, count, nil, slot)
    if ok and server.loglevel > 0 then
      lib.logger(inv.owner, 'admin', ('"%s" acquired %sx %s from the inventory Library'):format(inv.label, count, item.name))
    end
    return { ok = ok == true }
  end)

  lib.callback.register('pockitStorageWindow:remove', function(source, data)
    if not StorageWindowEnabled then return { ok = false } end
    if not IsPlayerAceAllowed(source, 'admin') then return { ok = false, denied = true } end

    local inv = Inventory(source)
    if Inventory.Lock or not inv or not inv.player or not inv.open or inv.inspecting or type(data) ~= 'table' then
      return { ok = false }
    end

    local slot, count = data.slot, data.count
    if type(slot) ~= 'number' or slot < 1 or slot > inv.slots or slot % 1 ~= 0 or
        type(count) ~= 'number' or count < 1 or count % 1 ~= 0 or type(data.metadata) ~= 'table' then
      return { ok = false }
    end

    local slots <close> = getLocks({ ('inventory-%s:slot-%s'):format(inv.id, slot) })
    if not slots then return { ok = false } end

    local entry = inv.items[slot]
    if not entry or entry.name ~= data.name or entry.count ~= data.stackCount or count > entry.count or
        not table.matches(entry.metadata, data.metadata) then return { ok = false } end

    if inv.weapon == slot or inv.containerSlot == slot or (inv.usingItem and inv.usingItem.slot == slot) or
        (Inventory.IsEquipped and Inventory.IsEquipped(inv, entry)) then
      return { ok = false, inUse = true }
    end

    local ok = Inventory.RemoveItem(inv, entry.name, count, entry.metadata, slot)
    if ok and server.loglevel > 0 then
      lib.logger(inv.owner, 'admin', ('"%s" deleted %sx %s through the inventory admin tools'):format(inv.label, count, entry.name))
    end
    return { ok = ok == true }
  end)

  local regenSessions = {}
  local regenTargets = { hunger = 100, thirst = 100, stress = 0 }

  local function recoveryState(source)
    local ped = GetPlayerPed(source)
    if ped == 0 or GetEntityHealth(ped) <= 0 then return end
    local state = Player(source).state
    local deathState = state['qbx_medical:deathState']
    if not deathState or deathState == 1 then return state end
  end

  local function stopRegen(source)
    if not regenSessions[source] then return end
    regenSessions[source] = nil
    TriggerClientEvent('pockitStorageWindow:regen', source, false)
  end

  AddEventHandler('QBCore:Server:OnPlayerUnload', stopRegen)
  AddEventHandler('playerDropped', function() regenSessions[source] = nil end)

  local function startRegen(source, inventory)
    if regenSessions[source] then return end
    local session = {}
    regenSessions[source] = session
    TriggerClientEvent('pockitStorageWindow:regen', source, true)

    CreateThread(function()
      while regenSessions[source] == session do
        if not StorageWindowEnabled or Inventory(source) ~= inventory or not IsPlayerAceAllowed(source, 'admin') then
          stopRegen(source)
          break
        end

        local state = recoveryState(source)
        if state and GetResourceState('qbx_core') == 'started' then
          for need, target in pairs(regenTargets) do
            if regenSessions[source] ~= session then break end
            local value = state[need]
            if type(value) == 'number' and value ~= target then
              local step = math.max(-10, math.min(10, target - value))
              exports.qbx_core:SetMetadata(source, need, value + step)
            end
          end
        end
        Wait(3000)
      end
    end)
  end

  lib.callback.register('pockitStorageWindow:recover', function(source, data)
    if not StorageWindowEnabled then return { ok = false } end
    if not IsPlayerAceAllowed(source, 'admin') then return { ok = false, denied = true } end
    if type(data) ~= 'table' or (data.action ~= 'heal' and (data.action ~= 'regen' or type(data.enabled) ~= 'boolean')) then
      return { ok = false }
    end

    local inv = Inventory(source)
    if Inventory.Lock or not inv or not inv.player or not inv.open or inv.inspecting then return { ok = false } end
    if data.action == 'regen' and not data.enabled then
      stopRegen(source)
      return { ok = true }
    end

    if not recoveryState(source) then return { ok = false } end

    if data.action == 'heal' then
      if GetResourceState('qbx_medical') ~= 'started' then return { ok = false, medicalUnavailable = true } end
      local ok = pcall(function() exports.qbx_medical:Heal(source) end)
      return { ok = ok, medicalUnavailable = not ok }
    end

    startRegen(source, inv)
    return { ok = true }
  end)
end

if PockitMagazines then
    require('pockit.magazines.server')(Inventory, Items, require 'modules.locks')
end

do
  require('modules.inventory.grid_settings')(Items)

  local persistentStorage = { stash = true, container = true, trunk = true, glovebox = true }
  local function layoutInventory(source, data)
    if not StorageGrid or type(data) ~= 'table' then return end
    local player = Inventory(source)
    if not player or not player.player then return end
    if data.type == 'player' then
      if type(player.owner) ~= 'string' or player.owner == '' then return end
      return player, 'pokit:grid:player:v1:' .. player.owner, player.owner
    end
    if not persistentStorage[data.type] or player.inspecting or player.open ~= data.id then return end
    local inv = Inventory(player.open)
    if not inv or inv.type ~= data.type or not inv.openedBy[source] then return end
    local owner = json.encode({ inv.type, inv.dbId or inv.id, inv.owner or false })
    return inv, 'pokit:grid:storage:v1:' .. owner, owner
  end

  local function readLayout(key)
    local raw = GetResourceKvpString(key)
    local ok, positions = pcall(json.decode, raw or '[]')
    if not ok or type(positions) ~= 'table' then return { revision = 0, positions = {} } end
    return positions.positions and positions or { revision = 0, positions = positions }
  end

  lib.callback.register('pockit:grid:loadPlayerLayout', function(source, data)
    local _, key, owner = layoutInventory(source, data)
    if not key then return false end
    local saved = readLayout(key)
    saved.owner = owner
    return saved
  end)

  lib.callback.register('pockit:grid:savePlayerLayout', function(source, snapshot)
    local gridConfig = StorageGridConfig
    local inv, key, owner = layoutInventory(source, snapshot)
    if not gridConfig or not key or snapshot.owner ~= owner or type(snapshot.positions) ~= 'table' then return false end
    local before = readLayout(key)
    if snapshot.revision ~= before.revision then return { stale = true, layout = before } end

    local function gridCoordinate(value, max)
      return type(value) == 'number' and value >= 1 and value <= max and value % 1 == 0
    end

    local seen, saved = {}, {}
    local equipment = StorageEquipmentRules
    local function isReserved(entry)
      return equipment and inv.player and equipment.reserves(equipment.assignment(inv.owner, entry))
    end
    local maxColumns = math.max(gridConfig.columns, gridConfig.defaults.width)
    local maxRows = inv.slots * gridConfig.defaults.height
    for index, position in ipairs(snapshot.positions) do
      if index > inv.slots or type(position) ~= 'table' or not gridCoordinate(position.slot, inv.slots)
          or not gridCoordinate(position.x, maxColumns) or not gridCoordinate(position.y, maxRows) then return false end
      local slot = position.slot
      local item = inv.items[slot]
      if not item or seen[slot] or position.name ~= item.name or isReserved(item) then return false end
      seen[slot] = true
      local order = position.order or index
      if not gridCoordinate(order, 9007199254740990) then return false end
      saved[index] = { slot = slot, name = item.name, x = position.x, y = position.y,
        order = order, overlap = position.overlap == true }
    end

    -- An optimistic or stale UI layout must not replace the last confirmed layout.
    for slot, entry in pairs(inv.items) do
      if not Inventory.WalletSlots[slot] and not seen[slot] and not isReserved(entry) then return false end
    end

    if json.encode(before.positions) == json.encode(saved) then return { revision = before.revision } end
    local revision = before.revision + 1
    local layout = { revision = revision, positions = saved,
      settingsVersion = GlobalState['pockit:grid:itemSettings']?.revision or 0 }
    SetResourceKvp(key, json.encode(layout))
    if inv.type ~= 'player' then
      for viewer in pairs(inv.openedBy) do
        if viewer ~= source then TriggerClientEvent('pockit:grid:layoutSaved', viewer, inv.type, inv.id, owner, layout) end
      end
    end
    return { revision = revision }
  end)
end

---@param player table
---@param data table?
--- player requires source, identifier, and name
--- optionally, it should contain jobs/groups, sex, and dateofbirth
function server.setPlayerInventory(player, data)
    while not shared.ready do Wait(0) end

    if not data then
        data = db.loadPlayer(player.identifier)
    end

    local inventory = {}
    local totalWeight, migrated = 0, false

    if type(data) == 'table' then
        local ostime = os.time()

        for _, v in pairs(data) do
            if type(v) == 'number' or not v.count or not v.slot then
                if server.convertInventory then
                    inventory, totalWeight = server.convertInventory(player.source, data)
                    break
                else
                    return error(('Inventory for player.%s (%s) contains invalid data. Ensure you have converted inventories to the correct format.')
                    :format(player.source, GetPlayerName(player.source)))
                end
            else
                if Items.ConvertLegacyMagazine(v) then migrated = true end
                local item = Items(v.name)

                if item then
                    local metadata, converted = Items.CheckMetadata(v.metadata or {}, item, v.name, ostime)
                    v.metadata = metadata
                    migrated = migrated or converted
                    local weight = Inventory.SlotWeight(item, v)
                    totalWeight = totalWeight + weight

                    inventory[v.slot] = { name = item.name, label = item.label, weight = weight, slot = v.slot, count = v
                    .count, description = item.description, metadata = v.metadata, stack = item.stack, close = item
                    .close }
                end
            end
        end
    end

    player.source = tonumber(player.source)
    local inv = Inventory.Create(player.source, player.name, 'player', shared.playerslots, totalWeight,
        shared.playerweight, player.identifier, inventory)

    if inv then
        if migrated then inv.changed = true end
        inv.player = server.setPlayerData(player)
        Inventory.RestoreWalletItems(inv)

        repeat
            inv.player.ped = GetPlayerPed(player.source)

            if inv.player.ped == 0 then
                Wait(0)
            end
        until inv.player.ped ~= 0

        if server.syncInventory then server.syncInventory(inv) end
        TriggerClientEvent('ox_inventory:setPlayerInventory', player.source, Inventory.Drops, inventory, inv.weight,
            inv.player)
    end
end

exports('setPlayerInventory', server.setPlayerInventory)
AddEventHandler('ox_inventory:setPlayerInventory', server.setPlayerInventory)

local registeredDumpsters = {}

---@param coords vector3
---@return number?
local function getDumpsterFromCoords(coords)
    local found

    for i = 1, #registeredDumpsters do
        local distance = #(coords - registeredDumpsters[i])

        if distance < 0.1 then
            found = i
            break
        end
    end

    return found
end

---@param playerPed number
---@param stash OxInventory
---@return vector3?
local function getClosestStashCoords(playerPed, stash, maxDistance, playerCoords)
    playerCoords = playerCoords or GetEntityCoords(playerPed)
    local distance = stash.distance or 10
    if maxDistance then distance = math.min(distance, maxDistance) end
    local coordinates = stash.coords

    if not coordinates then return end

    if type(coordinates) == 'table' then
        for i = 1, #coordinates do
            local coords = coordinates[i] --[[@as vector3]]

            if #(coords - playerCoords) < distance then
                return coords
            end
        end

        return
    end

    return #(coordinates - playerCoords) < distance and coordinates or nil
end

---@param source number
---@param invType string
---@param data? string | number | table | vector3
---@param ignoreSecurityChecks boolean?
---@return table | false | nil, table | false | nil, string?
local function openInventory(source, invType, data, ignoreSecurityChecks, switching)
    if Inventory.Lock then return false end

    local left = Inventory(source)
    local right, closestCoords, containerSlot

    if not left then return end

    local ammoPouchSlot
    if StorageWindowEnabled and invType == 'container' and type(data) == 'number' then
        local rules = StorageEquipmentRules
        local entry = left.items[data]
        if entry and (entry.name == 'pokit_magazine_pouch' or rules and rules.isAmmoPouchItem(entry)) then
            if not switching or not rules or Inventory.IsEquipped(left, entry) ~= 'ammoPouch' or
                not rules.hasEquippedFirearm(left.items, left.owner) then return false end
            ammoPouchSlot = data
        end
    end

    if switching then
        if left.open ~= switching.from then return false end
    else
        left:closeInventory(true)
        Inventory.CloseAll(left, source)
    end

    if invType == 'player' and data == source then
        data = nil
    end

    local playerPed = left.player.ped

    if data then
        local isDataTable = type(data) == 'table'

        if invType == 'stash' then
            right = Inventory(data, left, ignoreSecurityChecks)
            if right == false then return false end
        elseif isDataTable then
            if data.netid then
                local entity = NetworkGetEntityFromNetworkId(data.netid)

                if not entity then return end

                if not ignoreSecurityChecks then
                    if #(GetEntityCoords(playerPed) - GetEntityCoords(entity)) > 16 then return end
                end

                if invType == 'glovebox' then
                    if not ignoreSecurityChecks and GetVehiclePedIsIn(playerPed, false) ~= entity then
                        return
                    end
                end

                if invType == 'trunk' then
                    local lockStatus = ignoreSecurityChecks and 0 or GetVehicleDoorLockStatus(entity)

                    -- 0: no lock; 1: unlocked; 8: boot unlocked
                    if lockStatus > 1 and lockStatus ~= 8 then
                        return false, false, 'vehicle_locked'
                    end
                end

                local plate = (invType == 'glovebox' or invType == 'trunk') and GetVehicleNumberPlateText(entity)

                if plate then
                    if server.trimplate then plate = string.strtrim(plate) end

                    data.id = (invType == 'glovebox' and 'glove' or 'trunk') .. plate
                end

                data.type = invType
                right = Inventory(data)

                if right and data.netid ~= right.netid then
                    local invEntity = NetworkGetEntityFromNetworkId(right.netid)

                    if not (invEntity > 0 and DoesEntityExist(invEntity)) or (plate and not string.match(GetVehicleNumberPlateText(invEntity) or '', plate)) then
                        Inventory.Remove(right)
                        right = Inventory(data)
                    end
                end
            elseif invType == 'drop' then
                right = Inventory(data.id)
            else
                return
            end
        elseif invType == 'policeevidence' then
            if ignoreSecurityChecks or server.hasGroup(left, shared.police) then
                right = Inventory(('evidence-%s'):format(data))
            end
        elseif invType == 'dumpster' then
            if shared.networkdumpsters then
                local dumpsterId = getDumpsterFromCoords(data --[[@as vector3]])
                right = dumpsterId and Inventory(('dumpster-%s'):format(dumpsterId))

                if not right then
                    dumpsterId = #registeredDumpsters + 1
                    right = Inventory.Create(('dumpster-%s'):format(dumpsterId), locale('dumpster'), invType, 15, 0,
                        100000, false)
                    registeredDumpsters[dumpsterId] = data
                end
            else
                ---@cast data string
                right = Inventory(data)

                if not right then
                    local netid = tonumber(data:sub(9))

                    if netid and NetworkGetEntityFromNetworkId(netid) > 0 then
                        right = Inventory.Create(data, locale('dumpster'), invType, 15, 0, 100000, false)
                    end
                end
            end
        elseif invType == 'container' then
            local entry = left.items[data]
            local metadata = entry and entry.metadata
            if metadata and type(metadata.container) == 'string' and type(metadata.size) == 'table' then
                right = Inventory.GetContainerFromSlot(left, data)
            end
            containerSlot = right and right.type == 'container' and data or nil
            if not switching then left.containerSlot = containerSlot end
        elseif invType ~= 'glovebox' and invType ~= 'trunk' then
            right = Inventory(data)
        end

        if not right then return end

        -- Security check to make sure the requested inventory type is the same as the found inventory
        -- Only case where a missmatch is tolerated is for temporary stashes
        if right.type ~= invType and not (right.type == 'temp' and invType == 'stash') then
            Utils.LogExploit(source, 'openInventory', 'Attempted to open inventory with invalid inventory type.', true)
            return
        end

        if not ignoreSecurityChecks then
            local playerState = Player(source).state

            if right.groups and not server.hasGroup(left, right.groups) then return end
            if right.instance and playerState.instance ~= right.instance then return end
            if StorageWindowEnabled and right.type == 'drop' then
                local drop = Inventory.Drops[right.id]
                if not drop or drop.instance ~= playerState.instance then return end
            end
        end

        local hookPayload = {
            source = source,
            inventoryId = right.id,
            inventoryType = right.type,
        }

        if invType == 'container' then hookPayload.slot = containerSlot end

        if isDataTable and data.netid then hookPayload.netId = data.netid end

        if left == right or (switching and switching.to ~= true and right.id ~= switching.to) then return end

        if right.player then
            if right.open then return end

            right.coords = not ignoreSecurityChecks and GetEntityCoords(right.player.ped) or nil
        end

        if not ignoreSecurityChecks and right.coords then
            local maxDistance = StorageWindowEnabled and (invType == 'stash' or invType == 'drop') and shared.windowDistance
            closestCoords = getClosestStashCoords(playerPed, right, maxDistance)

            if not closestCoords then return end
        end

        local hooks <close> = TriggerEventHooks('openInventory', hookPayload)

        if not hooks.success then return end
    end

    if switching then
        -- Keep the current inventory open until the destination passes the same checks.
        if not StorageWindowEnabled or left.open ~= switching.from or
            (switching.to ~= true and (right and right.id or false) ~= switching.to) then return false end
        left:closeInventory(true)
        Inventory.CloseAll(left, source)
        left.containerSlot = containerSlot
    end

    if not switching then
        local restoredWallet, pending = Inventory.RestoreWalletItems(left)
        if restoredWallet then
            left:syncSlotsWithClients(restoredWallet, true)
            if server.syncInventory then server.syncInventory(left) end
        end
        if pending and not left.legacyWalletNotice then
            TriggerClientEvent('ox_lib:notify', left.id, {
                description = '旧財布のお金を保管中です。所持品に空きを作って、インベントリを開き直してください。',
            })
        end
        left.legacyWalletNotice = pending
    end

    left:openInventory(right)

    return {
        id = left.id,
        label = left.label,
        type = left.type,
        slots = left.slots,
        weight = left.weight,
        maxWeight = left.maxWeight
    }, right and {
        id = right.id,
        label = right.player and '' or right.label,
        type = right.player and 'otherplayer' or right.type,
        slots = right.slots,
        weight = right.weight,
        maxWeight = right.maxWeight,
        items = right.items,
        coords = closestCoords or right.coords,
        distance = right.distance,
        instance = right.instance,
        ammoPouchSlot = ammoPouchSlot
    }
end

---@param source number
---@param invType string
---@param data string|number|table
lib.callback.register('ox_inventory:openInventory', function(source, invType, data)
    if invType == 'player' and source ~= data then
        local serverId = type(data) == 'table' and data.id or data

        if source == serverId or type(serverId) ~= 'number' then return end

        local left = Inventory(source)
        if not left then return end

        local isPolice = server.hasGroup(left, shared.police)
        local isTargetStealable = Player(serverId).state.canSteal

        if not isPolice and not isTargetStealable then return end
    end

    return openInventory(source, invType, data)
end)

local windowTypes = {
    stash = true, container = true, drop = true, trunk = true,
    glovebox = true, dumpster = true, policeevidence = true,
}

require('modules.inventory.group_move')(Inventory, Items, TriggerEventHooks, getClosestStashCoords)

lib.callback.register('pockitStorageWindow:select', function(source, request)
    if not StorageWindowEnabled or type(request) ~= 'table' then return false end
    local fromType, toType = type(request.from), type(request.to)
    if fromType ~= 'string' and fromType ~= 'number' then return false end
    if request.to == false then
        if request.inv ~= nil or request.data ~= nil then return false end
    elseif request.to == true then
        if (request.inv ~= 'trunk' and request.inv ~= 'glovebox') or
            type(request.data) ~= 'table' or type(request.data.netid) ~= 'number' then return false end
    elseif (toType ~= 'string' and toType ~= 'number') or not windowTypes[request.inv] or request.data == nil then
        return false
    end

    return openInventory(source, request.inv, request.data, false, request)
end)

do
  lib.callback.register('pockitStorageWindow:nearby', function(source)
    if not StorageWindowEnabled then return false end
    local player = Inventory(source)
    if not player or not player.player or not player.open or player.inspecting then return false end
    local ped = GetPlayerPed(source)
    if ped == 0 then return false end
    local coords = GetEntityCoords(ped)
    return Inventory.GetNearbyWindowStashes(player, function(stash)
      return getClosestStashCoords(ped, stash, shared.windowDistance, coords)
    end, Player(source).state.instance)
  end)

  lib.callback.register('pockitStorageWindow:moveAll', function(source, windowId, direction)
    if not StorageWindowEnabled or (direction ~= 'toLeft' and direction ~= 'toRight') then return false end
    local player = Inventory(source)
    if not player or not player.player or not player.open or player.inspecting then return false end
    local opened = player.open
    if windowId ~= opened then return false end
    local right = opened ~= player.id and Inventory(opened)
    if opened ~= player.id and (not right or not windowTypes[right.type == 'temp' and 'stash' or right.type]) then return false end
    if direction == 'toLeft' and not right then return false end

    local ped = GetPlayerPed(source)
    if ped == 0 then return false end
    local origin = GetEntityCoords(ped)
    local instance = Player(source).state.instance
    local function canAccess()
      if not StorageWindowEnabled or Inventory(source) ~= player or player.open ~= opened or player.inspecting or
          GetPlayerPed(source) ~= ped or Player(source).state.instance ~= instance then return false end
      if not right then
        return GetVehiclePedIsIn(ped, false) == 0 and #(GetEntityCoords(ped) - origin) < shared.windowDistance
      end
      if Inventory(opened) ~= right or not right.openedBy[source] or
          (right.groups and not server.hasGroup(player, right.groups)) or
          (right.instance and right.instance ~= instance) or
          (right.coords and not getClosestStashCoords(ped, right, shared.windowDistance)) then return false end

      if right.type == 'drop' then
        local drop = Inventory.Drops[opened]
        return drop and drop.instance == instance and #(GetEntityCoords(ped) - drop.coords) < shared.windowDistance
      elseif right.type == 'trunk' or right.type == 'glovebox' then
        local vehicle = right.netid and NetworkGetEntityFromNetworkId(right.netid)
        if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end
        if right.type == 'glovebox' then return GetVehiclePedIsIn(ped, false) == vehicle end
        local lock = GetVehicleDoorLockStatus(vehicle)
        return (lock <= 1 or lock == 8) and #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) < 5
      elseif right.type == 'container' then
        local container = player.containerSlot and player.items[player.containerSlot]
        return container and container.metadata.container == opened
      end
      return true
    end

    if not canAccess() then return false end
    local from = direction == 'toLeft' and right or player
    local target = direction == 'toLeft' and player or right
    return Inventory.MoveWindowItems(player, from, target, canAccess)
  end)
end

---@param netId number
---@deprecated GetVehicleType was made available on the client
lib.callback.register('ox_inventory:isVehicleATrailer', function(source, netId)
    local entity = NetworkGetEntityFromNetworkId(netId)
    local retval = GetVehicleType(entity)
    return retval == 'trailer'
end)

---@param playerId number
---@param invType string
---@param data string|number|table
function server.forceOpenInventory(playerId, invType, data)
    local left, right = openInventory(playerId, invType, data, true)

    if left and right then
        TriggerClientEvent('ox_inventory:forceOpenInventory', playerId, left, right)
        return right.id
    end
end

exports('forceOpenInventory', server.forceOpenInventory)

local Licenses = lib.load('data.licenses')

lib.callback.register('ox_inventory:buyLicense', function(source, id)
    local license = Licenses[id]
    if not license then return end

    local inventory = Inventory(source)
    if not inventory then return end

    return server.buyLicense(inventory, license)
end)

lib.callback.register('ox_inventory:getItemCount', function(source, item, metadata, target)
    local inventory = target and Inventory(target) or Inventory(source)
    return (inventory and Inventory.GetItemCount(inventory, item, metadata, true))
end)

lib.callback.register('ox_inventory:getInventory', function(source, id)
    local inventory = Inventory(id or source)
    return inventory and {
        id = inventory.id,
        label = inventory.label,
        type = inventory.type,
        slots = inventory.slots,
        weight = inventory.weight,
        maxWeight = inventory.maxWeight,
        owned = inventory.owner and true or false,
        items = inventory.items
    }
end)

RegisterNetEvent('ox_inventory:usedItemInternal', function(slot)
    local inventory = Inventory(source)

    if not inventory then return end

    local item = inventory.usingItem

    if not item or item.slot ~= slot then
        Utils.LogExploit(inventory.id, 'usedItemInternal', 'Triggered internal event.', true)
        return
    end

    TriggerEvent('ox_inventory:usedItem', inventory.id, item.name, item.slot, next(item.metadata) and item.metadata)

    inventory.usingItem = nil
end)

local GetLocks = require 'modules.locks'

---@param source number
---@param itemName string
---@param slot number?
---@param metadata { [string]: any }?
---@return table | boolean | nil
lib.callback.register('ox_inventory:useItem', function(source, itemName, slot, metadata, noAnim, pouch)
    local playerInventory = Inventory(source)
    if not playerInventory or not playerInventory.player or playerInventory.pockitUsingPouch then return end
    local inventory, bag = playerInventory, nil
    if pouch ~= nil then
        if type(pouch) ~= 'table' or type(pouch.slot) ~= 'string' or type(slot) ~= 'number' or
            not Inventory.GetEquippedPouch then return end
        inventory, bag = Inventory.GetEquippedPouch(playerInventory, pouch.slot)
        if not inventory or pouch.id ~= inventory.id or Inventory(source) ~= playerInventory then return end
    end

    if inventory then
        local item = Items(itemName)
        local data = item and
        (slot and inventory.items[slot] or Inventory.GetSlotWithItem(inventory, item.name, metadata, true))

        if not data then return end
        if bag and (not item.consume or item.weapon or item.ammo or item.component or item.tint or
            data.metadata.container or (playerInventory.weapon and not item.allowArmed)) then
            return false
        end

        slot = data.slot
        local durability = data.metadata.durability --[[@as number|boolean|nil]]
        local consume = item.consume
        local label = data.metadata.label or item.label

        if durability and consume then
            if durability > 100 then
                local ostime = os.time()

                if ostime > durability then
                    Items.UpdateDurability(inventory, data, item, 0)
                    return TriggerClientEvent('ox_lib:notify', source,
                        { type = 'error', description = locale('no_durability', label) })
                elseif consume ~= 0 and consume < 1 then
                    local degrade = (data.metadata.degrade or item.degrade) * 60
                    local percentage = ((durability - ostime) * 100) / degrade

                    if percentage < consume * 100 then
                        return TriggerClientEvent('ox_lib:notify', source,
                            { type = 'error', description = locale('not_enough_durability', label) })
                    end
                end
            elseif durability <= 0 then
                return TriggerClientEvent('ox_lib:notify', source,
                    { type = 'error', description = locale('no_durability', label) })
            elseif consume ~= 0 and consume < 1 and durability < consume * 100 then
                return TriggerClientEvent('ox_lib:notify', source,
                    { type = 'error', description = locale('not_enough_durability', label) })
            end

            if data.count > 1 and consume < 1 and consume > 0 and not Inventory.GetEmptySlot(inventory) then
                return TriggerClientEvent('ox_lib:notify', source,
                    { type = 'error', description = locale('cannot_use', label) })
            end
        end

        if item and data and data.count > 0 and data.name == item.name then
            if item.weapon and StorageEquipmentRules and
                not StorageEquipmentRules.isHandSlot(Inventory.IsEquipped(inventory, data)) then
                return false
            end
            local locks = {
                ('inventory-%s:slot-%s'):format(inventory.id, slot),
            }
            if bag then
                if playerInventory.items[bag.slot] ~= bag or Inventory.IsEquipped(playerInventory, bag) ~= pouch.slot then return end
                locks[#locks + 1] = ('inventory-%s:slot-%s'):format(playerInventory.id, bag.slot)
            end
            local activeSlots <close> = GetLocks(locks)

    		if not activeSlots then return end
            local pouchUse <close> = bag and setmetatable({}, {
                __close = function() playerInventory.pockitUsingPouch = nil end,
            })
            if pouchUse then playerInventory.pockitUsingPouch = true end

            local slotEntry = data
            data = { name = data.name, label = label, count = data.count, slot = slot, metadata = data.metadata, weight =
            data.weight }

            if item.ammo then
                if inventory.weapon then
                    local weapon = inventory.items[inventory.weapon]

                    if PockitMagazines and weapon and weapon.metadata.pockitMagazine then return false end
                    if weapon and weapon?.metadata.durability > 0 then
                        consume = nil
                    end
                else
                    return false
                end
            elseif item.component or item.tint then
                consume = 1
                data.component = true
            elseif consume then
                if data.count >= consume then
                    local result = item.cb and item.cb('usingItem', item, inventory, slot)

                    if result == false then return end

                    if result ~= nil then
                        data.server = result
                    end
                else
                    return TriggerClientEvent('ox_lib:notify', source,
                        { type = 'error', description = locale('item_not_enough', item.name) })
                end
            elseif not item.weapon and server.UseItem then
                inventory.usingItem = data
                -- This is used to call an external useItem function, i.e. ESX.UseItem
                -- If an error is being thrown on item use there is no internal solution. We previously kept a list
                -- of usable items which led to issues when restarting resources (for obvious reasons), but config
                -- developers complained the inventory broke their items. Safely invoking registered item callbacks
                -- should resolve issues, i.e. https://github.com/esx-framework/esx-legacy/commit/9fc382bbe0f5b96ff102dace73c424a53458c96e
                return pcall(server.UseItem, source, data.name, data)
            end

            data.consume = consume

            local hooks <close> = TriggerEventHooks('usingItem', {
                source = source,
                inventoryId = inventory and inventory.id,
                item = inventory.items[slot],
                consume = consume
            })

            if not hooks.success then return false end

            ---@type boolean
            local success = lib.callback.await('ox_inventory:usingItem', source, data, noAnim)

            if item.weapon then
                inventory.weapon = success and slot or nil
            end

            if not success then hooks.success = false return end

            if bag and (Inventory(source) ~= playerInventory or playerInventory.items[bag.slot] ~= bag or
                Inventory.IsEquipped(playerInventory, bag) ~= pouch.slot or Inventory(inventory.id) ~= inventory or
                inventory.items[slot] ~= slotEntry) then
                hooks.success = false
                return
            end
            playerInventory.usingItem = data

            if consume and consume ~= 0 and not data.component then
                data = inventory.items[data.slot]

                if not data then hooks.success = false return end

                durability = consume ~= 0 and consume < 1 and data.metadata.durability --[[@as number | false]]

                if durability then
                    if durability > 100 then
                        local degrade = (data.metadata.degrade or item.degrade) * 60
                        durability -= degrade * consume
                    else
                        durability -= consume * 100
                    end

                    if data.count > 1 then
                        local emptySlot = Inventory.GetEmptySlot(inventory)

                        if emptySlot then
                            local ok, newItem = Inventory.SetSlot(inventory, item, 1, table.deepclone(data.metadata),
                                emptySlot)

                            if ok and newItem then
                                Items.UpdateDurability(inventory, newItem --[[@as SlotWithItem]], item, durability)
                            end
                        end

                        durability = 0
                    else
                        Items.UpdateDurability(inventory, data, item, durability)
                    end

                    if durability <= 0 then
                        durability = false
                    end
                end

                if not durability then
                    Inventory.RemoveItem(inventory.id, data.name, consume < 1 and 1 or consume, nil, data.slot)
                else
                    inventory.changed = true

                    if server.syncInventory then server.syncInventory(inventory) end
                end

                if item?.cb then
                    item.cb('usedItem', item, inventory, data.slot)
                end

                if bag then
                    Inventory.ContainerWeight(bag, inventory.weight, playerInventory)
                    playerInventory.changed = true
                    if server.syncInventory then server.syncInventory(playerInventory) end
                    playerInventory:syncSlotsWithClients({ { item = bag, inventory = playerInventory.id } }, true)
                end
            end

            return true
        end
    end
end)

local function conversionScript()
    shared.ready = false

    local file = 'setup/convert.lua'
    local import = LoadResourceFile(shared.resource, file)
    local func = load(import, ('@@%s/%s'):format(shared.resource, file)) --[[@as function]]

    conversionScript = func()
end

RegisterCommand('convertinventory', function(source, args)
    if source ~= 0 then return warn('This command can only be executed with the server console.') end
    if type(conversionScript) == 'function' then conversionScript() end
    local arg = args[1]

    local convert = arg and conversionScript[arg]

    if not convert then
        return warn('Invalid conversion argument. Valid options: esx, esxproperty')
    end

    CreateThread(convert)
end, true)


lib.addCommand({ 'additem', 'giveitem' }, {
    help = 'Gives an item to a player with the given id',
    params = {
        { name = 'target', type = 'playerId',                              help = 'The player to receive the item' },
        { name = 'item',   type = 'string',                                help = 'The name of the item' },
        { name = 'count',  type = 'number',                                help = 'The amount of the item to give', optional = true },
        { name = 'type',   help = 'Sets the "type" metadata to the value', optional = true },
    },
    restricted = 'group.admin',
}, function(source, args)
    local item = Items(args.item)

    if item then
        local inventory = Inventory(args.target) --[[@as OxInventory]]
        local count = args.count and math.max(args.count, 1) or 1

        local success, response = Inventory.AddItem(inventory, item.name, count,
            args.type and { type = tonumber(args.type) or args.type })

        if not success then
            return Citizen.Trace(('Failed to give %sx %s to player %s (%s)'):format(count, item.name, args.target,
                response))
        end

        source = Inventory(source) or { label = 'console', owner = 'console' }

        if server.loglevel > 0 then
            lib.logger(source.owner, 'admin',
                ('"%s" gave %sx %s to "%s"'):format(source.label, count, item.name, inventory.label))
        end
    end
end)

lib.addCommand('removeitem', {
    help = 'Removes an item to a player with the given id',
    params = {
        { name = 'target', type = 'playerId',                                          help = 'The player to remove the item from' },
        { name = 'item',   type = 'string',                                            help = 'The name of the item' },
        { name = 'count',  type = 'number',                                            help = 'The amount of the item to take',    optional = true },
        { name = 'type',   help = 'Only remove items with a matching metadata "type"', optional = true },
    },
    restricted = 'group.admin',
}, function(source, args)
    local item = Items(args.item)

    if item then
        local inventory = Inventory(args.target) --[[@as OxInventory]]
        local count = args.count and math.max(args.count, 1) or 1

        local success, response = Inventory.RemoveItem(inventory, item.name, count,
            args.type and { type = tonumber(args.type) or args.type }, nil, true)

        if not success then
            return Citizen.Trace(('Failed to remove %sx %s from player %s (%s)'):format(count, item.name, args.target,
                response))
        end

        source = Inventory(source) or { label = 'console', owner = 'console' }

        if server.loglevel > 0 then
            lib.logger(source.owner, 'admin',
                ('"%s" removed %sx %s from "%s"'):format(source.label, count, item.name, inventory.label))
        end
    end
end)

lib.addCommand('setitem', {
    help = 'Sets the item count for a player, removing or adding as needed',
    params = {
        { name = 'target', type = 'playerId',                                     help = 'The player to set the items for' },
        { name = 'item',   type = 'string',                                       help = 'The name of the item' },
        { name = 'count',  type = 'number',                                       help = 'The amount of items to set',     optional = true },
        { name = 'type',   help = 'Add or remove items with the metadata "type"', optional = true },
    },
    restricted = 'group.admin',
}, function(source, args)
    local item = Items(args.item)

    if item then
        local inventory = Inventory(args.target) --[[@as OxInventory]]
        local count = args.count and math.max(args.count, 0) or 0

        local success, response = Inventory.SetItem(inventory, item.name, count or 0,
            args.type and { type = tonumber(args.type) or args.type })

        if not success then
            return Citizen.Trace(('Failed to set %s count to %sx for player %s (%s)'):format(item.name, count,
                args.target, response))
        end

        source = Inventory(source) or { label = 'console', owner = 'console' }

        if server.loglevel > 0 then
            lib.logger(source.owner, 'admin',
                ('"%s" set "%s" %s count to %sx'):format(source.label, inventory.label, item.name, count))
        end
    end
end)

lib.addCommand('clearevidence', {
    help = 'Clears a police evidence locker with the given id',
    params = {
        { name = 'locker', type = 'number', help = 'The locker id to clear' },
    },
}, function(source, args)
    if not server.isPlayerBoss then return end

    local inventory = Inventory(source)
    if not inventory then return end

    local group, grade = server.hasGroup(inventory, shared.police)
    local hasPermission = group and server.isPlayerBoss(source, group, grade)

    if hasPermission then
        MySQL.query('DELETE FROM ox_inventory WHERE name = ?', { ('evidence-%s'):format(args.locker) })
    end
end)

lib.addCommand('takeinv', {
    help = 'Confiscates the target inventory, to restore with /restoreinv',
    params = {
        { name = 'target', type = 'playerId', help = 'The player to confiscate items from' },
    },
    restricted = 'group.admin',
}, function(source, args)
    Inventory.Confiscate(args.target)
end)

lib.addCommand({ 'restoreinv', 'returninv' }, {
    help = 'Restores a previously confiscated inventory for the target',
    params = {
        { name = 'target', type = 'playerId', help = 'The player to restore items to' },
    },
    restricted = 'group.admin',
}, function(source, args)
    Inventory.Return(args.target)
end)

lib.addCommand('clearinv', {
    help = 'Wipes all items from the target inventory',
    params = {
        { name = 'invId', help = 'The inventory to wipe items from' },
    },
    restricted = 'group.admin',
}, function(source, args)
    Inventory.Clear(tonumber(args.invId) or args.invId == 'me' and source or args.invId)
end)

lib.addCommand('saveinv', {
    help = 'Save all pending inventory changes to the database',
    params = {
        { name = 'lock', help = 'Lock inventory access, until restart or saved without a lock', optional = true },
    },
    restricted = 'group.admin',
}, function(source, args)
    Inventory.SaveInventories(args.lock == 'true', false)
end)

lib.addCommand('viewinv', {
    help = 'Inspect the target inventory without allowing interactions',
    params = {
        { name = 'invId', help = 'The inventory to inspect' },
    },
    restricted = 'group.admin',
}, function(source, args)
    Inventory.InspectInventory(source, tonumber(args.invId) or args.invId)
end)

lib.registerHook('ox_lib:setPlayerState', nil, {
    key = 'invBusy'
})

lib.registerHook('ox_lib:setPlayerState', nil, {
    key = 'canSteal'
})
