if not lib then return end

require 'modules.bridge.client'
require 'modules.interface.client'

local Utils = require 'modules.utils.client'
local Weapon = require 'modules.weapon.client'
local Magazines = PockitMagazines and require 'pockit.magazines.client'
local currentWeapon
local akimbo

exports('getCurrentWeapon', function()
	return currentWeapon
end)

RegisterNetEvent('ox_inventory:disarm', function(noAnim)
	if akimbo then akimbo.stop() end
	currentWeapon = Weapon.Disarm(currentWeapon, noAnim)
end)

RegisterNetEvent('ox_inventory:clearWeapons', function()
	if akimbo then akimbo.stop() end
	Weapon.ClearAll(currentWeapon)
end)

local StashTarget

exports('setStashTarget', function(id, owner)
	StashTarget = id and {id=id, owner=owner}
end)

---@type boolean | number
local invBusy = true

---@type boolean?
local invOpen = false
local quickMoveHeld = false
local windowTextFocused = false
local currentInstance
local IsPedCuffed = IsPedCuffed
local playerPed = cache.ped

lib.onCache('ped', function(ped)
	playerPed = ped
	Utils.WeaponWheel()
end)

client.player:set('invBusy', true)
client.player:set('invHotkeys', false)
client.player:set('canUseWeapons', false)

local function canOpenInventory()
    if not PlayerData.loaded then
        return shared.info('cannot open inventory', '(player inventory has not loaded)')
    end

    if not client.uiLoaded or IsPauseMenuActive() or invOpen == nil then return end

    if invBusy or (currentWeapon?.timer or 0) > 0 then
        return shared.info('cannot open inventory', '(is busy)')
    end

    if PlayerData.dead or IsPedFatallyInjured(playerPed) then
        return shared.info('cannot open inventory', '(fatal injury)')
    end

    if PlayerData.cuffed or IsPedCuffed(playerPed) then
        return shared.info('cannot open inventory', '(cuffed)')
    end

    return true
end

---@param ped number
---@return boolean
local function canOpenTarget(ped)
	return IsPedFatallyInjured(ped)
	or IsEntityPlayingAnim(ped, 'dead', 'dead_a', 3)
	or IsPedCuffed(ped)
	or IsEntityPlayingAnim(ped, 'mp_arresting', 'idle', 3)
	or IsEntityPlayingAnim(ped, 'missminuteman_1ig_2', 'handsup_base', 3)
	or IsEntityPlayingAnim(ped, 'missminuteman_1ig_2', 'handsup_enter', 3)
	or IsEntityPlayingAnim(ped, 'random@mugging3', 'handsup_standing_base', 3)
end

---@class OpenInventory
---@field id string | integer
---@field label string
---@field type string
---@field slots integer
---@field weight integer
---@field maxWeight integer
---@field coords? vector3
---@field distance? integer
---@field instance? string | number
---@field [string] unknown
local defaultInventory = {
	type = 'newdrop',
	slots = shared.dropslots,
	weight = 0,
	maxWeight = shared.dropweight,
	items = {}
}

local currentInventory = defaultInventory
local usingItem = false
local activeAmmoReload
local useItemGuard = setmetatable({}, {
	__close = function()
		if AimrkReloadOverlay then AimrkReloadOverlay.finish(activeAmmoReload) end
		activeAmmoReload = nil
		usingItem = false
	end,
})
local swapActive = false
local storageWindow = StorageUiModules and StorageUiModules.window
local windowTabs = {}
local nearbyStashes = {}
local manualWindows = {}
local activeWindow
local lastWindowState
local nextWindowScan = 0
local nextStashScan = 0
local rejectedDrop
local retryDropAt = 0
local openingWindow = false
local switchingWindow = false

function client.canReloadInventoryUi()
  return invOpen == false and not openingWindow and not swapActive and not usingItem
end

function client.prepareInventoryUiRecovery()
  if openingWindow or swapActive or usingItem then return false end
  if invOpen then client.closeInventory() end
  return client.canReloadInventoryUi()
end

function client.setStorageWindowEnabled(enabled)
  storageWindow = enabled
end

local openGuard = {
  __close = function()
    openingWindow = false
    switchingWindow = false
  end,
}
local windowTypes = {
  stash = true, container = true, trunk = true,
  glovebox = true, dumpster = true, policeevidence = true,
}

local function windowKey(inv, id)
  return ('%s:%s'):format(inv, id)
end

local function isAmmoPouch(entry)
  local rules = StorageEquipmentRules
  return entry and (entry.name == 'pokit_magazine_pouch' or rules and rules.isAmmoPouchItem(entry))
end

local function windowState()
  if activeWindow == nil then return false end
  local tabs = {}
  for i = 1, #windowTabs do
    local tab = windowTabs[i]
    tabs[i] = { key = tab.key, label = tab.label }
  end
  return {
    tabs = tabs, active = activeWindow, destination = currentInventory.id or cache.serverId,
    canTakeAll = currentInventory ~= defaultInventory,
  }
end

local function publishWindow()
  if not storageWindow then return end
  local state = windowState()
  if table.matches(lastWindowState, state) then return end
  lastWindowState = state
  SendNUIMessage({ action = 'pockitStorageWindow:tabs', data = state })
end

local function selectWindow(inv, data, right)
  if not storageWindow then return end
  activeWindow = nil
  if right == defaultInventory or inv == 'drop' then
    activeWindow = 0
  elseif right.ammoPouchSlot then
    activeWindow = windowKey('container', right.id)
  elseif right.id ~= nil and windowTypes[inv] then
    local vehicle = inv == 'trunk' or inv == 'glovebox'
    local key = windowKey(inv, vehicle and data.netid or right.id)
    activeWindow = key
    if inv == 'stash' or inv == 'dumpster' or inv == 'policeevidence' then
      manualWindows[key] = {
        key = key, id = right.id, inv = inv, data = data, label = right.label,
        coords = right.coords or GetEntityCoords(playerPed), distance = right.distance, instance = right.instance,
      }
    end
    local listed
    for _, tab in ipairs(windowTabs) do
      if tab.key == key then listed = true break end
    end
    if not listed then
      windowTabs[#windowTabs + 1] = {
        key = key, id = right.id, inv = inv, data = data, label = right.label,
        coords = right.coords or GetEntityCoords(playerPed), distance = right.distance, instance = right.instance,
      }
    end
  end
  publishWindow()
end

local function closeTrunk()
	if currentInventory.type == 'trunk' then
		local coords = GetEntityCoords(playerPed, true)
		---@todo animation for vans?
		Utils.PlayAnimAdvanced(0, 'anim@heists@fleeca_bank@scope_out@return_case', 'trevor_action', coords.x, coords.y, coords.z, 0.0, 0.0, GetEntityHeading(playerPed), 2.0, 2.0, 1000, 49, 0.25)

		local entity = currentInventory.entity
		local door = currentInventory.door
		if not entity or not door then return end
		CreateThread(function()
			Wait(900)
			if invOpen and currentInventory.type == 'trunk' and currentInventory.entity == entity then return end

			if type(door) == 'table' then
				for i = 1, #door do
					SetVehicleDoorShut(entity, door[i], false)
				end
			else
				SetVehicleDoorShut(entity, door, false)
			end
		end)
	end
end

local CraftingBenches = require 'modules.crafting.client'
local Vehicles = lib.load('data.vehicles')
local Inventory = require 'modules.inventory.client'

---@param inv string?
---@param data any?
---@return boolean?
local function openInventory(inv, data, switching)
	if invOpen == nil then return end
	local previousInventory = currentInventory

	if switching then
		if not invOpen then return false end
	elseif invOpen then
		if not inv and currentInventory.type == 'newdrop' then
			return client.closeInventory()
		end

		if IsNuiFocused() then
			if inv == 'container' and currentInventory.id == PlayerData.inventory[data].metadata.container then
				return client.closeInventory()
			end

			if currentInventory.type == 'drop' and (not data or currentInventory.id == (type(data) == 'table' and data.id or data)) then
				return client.closeInventory()
			end

			if inv ~= 'drop' and inv ~= 'container' then
				if (data?.id or data) == currentInventory.id then
					-- Triggering exports.ox_inventory:openInventory('stash', 'mystash') twice in rapid succession is weird behaviour
					return warn(("script tried to open inventory, but it is already open\n%s"):format(Citizen.InvokeNative(`FORMAT_STACK_TRACE` & 0xFFFFFFFF, nil, 0, Citizen.ResultAsString())))
				else
					return client.closeInventory()
				end
			end
		end
	elseif IsNuiFocused() then
		-- If triggering from another nui, may need to wait for focus to end.
		Wait(100)

        -- People still complain about this being an "error" and ask "how fix" despite being a warning
        -- for people with above room-temperature iqs to look into resource conflicts on their own.
		-- if IsNuiFocused() then
		-- 	warn('other scripts have nui focus and may cause issues (e.g. disable focus, prevent input, overlap inventory window)')
		-- end
	end

	if inv == 'dumpster' and cache.vehicle then
		return lib.notify({ id = 'inventory_right_access', type = 'error', description = locale('inventory_right_access') })
	end

	if not canOpenInventory() then
        return lib.notify({ id = 'inventory_player_access', type = 'error', description = locale('inventory_player_access') })
    end

    local left, right, accessError

    if inv == 'player' and data ~= cache.serverId then
        local targetId, targetPed, serverId

        if not data then
            targetId, targetPed = Utils.GetClosestPlayer()
            serverId = targetId and GetPlayerServerId(targetId)
            data = serverId
        else
            serverId = type(data) == 'table' and data.id or data
            targetId = serverId and GetPlayerFromServerId(serverId)
            targetPed = targetId and GetPlayerPed(targetId)
        end

        if serverId == cache.serverId then return end

        local targetCoords = targetPed and GetEntityCoords(targetPed)

        if not targetCoords or #(targetCoords - GetEntityCoords(playerPed)) > 1.8 or (not client.hasGroup(shared.police) and not Player(serverId).state.canSteal) then
            return lib.notify({ id = 'inventory_right_access', type = 'error', description = locale('inventory_right_access') })
        end
    end

    if inv == 'shop' and invOpen == false then
        if cache.vehicle then
            return lib.notify({ id = 'cannot_perform', type = 'error', description = locale('cannot_perform') })
        end

        left, right, accessError = lib.callback.await('ox_inventory:openShop', 200, data)
    elseif inv == 'crafting' then
        if cache.vehicle then
            return lib.notify({ id = 'cannot_perform', type = 'error', description = locale('cannot_perform') })
        end

        left, right, accessError = lib.callback.await('ox_inventory:openCraftingBench', 200, data.id, data.index)

        if left then
            right = CraftingBenches[data.id]

            if not right?.items then return end

            local coords, distance

            if not right.zones and not right.points then
                coords = GetEntityCoords(cache.ped)
                distance = 2
            else
                coords = shared.target and right.zones and right.zones[data.index].coords or right.points and right.points[data.index]
                distance = coords and shared.target and right.zones[data.index].distance or 2
            end

            right = {
                type = 'crafting',
                id = data.id,
                label = right.label or locale('crafting_bench'),
                index = data.index,
                slots = right.slots,
                items = right.items,
                coords = coords,
                distance = distance
            }
        end
    elseif invOpen ~= nil then
        if inv == 'policeevidence' then
            if not data then
                local input = lib.inputDialog(locale('police_evidence'), {
                    { label = locale('locker_number'), type = 'number', required = true, icon = 'calculator' }
                }) --[[@as number[]? ]]

                if not input then return end

                data = input[1]
            end
        end

        if switching then
            left, right, accessError = lib.callback.await('pockitStorageWindow:select', false, {
                inv = inv, data = data, from = switching.from, to = switching.to,
            })
        else
            left, right, accessError = lib.callback.await('ox_inventory:openInventory', false, inv, data)
        end
    end

    if switching and (not left or not invOpen or currentInventory ~= previousInventory) then return false end

    if accessError then
        return lib.notify({ id = accessError, type = 'error', description = locale(accessError) })
    end

    -- Stash does not exist
    if not left then
        if left == false then return false end

        if invOpen == false then
            return lib.notify({ id = 'inventory_right_access', type = 'error', description = locale('inventory_right_access') })
        end

        if invOpen then return client.closeInventory() end
    end


    if not switching and not cache.vehicle then
        if inv == 'player' then
            Utils.PlayAnim(0, 'mp_common', 'givetake1_a', 8.0, 1.0, 2000, 50, 0.0, 0, 0, 0)
        elseif inv ~= 'trunk' then
            Utils.PlayAnim(0, 'pickup_object', 'putdown_low', 5.0, 1.5, 1000, 48, 0.0, 0, 0, 0)
        end
    end

	client.player:set('invOpen', true)

    SetInterval(client.interval, 100)
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(not windowTextFocused)
    closeTrunk()

    if client.screenblur then Utils.blurIn() end

    currentInventory = right or defaultInventory
    if switching and inv == 'glovebox' then currentInventory.entity = data.entity end
    left.items = PlayerData.inventory
    left.groups = PlayerData.groups

    SendNUIMessage({
        action = 'setupInventory',
        data = {
            leftInventory = left,
            rightInventory = currentInventory,
            pokitWindowSwitch = switching and true or nil,
        }
    })

    selectWindow(inv, data, currentInventory)

    if inv and not currentInventory.coords and inv ~= 'container' and inv ~= 'glovebox' then
        currentInventory.coords = GetEntityCoords(playerPed)
    end

    if inv == 'trunk' then
        local opened = currentInventory
        local entity = data.entity or NetworkGetEntityFromNetworkId(data.netid)
        local door = data.door
        if not door then
            local vehicleHash = GetEntityModel(entity)
            local vehicleClass = GetVehicleClass(entity)
            door = vehicleClass == 12 and { 2, 3 } or Vehicles.Storage[vehicleHash] and 4 or 5
        end
        opened.entity = entity
        opened.door = door

        if switching then
            if type(door) == 'table' then
                for i = 1, #door do SetVehicleDoorOpen(entity, door[i], false, false) end
            else
                SetVehicleDoorOpen(entity, door, false, false)
            end
        end

        SetTimeout(200, function()
            if currentInventory ~= opened or not invOpen then return end
            Utils.PlayAnim(0, 'anim@heists@prison_heiststation@cop_reactions', 'cop_b_idle', 3.0, 3.0, -1, 49, 0.0, 0, 0, 0)
            while currentInventory == opened and invOpen and DoesEntityExist(entity) and Inventory.CanAccessTrunk(entity) do
                Wait(100)
            end
            if currentInventory == opened and invOpen and not (storageWindow and activeWindow) then client.closeInventory() end
        end)
    end

    return true
end

function client.openInventory(inv, data)
  if openingWindow then return end
  openingWindow = true
  local guard <close> = setmetatable({}, openGuard)
  return openInventory(inv, data)
end

local function reopenWindow(tab)
  local inv = tab.inv
  if inv == 'container' then
    -- A bag can move to another slot while another tab is active.
    for slot, item in pairs(PlayerData.inventory) do
      if item.metadata and item.metadata.container == tab.id and not isAmmoPouch(item) then return slot end
    end
    return
  end
  if inv ~= 'trunk' and inv ~= 'glovebox' then
    if tab.instance and tab.instance ~= currentInstance then return end
    if tab.coords and #(GetEntityCoords(playerPed) - tab.coords) >= math.min(tab.distance or shared.windowDistance, shared.windowDistance) then return end
    return tab.data
  end

  local entity = NetworkGetEntityFromNetworkId(tab.data.netid)
  if entity == 0 or not DoesEntityExist(entity) or IsEntityDead(entity) then return end
  if inv == 'glovebox' then
    if cache.vehicle ~= entity then return end
    if client.gloveboxseatrestriction and cache.seat ~= -1 and cache.seat ~= 0 then return end
    return { netid = tab.data.netid, entity = entity }
  end
  local lock = GetVehicleDoorLockStatus(entity)
  if lock > 1 and lock ~= 8 then return end
  local door = Inventory.CanAccessTrunk(entity)
  if door then return { netid = tab.data.netid, entity = entity, door = door } end
end

local function switchWindow(inv, data, id)
  if not storageWindow or not invOpen or activeWindow == nil or openingWindow or swapActive or usingItem or invBusy then
    return false
  end

  local switching = { from = currentInventory.id or cache.serverId, to = id }
  openingWindow = true
  switchingWindow = true
  local guard <close> = setmetatable({}, openGuard)
  return openInventory(inv, data, switching) == true
end

local function nearbyDrop(coords)
  if cache.vehicle then return end
  local closest, distance = nil, shared.windowDistance
  for id, drop in pairs(client.drops or {}) do
    if drop.instance == currentInstance then
      local range = #(coords - drop.coords)
      if range < distance or (range == distance and closest and id < closest) then
        closest, distance = id, range
      end
    end
  end
  return closest
end

local function selectGround(drop)
  if drop and switchWindow('drop', { id = drop }, drop) then return true end
  if currentInventory == defaultInventory then return true end
  return switchWindow(nil, nil, false)
end

local function updateNearbyWindows(coords, now)
  if now >= nextStashScan then
    nextStashScan = now + 600
    lib.callback('pockitStorageWindow:nearby', false, function(stashes)
      if invOpen and activeWindow ~= nil and type(stashes) == 'table' then
        nearbyStashes = stashes
        nextWindowScan = 0
      end
    end)
  end

  local candidates = {}
  for key, tab in pairs(manualWindows) do candidates[key] = tab end
  for _, tab in ipairs(nearbyStashes) do
    local key = windowKey('stash', tab.id)
    tab.key, tab.inv = key, 'stash'
    candidates[key] = tab
  end

  for slot, item in pairs(PlayerData.inventory) do
    local metadata = item.metadata
    if slot >= 1 and slot <= shared.playerslots and metadata and type(metadata.container) == 'string' and
        type(metadata.size) == 'table' and not isAmmoPouch(item) then
      local key = windowKey('container', metadata.container)
      candidates[key] = { key = key, id = metadata.container, inv = 'container', data = slot, label = metadata.label or item.label }
    end
  end

  local function addVehicle(inv, entity, label)
    local netid = NetworkGetNetworkIdFromEntity(entity)
    local key = windowKey(inv, netid)
    candidates[key] = {
      key = key, id = true, inv = inv, data = { netid = netid }, label = label .. ' ' .. GetVehicleNumberPlateText(entity),
    }
  end

  if cache.vehicle then
    local model = GetEntityModel(cache.vehicle)
    local storage = Vehicles.Storage[model]
    if NetworkGetEntityIsNetworked(cache.vehicle) and storage ~= 0 and storage ~= 2 and
        (Vehicles.glovebox[GetVehicleClass(cache.vehicle)] or Vehicles.glovebox.models[model]) then
      addVehicle('glovebox', cache.vehicle, 'グローブボックス')
    end
  else
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
      if #(GetEntityCoords(vehicle) - coords) < 12 and Inventory.CanAccessTrunk(vehicle) then
        addVehicle('trunk', vehicle, 'トランク')
      end
    end
  end

  local tabs = {}
  for _, tab in pairs(candidates) do
    if reopenWindow(tab) ~= nil then tabs[#tabs + 1] = tab end
  end
  table.sort(tabs, function(a, b) return a.key < b.key end)
  windowTabs = tabs
  publishWindow()
end

local function refreshWindows(coords)
  if openingWindow or swapActive or usingItem or invBusy then return end
  local now = GetGameTimer()
  if now >= nextWindowScan then
    nextWindowScan = now + 300
    updateNearbyWindows(coords, now)
  end

  local ground = nearbyDrop(coords)
  if activeWindow == 0 then
    if ground ~= currentInventory.id then
      if ground and (ground ~= rejectedDrop or now >= retryDropAt) then
        if switchWindow('drop', { id = ground }, ground) then return end
        rejectedDrop, retryDropAt = ground, now + 600
      end
      local oldDrop = currentInventory.id and client.drops and client.drops[currentInventory.id]
      if currentInventory.type == 'drop' and
          (not oldDrop or oldDrop.instance ~= currentInstance or #(coords - oldDrop.coords) >= shared.windowDistance) then
        selectGround()
      end
    end
    return
  end

  if currentInventory.ammoPouchSlot and StorageEquipmentRules then
    local entry = PlayerData.inventory[currentInventory.ammoPouchSlot]
    local metadata = entry and entry.metadata
    local mark = metadata and metadata.pockitEquipment
    if type(mark) == 'table' and mark.id == 'ammoPouch' and metadata.container == currentInventory.id and
        StorageEquipmentRules.hasEquippedFirearm(PlayerData.inventory) then return end
  end

  for _, tab in ipairs(windowTabs) do
    if tab.key == activeWindow and reopenWindow(tab) ~= nil then return end
  end
  selectGround(ground)
end

RegisterNUICallback('pockitStorageWindowReady', function(_, cb)
  cb(storageWindow and windowState() or false)
end)

RegisterNUICallback('pockitStorageWindowSelect', function(data, cb)
  if type(data) ~= 'table' or activeWindow == nil then
    return cb(false)
  end
  if data.key == activeWindow then return cb(true) end
  if data.key == 0 then return cb(selectGround(nearbyDrop(GetEntityCoords(playerPed)))) end

  local tab, targetData
  for i = 1, #windowTabs do
    if windowTabs[i].key == data.key then
      tab = windowTabs[i]
      break
    end
  end
  if not tab then return cb(false) end
  targetData = reopenWindow(tab)
  if targetData == nil then return cb(false) end

  cb(switchWindow(tab.inv, targetData, tab.id))
end)

RegisterNetEvent('ox_inventory:openInventory', client.openInventory)
exports('openInventory', client.openInventory)

local function waitForInventoryUi()
    local deadline = GetGameTimer() + 5000
    while not client.uiLoaded and GetGameTimer() < deadline do Wait(50) end
    if client.uiLoaded then return true end
    TriggerServerEvent('ox_inventory:closeInventory')
    return false
end

RegisterNetEvent('ox_inventory:forceOpenInventory', function(left, right)
	if source == '' or not waitForInventoryUi() then return end

	client.player:set('invOpen', true)

	SetInterval(client.interval, 100)
	SetNuiFocus(true, true)
	SetNuiFocusKeepInput(not windowTextFocused)
	closeTrunk()

	if client.screenblur then Utils.blurIn() end

	currentInventory = right or defaultInventory
	currentInventory.ignoreSecurityChecks = true
	activeWindow = nil
	publishWindow()
	left.items = PlayerData.inventory
	left.groups = PlayerData.groups

	SendNUIMessage({
		action = 'setupInventory',
		data = {
			leftInventory = left,
			rightInventory = currentInventory
		}
	})
end)

local Animations = lib.load('data.animations')
local Items = require 'modules.items.client'
local itemDescriptionPrefix = 'pokit:window:itemDescription:'

local function inventoryItemData(item, count, descriptionOverride)
  local buttons = item.buttons and {} or nil
  if buttons then
    for i, button in ipairs(item.buttons) do
      if (not button.provider or GetResourceState(button.provider) == 'started')
        and (not button.available or button.available()) then
        buttons[#buttons + 1] = { label = button.label, group = button.group, index = i - 1 }
      end
    end
  end

  local description = item.description
  if descriptionOverride == nil then descriptionOverride = GlobalState[itemDescriptionPrefix .. item.name] end
  if type(descriptionOverride) == 'string' then
    description = descriptionOverride ~= '' and descriptionOverride:gsub('[%p\t]', function(character)
      return ('&#%d;'):format(character:byte())
    end):gsub('\n', '  \n') or nil
  end
  if StorageWeaponRules and item.storage then
    local limit = StorageWeaponRules.stackLimit(item)
    local details = ('収納サイズ %d×%dマス'):format(item.storage.width, item.storage.height)
    if limit ~= math.huge then
      details = details .. ('・最大%d個／スタック'):format(limit)
    end
    description = description and (description .. '\n\n' .. details) or details
  end

  local ammoCapacities
  if AimrkMagazines and item.weapon and not item.throwable and item.ammoname and IsWeaponValid(item.hash) then
    ammoCapacities = AimrkMagazines.uiCapacities(item.name, GetWeaponClipSize(item.hash))
  end

  return {
    label = item.label,
    stack = item.stack,
    close = item.close,
    count = count,
    description = description,
    buttons = buttons,
    ammoName = item.ammoname,
    ammoCapacities = ammoCapacities,
    magazine = item.magazine,
    magazineComponent = item.component and item.type == 'magazine' or nil,
    image = item.client?.image,
    originalImage = item.client?.originalImage,
    equipmentKind = item.weapon and 'hand' or item.ammo and 'ammo' or
      PockitMagazines and PockitMagazines.isMagazine(item.name) and 'magazine' or
      StorageEquipmentRules and (StorageEquipmentRules.isAmmoPouchItem(item) and 'ammoPouch' or
        StorageEquipmentRules.isPouchItem(item) and 'pouch') or nil,
  }
end

AddStateBagChangeHandler(nil, 'global', function(_, key, value)
  if not client.uiLoaded or key:sub(1, #itemDescriptionPrefix) ~= itemDescriptionPrefix then return end
  local name = key:sub(#itemDescriptionPrefix + 1)
  local item = Items(name)
  if not item or item.name ~= name then return end
  SendNUIMessage({ action = 'pockitInventory:addItemDefinitions', data = {
    [name] = inventoryItemData(item, item.count, value or false),
  } })
end)

local function refreshAimrkButtons(resource)
  if not client.uiLoaded or (resource ~= 'ptech_aimrk_core' and resource ~= 'ptech_aimrk_custom') then return end

  local items = {}
  for name, item in pairs(Items) do
    if item.weapon and item.buttons then items[name] = inventoryItemData(item, item.count) end
  end
  SendNUIMessage({ action = 'pockitInventory:addItemDefinitions', data = items })
end

AddEventHandler('onClientResourceStart', refreshAimrkButtons)
AddEventHandler('onClientResourceStop', refreshAimrkButtons)

function RefreshExternalInventoryItems(added)
  local inventory = PlayerData and PlayerData.inventory
  if inventory then
    for _, slot in pairs(inventory) do
      local item = added[slot.name]
      if item then item.count = item.count + slot.count end
    end
  end

  if not client.uiLoaded then return end
  local items = {}
  for name, item in pairs(added) do
    items[name] = inventoryItemData(item, item.count)
  end
  SendNUIMessage({ action = 'pockitInventory:addItemDefinitions', data = items })
end

local function isReloadWeaponCurrent(reload)
	return currentWeapon == reload.weapon and cache.ped == reload.ped and PlayerData.loaded and not PlayerData.dead
		and not IsPedFatallyInjured(reload.ped) and not IsPauseMenuActive()
		and GetSelectedPedWeapon(reload.ped) == reload.weapon.hash
end

---@param data { name: string, label: string, count: number, slot: number, metadata: table<string, any>, weight: number }
lib.callback.register('ox_inventory:usingItem', function(data, noAnim)
	local item = Items[data.name]

	if item and usingItem then
		local reload = activeAmmoReload
		if reload and reload.canAnimate and item.ammo and data.slot == reload.slot and data.name == reload.weapon.ammo then
			if not isReloadWeaponCurrent(reload) then return false end
			local from = GetAmmoInPedWeapon(reload.ped, reload.weapon.hash)
			local target = math.min(from + data.count, reload.capacity)
			if target <= from then return false end
			local completed = AimrkReloadAnimation(reload.weapon, from == 0, function()
				return activeAmmoReload == reload and isReloadWeaponCurrent(reload)
			end, function(duration)
				AimrkReloadOverlay.begin(reload, from, target, duration)
			end)
			if completed ~= nil then
				reload.animated = completed
				if not completed then AimrkReloadOverlay.finish(reload) end
				return completed
			end
		end
		if not item.client then return true end
		---@cast item +OxClientProps
		item = item.client

		if type(item.anim) == 'string' then
			item.anim = Animations.anim[item.anim]
		end

		if item.prop then
			if item.prop[1] then
				for i = 1, #item.prop do
					if type(item.prop) == 'string' then
						item.prop = Animations.prop[item.prop[i]]
					end
				end
			elseif type(item.prop) == 'string' then
				item.prop = Animations.prop[item.prop]
			end
		end

		if not item.disable then
			item.disable = { combat = true }
		elseif item.disable.combat == nil then
			-- Backwards compatibility; you probably don't want people shooting while eating and bandaging anyway
			item.disable.combat = true
		end

		local success = (not item.usetime or noAnim or lib.progressBar({
			duration = item.usetime,
			label = item.label or locale('using', data.metadata.label or data.label),
			useWhileDead = item.useWhileDead,
			canCancel = item.cancel,
			disable = item.disable,
			anim = item.anim or item.scenario,
			prop = item.prop --[[@as ProgressProps]]
		})) and not PlayerData.dead

		if success then
			if item.notification then
				lib.notify({ description = item.notification })
			end

			if item.status then
				if client.setPlayerStatus then
					client.setPlayerStatus(item.status)
				end
			end

			return true
		end
	end
end)

local function canUseItem(isAmmo)
	local ped = cache.ped

	return not usingItem
    and (not isAmmo or currentWeapon)
	and PlayerData.loaded
	and not PlayerData.dead
	and not invBusy
	and not lib.progressActive()
	and not IsPedRagdoll(ped)
	and not IsPedFalling(ped)
    and not IsPedShooting(playerPed)
end

local function swapMagazine(silent, mode, entry)
  local weapon = currentWeapon
  if not weapon or not Magazines.supports(weapon.name) or not canUseItem(true) or EnableWeaponWheel or weapon.metadata.durability <= 0 then return end
  if GetSelectedPedWeapon(cache.ped) ~= weapon.hash then return end

  usingItem = true
  -- The slot update can arrive before the reload callback.
  local installed = weapon.metadata.pockitMagazine
  weapon.pockitReloadPending = installed and installed.revision or false
  local ok, swapped, reason = pcall(function()
    local before, updated = Magazines.requestSwap(weapon, mode, entry)
    if not before then return false, updated end
    if currentWeapon == weapon then Magazines.applySwap(weapon, before, updated) end
    return true
  end)
  weapon.pockitReloadPending = nil
  weapon.pockitReloading = nil
  usingItem = false
  if not ok then
    lib.print.error(swapped)
    return
  end
  if not swapped and not silent and (reason ~= 'no_spare' or installed or mode) then
    Magazines.notifyError(reason)
  end
  return swapped, reason
end

local function useMagazine(entry)
  if not entry then return end
  if StorageEquipmentRules then return Magazines.notifyError('use_equipment') end
  if not currentWeapon or not Magazines.supports(currentWeapon.name) then
    return lib.notify({ type = 'error', description = '対応する銃を手に持ってください' })
  end
  return swapMagazine(false, 'manual', entry)
end

if Magazines then
  Magazines.registerButtons(function() return PlayerData.inventory end, useMagazine)
end

---@param data table
---@param cb fun(response: SlotWithItem | false)?
---@param noAnim? boolean
---@param reload? table
local function useItem(data, cb, noAnim, reload)
  if data.pockitPouch and not data.pockitItem then return end
	local slotData, result = data.pockitPouch and data.pockitItem or PlayerData.inventory[data.slot]

	if not slotData or not canUseItem(data.ammo and true) then
        if currentWeapon then
            return lib.notify({ id = 'cannot_perform', type = 'error', description = locale('cannot_perform') })
        end

        return
    end

	if currentWeapon and currentWeapon.timer ~= 0 then
        if not currentWeapon.timer or currentWeapon.timer - GetGameTimer() > 100 then return end

        DisablePlayerFiring(cache.playerId, true)
    end

    if invOpen and data.close then client.closeInventory() end

    usingItem = true
    local guard <close> = useItemGuard
    activeAmmoReload = reload
    ---@type boolean?
    result = lib.callback.await('ox_inventory:useItem', 200, data.name, data.slot, slotData.metadata, noAnim, data.pockitPouch)

	if result and cb then
		local success, response = pcall(cb, result and slotData)

		if not success and response then
			warn(('^1An error occurred while calling item "%s" callback!\n^1SCRIPT ERROR: %s^0'):format(slotData.name, response))
		end
	end
	if AimrkReloadOverlay then AimrkReloadOverlay.finish(reload) end
	activeAmmoReload = nil

    if result then
        TriggerEvent('ox_inventory:usedItem', slotData.name, slotData.slot, next(slotData.metadata) and slotData.metadata)
    end

	Wait(500)
end

AddEventHandler('ox_inventory:usedItem', function(name, slot, metadata)
    TriggerServerEvent('ox_inventory:usedItemInternal', slot)
end)

AddEventHandler('ox_inventory:item', useItem)
exports('useItem', useItem)

---@param slot number
---@return boolean?
local function useSlot(slot, noAnim)
	local item = PlayerData.inventory[slot]
	if not item then return end

	local data = Items[item.name]
	if not data then return end
  local rules = StorageEquipmentRules
  if data.weapon and rules then
    local mark = item.metadata.pockitEquipment
    if not rules.isHandSlot(type(mark) == 'table' and mark.id or nil) then
      return lib.notify({ id = 'pockit_weapon_equip_hand', type = 'error', description = locale('pockit_weapon_equip_hand') })
    end
  end
	if akimbo then akimbo.stop() end

	if canUseItem(data.ammo and true) then
		local installedMagazine = currentWeapon and currentWeapon.metadata.pockitMagazine
		if Magazines then
			if data.magazine or Magazines.isLegacyClip(item.name) and
				(item.metadata.weapon or installedMagazine or not currentWeapon) then
				return useMagazine(item)
			elseif currentWeapon and Magazines.supports(currentWeapon.name) and data.ammo then
				return Magazines.useLooseAmmo()
			end
		end
		if data.component and not currentWeapon then
			return lib.notify({ id = 'weapon_hand_required', type = 'error', description = locale('weapon_hand_required') })
		end

		local durability = item.metadata.durability --[[@as number?]]
		local consume = data.consume --[[@as number?]]
		local label = item.metadata.label or item.label --[[@as string]]

		-- Naive durability check to get an early exit
		-- People often don't call the 'useItem' export and then complain about "broken" items being usable
		-- This won't work with degradation since we need access to os.time on the server
		if durability and durability <= 100 and consume then
			if durability <= 0 then
				return lib.notify({ type = 'error', description = locale('no_durability', label) })
			elseif consume ~= 0 and consume < 1 and durability < consume * 100 then
				return lib.notify({ type = 'error', description = locale('not_enough_durability', label) })
			end
		end

		data.slot = slot

		if item.metadata.container then
			return client.openInventory('container', item.slot)
		elseif data.client then
			if invOpen and data.close then client.closeInventory() end

			if data.export then
				return data.export(data, {name = item.name, slot = item.slot, metadata = item.metadata})
			elseif data.client.event then -- re-add it, so I don't need to deal with morons taking screenshots of errors when using trigger event
				return TriggerEvent(data.client.event, data, {name = item.name, slot = item.slot, metadata = item.metadata})
			end
		end

		if data.effect then
			data:effect({name = item.name, slot = item.slot, metadata = item.metadata})
		elseif data.weapon then
			if EnableWeaponWheel or not client.player:get('canUseWeapons') then return end

			if IsCinematicCamRendering() then SetCinematicModeActive(false) end

			if currentWeapon then
                if not currentWeapon.timer or currentWeapon.timer ~= 0 then return end

				local weaponSlot = currentWeapon.slot
				currentWeapon = Weapon.Disarm(currentWeapon)

				if weaponSlot == data.slot then return end
			end

            GiveWeaponToPed(playerPed, data.hash, 0, false, true)
            SetCurrentPedWeapon(playerPed, data.hash, false)

            if data.hash ~= GetSelectedPedWeapon(playerPed) then
                lib.print.info(('failed to equip %s (cause unknown)'):format(item.name))
                return lib.notify({ type = 'error', description = locale('cannot_use', data.label) })
            end

            RemoveWeaponFromPed(cache.ped, data.hash)

			useItem(data, function(result)
				local equipped = PlayerData.inventory[slot]
				if result and equipped and equipped.name == item.name and equipped.metadata.serial == item.metadata.serial then
                    local sleep
					currentWeapon, sleep = Weapon.Equip(equipped, data, noAnim)

					if sleep then Wait(sleep) end
				end
			end, noAnim)
		elseif currentWeapon then
			if data.ammo then
				if EnableWeaponWheel or currentWeapon.metadata.durability <= 0 then return end

				local clipSize = GetMaxAmmoInClip(playerPed, currentWeapon.hash, true)
				local currentAmmo = GetAmmoInPedWeapon(playerPed, currentWeapon.hash)
				local _, maxAmmo = GetMaxAmmo(playerPed, currentWeapon.hash)

				if maxAmmo < clipSize then clipSize = maxAmmo end
				local standardCapacity = AimrkMagazines and AimrkMagazines.standardCapacity(currentWeapon.name,
					currentWeapon.metadata, item.metadata.type)
				if standardCapacity then clipSize = math.min(clipSize, standardCapacity) end

				if currentAmmo >= clipSize then return end

				local reload = not noAnim and AimrkReloadOverlay and data.name == currentWeapon.ammo and {
					weapon = currentWeapon, ped = playerPed, slot = slot, capacity = clipSize,
					canAnimate = client.weaponanims and AimrkReloadAnimation and standardCapacity ~= nil,
				} or nil
				useItem(data, function(resp)
					if not resp or resp.name ~= currentWeapon?.ammo then return end
					if reload and reload.animated and (not isReloadWeaponCurrent(reload) or
						currentWeapon.metadata.specialAmmo or resp.metadata.type) then return end

					if currentWeapon.metadata.specialAmmo ~= resp.metadata.type and type(currentWeapon.metadata.specialAmmo) == 'string' then
						local clipComponentKey = ('%s_CLIP'):format(Items[currentWeapon.name].model:gsub('WEAPON_', 'COMPONENT_'))
						local specialClip = ('%s_%s'):format(clipComponentKey, (resp.metadata.type or currentWeapon.metadata.specialAmmo):upper())

						if type(resp.metadata.type) == 'string' then
							if not HasPedGotWeaponComponent(playerPed, currentWeapon.hash, specialClip) then
								if not DoesWeaponTakeWeaponComponent(currentWeapon.hash, specialClip) then
									warn('cannot use clip with this weapon')
									return
								end

								local defaultClip = ('%s_01'):format(clipComponentKey)

								if not HasPedGotWeaponComponent(playerPed, currentWeapon.hash, defaultClip) then
									warn('cannot use clip with currently equipped clip')
									return
								end

								if currentAmmo > 0 then
									warn('cannot mix special ammo with base ammo')
									return
								end

								currentWeapon.metadata.specialAmmo = resp.metadata.type

								GiveWeaponComponentToPed(playerPed, currentWeapon.hash, specialClip)
							end
						elseif HasPedGotWeaponComponent(playerPed, currentWeapon.hash, specialClip) then
							if currentAmmo > 0 then
								warn('cannot mix special ammo with base ammo')
								return
							end

							currentWeapon.metadata.specialAmmo = nil

							RemoveWeaponComponentFromPed(playerPed, currentWeapon.hash, specialClip)
						end
					end

					if maxAmmo > clipSize then
						clipSize = GetMaxAmmoInClip(playerPed, currentWeapon.hash, true)
					end
					if standardCapacity then clipSize = math.min(clipSize, standardCapacity) end

					currentAmmo = GetAmmoInPedWeapon(playerPed, currentWeapon.hash)
					local missingAmmo = clipSize - currentAmmo
					if missingAmmo <= 0 then return end
					local addAmmo = resp.count > missingAmmo and missingAmmo or resp.count
					local newAmmo = currentAmmo + addAmmo

					if newAmmo == currentAmmo then return end

					if reload and reload.animated then
						local weapon = reload.weapon
						if weapon.timer ~= 0 then TriggerServerEvent('ox_inventory:updateWeapon', 'ammo', currentAmmo, weapon.slot) end
						if lib.callback.await('ox_inventory:updateWeapon', false, 'load', newAmmo, weapon.slot) and
							isReloadWeaponCurrent(reload) then
							SetPedAmmo(reload.ped, weapon.hash, newAmmo)
							SetAmmoInClip(reload.ped, weapon.hash, newAmmo)
							AimrkReloadOverlay.finish(reload, newAmmo)
						end
						return
					end

                    if currentWeapon.timer ~= 0 then
                        TriggerServerEvent('ox_inventory:updateWeapon', 'ammo', currentAmmo, currentWeapon.slot)
                    end
                    AddAmmoToPed(playerPed, currentWeapon.hash, addAmmo)

					if cache.vehicle then
						if cache.seat > -1 or IsVehicleStopped(cache.vehicle) then
							TaskReloadWeapon(playerPed, true)
                        else
                            -- This is a hacky solution for forcing ammo to properly load into the
                            -- weapon clip while driving; without it, ammo will be added but won't
                            -- load until the player stops doing anything. i.e. if you keep shooting,
                            -- the weapon will not reload until the clip empties.
                            -- And yes - for some reason RefillAmmoInstantly needs to run in a loop.
                            lib.waitFor(function()
                                RefillAmmoInstantly(playerPed)

                                local _, ammo = GetAmmoInClip(playerPed, currentWeapon.hash)
                                return ammo == newAmmo or nil
                            end)
                        end
					else
						Wait(100)
						MakePedReload(playerPed)

						SetTimeout(100, function()
							while IsPedReloading(playerPed) do
								DisableControlAction(0, 22, true)
								Wait(0)
							end
						end)
					end

					local loaded = lib.callback.await('ox_inventory:updateWeapon', false, 'load', newAmmo, false, currentWeapon.metadata.specialAmmo)
					if loaded and reload and isReloadWeaponCurrent(reload) then
						AimrkReloadOverlay.replay(currentAmmo, newAmmo, clipSize)
					end
				end, nil, reload)
			elseif data.component then
				local components = data.client.component

                if not components then return end

				local componentType = data.type
				local weaponComponents = PlayerData.inventory[currentWeapon.slot].metadata.components

				-- Checks if the weapon already has the same component type attached
				for componentIndex = 1, #weaponComponents do
					if componentType == Items[weaponComponents[componentIndex]].type then
						return lib.notify({ id = 'component_slot_occupied', type = 'error', description = locale('component_slot_occupied', componentType) })
					end
				end

				for i = 1, #components do
					local component = components[i]

					if DoesWeaponTakeWeaponComponent(currentWeapon.hash, component) then
						if HasPedGotWeaponComponent(playerPed, currentWeapon.hash, component) then
							lib.notify({ id = 'component_has', type = 'error', description = locale('component_has', label) })
						else
							useItem(data, function(data)
								if data then
									local success = lib.callback.await('ox_inventory:updateWeapon', false, 'component', tostring(data.slot), currentWeapon.slot)

									if success then
										GiveWeaponComponentToPed(playerPed, currentWeapon.hash, component)
										TriggerEvent('ox_inventory:updateWeaponComponent', 'added', component, data.name)
									end
								end
							end)
						end
						return
					end
				end
				lib.notify({ id = 'component_invalid', type = 'error', description = locale('component_invalid', label) })
			elseif data.allowArmed then
				useItem(data)
            else
                return lib.notify({ id = 'cannot_perform', type = 'error', description = locale('cannot_perform') })
			end
		elseif not data.ammo and not data.component then
			useItem(data)
		end
    end
end
exports('useSlot', useSlot)

local function reloadLooseAmmo(weapon)
  if currentWeapon ~= weapon or not weapon.ammo or weapon.metadata.pockitMagazine and Magazines then return end
  local slot = Inventory.GetSlotIdWithItem(weapon.ammo, { type = weapon.metadata.specialAmmo }, false)
  if slot then useSlot(slot) end
end

local function reloadFromInventory(weapon, silent, mode, entry)
  if currentWeapon ~= weapon then return end
  if Magazines and Magazines.supports(weapon.name) then
    return swapMagazine(silent, mode or 'auto', entry)
  end
  reloadLooseAmmo(weapon)
end

---@param id number
---@param slot number
local function useButton(id, slot)
	if PlayerData.loaded and not invBusy and not lib.progressActive() then
		local item = PlayerData.inventory[slot]
		if not item then return end

		local data = Items[item.name]
		local buttons = data?.buttons

		if buttons and buttons[id]?.action then
			buttons[id].action(slot)
		end
	end
end

local function openNearbyInventory() client.openInventory('player') end

exports('openNearbyInventory', openNearbyInventory)

local playerCoords
local Shops = require 'modules.shops.client'

---@todo remove or replace when the bridge module gets restructured
function OnPlayerData(key, val)
	if key ~= 'groups' and key ~= 'ped' and key ~= 'dead' then return end

	if key == 'groups' then
		Inventory.Stashes()
		Inventory.Evidence()
		Shops.refreshShops()
	elseif key == 'dead' and val then
		currentWeapon = Weapon.Disarm(currentWeapon)
		client.closeInventory()
	end

	Utils.WeaponWheel()
end

-- People consistently ignore errors when one of the "modules" failed to load
if not Utils or not Weapon or not Items or not Inventory then return end

local invHotkeys = false
local equipment
local inventoryCommandsReady, standaloneHotkeysRegistered

local equipmentContext = {
  inventory = function() return PlayerData.inventory end,
  canEdit = function() return invOpen == true and not invBusy and not usingItem and not openingWindow and not swapActive end,
  canActivate = function(hand)
    return invHotkeys and not EnableWeaponWheel and not invOpen and not IsNuiFocused() and not IsPauseMenuActive() and
      (canUseItem(false) or hand and akimbo and akimbo.interruptible())
  end,
  useHand = function(slot) return useSlot(slot) end,
  canAkimbo = function(left, right)
    return akimbo and type(akimbo.canPair) == 'function' and akimbo.canPair(left, right) ~= nil
  end,
  drawAkimbo = function(draw)
    local provider = equipment
    CreateThread(function()
      client.closeInventory()
      if equipment == provider and not invOpen then draw() end
    end)
  end,
  handleHands = function(id, left, right)
    if not akimbo then return false end
    if id == 'akimbo' then return akimbo.trigger(left, right) end
    local entry = id == 'leftHand' and left or id == 'rightHand' and right
    if not entry or not akimbo.interruptible() then return false end
    akimbo.stop()
    CreateThread(function()
      local deadline = GetGameTimer() + 1000
      while lib.progressActive() and GetGameTimer() < deadline do Wait(0) end
      if PlayerData.inventory[entry.slot] == entry and not EnableWeaponWheel and not invOpen then useSlot(entry.slot) end
    end)
    return true
  end,
  refillMagazine = function(entry)
    if not Magazines then return false end
    return Magazines.fill(entry.slot, entry.metadata.specialAmmo or 'standard', Magazines.selection(entry))
  end,
  openPouch = function(entry)
    local id = entry.metadata.container
    if type(id) ~= 'string' then return false end
    if currentInventory.id == id then return true end
    return switchWindow('container', entry.slot, id)
  end,
  usePouch = function(pouch, item)
    local definition = Items[item.name]
    if not definition or not definition.consume or definition.weapon or definition.ammo or definition.component or
        definition.tint or item.metadata.container or (currentWeapon and not definition.allowArmed) then
      return lib.notify({ type = 'error', description = locale('cannot_use', item.label or item.name) })
    end

    local data = table.clone(definition)
    data.slot, data.pockitPouch, data.pockitItem = item.slot, pouch, item
    if data.export then return data.export(data, item) end
    if data.client and data.client.event then return TriggerEvent(data.client.event, data, item) end
    return useItem(data)
  end,
}

local function registerStandaloneHotkeys()
  if equipment or not inventoryCommandsReady or standaloneHotkeysRegistered then return end
  standaloneHotkeysRegistered = true
  for i = 1, 5 do
    lib.addKeybind({
      name = ('hotkey%s'):format(i),
      description = locale('use_hotbar', i),
      defaultKey = tostring(i),
      onPressed = function()
        if equipment or invOpen or EnableWeaponWheel or not invHotkeys or IsNuiFocused() then return end
        if IsInventoryGridOnlyUi() then
          if client.uiLoaded then SendNUIMessage({ action = 'pockitGrid:useQuickKey', data = i }) end
          return
        end
        useSlot(i)
      end,
    })
  end
end

local function refreshMagazineControls()
  if not Magazines then return end
  Magazines.setEquipmentAvailable(equipment ~= nil)
  if not client.uiLoaded then return end
  local itemData = {}
  for name, item in pairs(Items) do
    if Magazines.isMagazine(name) then itemData[name] = inventoryItemData(item, item.count) end
  end
  SendNUIMessage({ action = 'pockitInventory:addItemDefinitions', data = itemData })
end

function client.configureEquipment(factory)
  if factory then assert(type(IsRawKeyDown) == 'function', 'Equipment requires raw keyboard input') end
  local nextEquipment = factory and factory(equipmentContext) or nil
  if nextEquipment then
    assert(type(nextEquipment.slots) == 'table', 'Invalid Equipment slots')
    for _, name in ipairs({
      'ready', 'set', 'bindHand', 'refill', 'openPouch', 'showFigure', 'refreshSlots', 'cancel',
    }) do
      assert(type(nextEquipment[name]) == 'function', ('Missing Equipment function %s'):format(name))
    end
  end

  if equipment then equipment.cancel() end
  if akimbo then akimbo.stop() end
  equipment = nextEquipment
  if equipment and currentWeapon then
    local mark = currentWeapon.metadata.pockitEquipment
    local slot = type(mark) == 'table' and equipment.slots[mark.id]
    if not slot or slot.kind ~= 'hand' then currentWeapon = Weapon.Disarm(currentWeapon, true) end
  end
  registerStandaloneHotkeys()
  refreshMagazineControls()
end

if AimrkAkimbo then
  akimbo = AimrkAkimbo({
    getItem = function(name) return Items[name] end,
    canStay = function(ownReloadProgress)
      return equipment and PlayerData.loaded and not PlayerData.dead and not IsPedFatallyInjured(cache.ped)
        and client.player:get('canUseWeapons') and not invOpen and (not invBusy or ownReloadProgress) and not usingItem
        and not EnableWeaponWheel and not IsNuiFocused() and not IsPauseMenuActive()
    end,
    canDraw = function() return not lib.progressActive() and (not currentWeapon or currentWeapon.timer == 0) end,
    holster = function()
      if currentWeapon then currentWeapon = Weapon.Disarm(currentWeapon, true) end
    end,
  })
end

lib.onCache('ped', function(ped)
  if equipment then equipment.showFigure(ped) end
end)

AddEventHandler('ox_inventory:updateInventory', function()
  if equipment then equipment.refreshSlots() end
end)

for action, name in pairs({
  pockitEquipmentReady = 'ready',
  pockitEquipmentSet = 'set',
  pockitEquipmentBindHand = 'bindHand',
  pockitEquipmentDrawAkimbo = 'drawAkimbo',
  pockitEquipmentRefill = 'refill',
  pockitEquipmentOpenPouch = 'openPouch',
}) do
  RegisterNUICallback(action, function(data, cb)
    if not equipment or type(equipment[name]) ~= 'function' then return cb(false) end
    equipment[name](data, cb)
  end)
end

---@type function?
local function registerCommands()
	if client.enablestealcommand then
		RegisterCommand('steal', openNearbyInventory, false)
	end

	local function openGlovebox(vehicle)
		if not IsPedInAnyVehicle(playerPed, false) or not NetworkGetEntityIsNetworked(vehicle) then return end

		if IsEntityDead(vehicle) then return end

		local vehicleHash = GetEntityModel(vehicle)
		local vehicleClass = GetVehicleClass(vehicle)
		local checkVehicle = Vehicles.Storage[vehicleHash]

		-- No storage or no glovebox
		if (checkVehicle == 0 or checkVehicle == 2) or (not Vehicles.glovebox[vehicleClass] and not Vehicles.glovebox.models[vehicleHash]) then return end

		local isOpen = client.openInventory('glovebox', { netid = NetworkGetNetworkIdFromEntity(vehicle) })

		if isOpen then
			currentInventory.entity = vehicle
		end
	end

	local primary = lib.addKeybind({
		name = 'inv',
		description = locale('open_player_inventory'),
		defaultKey = client.keys[1],
		onPressed = function()
			if invOpen then
				return client.closeInventory()
			end

			local canOpenGlovebox = (not client.gloveboxseatrestriction and cache.vehicle) or (cache.vehicle and (cache.seat == -1 or cache.seat == 0))
			if canOpenGlovebox then
				return openGlovebox(cache.vehicle)
			end

			local closest = lib.points.getClosestPoint()

			if closest and closest.currentDistance < 1.2 and (not closest.instance or closest.instance == currentInstance) then
				if closest.inv == 'crafting' then
					return client.openInventory('crafting', { id = closest.id, index = closest.index })
				elseif closest.inv ~= 'license' and closest.inv ~= 'policeevidence' then
					return client.openInventory(closest.inv or 'drop', { id = closest.invId, type = closest.type })
				end
			end

			return client.openInventory()
		end
	})

	lib.addKeybind({
		name = 'inv2',
		description = locale('open_secondary_inventory'),
		defaultKey = client.keys[2],
		onPressed = function(self)
            if primary:getCurrentKey() == self:getCurrentKey() then
                return warn(("secondary inventory keybind '%s' disabled (keybind cannot match primary inventory keybind)"):format(self:getCurrentKey()))
            end

			if invOpen then
				return client.closeInventory()
			end

			if invBusy or not canOpenInventory() then
				return lib.notify({ id = 'inventory_player_access', type = 'error', description = locale('inventory_player_access') })
			end

			if StashTarget then
				return client.openInventory('stash', StashTarget)
			end

			local canOpenGlovebox = (not client.gloveboxseatrestriction and cache.vehicle) or (cache.vehicle and (cache.seat == -1 or cache.seat == 0))
			if canOpenGlovebox then
				return openGlovebox(cache.vehicle)
			end

			local entity, entityType = Utils.Raycast(2|16)

			if not entity then return end

			if not shared.target and entityType == 3 then
				local model = GetEntityModel(entity)

				if Inventory.Dumpsters:includes(model) then
					return Inventory.OpenDumpster(entity)
				end
			end

			if entityType ~= 2 then return end

			Inventory.OpenTrunk(entity)
		end
	})

	lib.addKeybind({
		name = 'reloadweapon',
		description = locale('reload_weapon'),
		defaultKey = 'r',
		onPressed = function(self)
			if akimbo and akimbo.reload() then return end
			if not currentWeapon or EnableWeaponWheel or not canUseItem(true) then return end

			if Magazines and Magazines.supports(currentWeapon.name) and currentWeapon.metadata.durability > 0 then
        if invOpen or IsNuiFocused() or IsPauseMenuActive() then return end
        local weapon = currentWeapon
        return Magazines.press(weapon, function() return PlayerData.inventory end, function(weapon)
          return currentWeapon == weapon and not invOpen and not IsNuiFocused() and
            not IsPauseMenuActive() and canUseItem(true)
        end, function(silent, mode, entry) reloadFromInventory(weapon, silent, mode, entry) end)
      end

			if currentWeapon.ammo then
				if currentWeapon.metadata.durability > 0 then
					reloadLooseAmmo(currentWeapon)
				else
					lib.notify({ id = 'no_durability', type = 'error', description = locale('no_durability', currentWeapon.label) })
				end
			end
		end,
    onReleased = function()
      if Magazines then Magazines.release() end
    end,
	})

	lib.addKeybind({
		name = 'hotbar',
		description = locale('disable_hotbar'),
		defaultKey = client.keys[3],
		onPressed = function()
			if EnableWeaponWheel or not invHotkeys or IsNuiFocused() or lib.progressActive() then return end
			SendNUIMessage({ action = 'toggleHotbar' })
		end
	})

  inventoryCommandsReady = true
  registerStandaloneHotkeys()

	registerCommands = nil
end

function client.closeInventory()
	if not client.interval then return end

	if invOpen then
		invOpen = nil
		quickMoveHeld = false
		windowTextFocused = false
		SetNuiFocus(false, false)
		SetNuiFocusKeepInput(false)
		Utils.blurOut()
		closeTrunk()
		activeWindow = nil
		lastWindowState = nil
		nextWindowScan, nextStashScan = 0, 0
		rejectedDrop, retryDropAt = nil, 0
		SendNUIMessage({ action = 'closeInventory' })
		SetInterval(client.interval, 200)
		Wait(200)

		if invOpen ~= nil then return end

		TriggerServerEvent('ox_inventory:closeInventory')

		currentInventory = defaultInventory
		client.player:set('invOpen', false)
		defaultInventory.coords = nil
	end
end

RegisterNetEvent('ox_inventory:closeInventory', client.closeInventory)
exports('closeInventory', client.closeInventory)

---@param data updateSlot[]
---@param weight number
local function updateInventory(data, weight)
	local changes = {}
    ---@type table<string, number>
	local itemCount = {}

	for i = 1, #data do
		local v = data[i]

		if not v.inventory or v.inventory == cache.serverId then
			v.inventory = 'player'
			local item = v.item

			if currentWeapon?.slot == item?.slot then
                if item.metadata then
				    currentWeapon.metadata = item.metadata
				    TriggerEvent('ox_inventory:currentWeapon', currentWeapon)
                else
                    currentWeapon = Weapon.Disarm(currentWeapon, true)
                end
			end

			local curItem = PlayerData.inventory[item.slot]

			if curItem and curItem.name then
				itemCount[curItem.name] = (itemCount[curItem.name] or 0) - curItem.count
			end

			if item.count then
				itemCount[item.name] = (itemCount[item.name] or 0) + item.count
			end

			changes[item.slot] = item.count and item or false
			if not item.count then item.name = nil end
			PlayerData.inventory[item.slot] = item.name and item or nil
		end
	end

	SendNUIMessage({ action = 'refreshSlots', data = { items = data, itemCount = itemCount} })

    if weight ~= PlayerData.weight then client.setPlayerData('weight', weight) end

	for itemName, count in pairs(itemCount) do
		local item = Items(itemName)

        if item then
            item.count += count

            TriggerEvent('ox_inventory:itemCount', item.name, item.count)

            if count < 0 then
                if shared.framework == 'esx' then
                    TriggerEvent('esx:removeInventoryItem', item.name, item.count)
                end

                if item.client?.remove then
                    item.client.remove(item.count)
                end
            elseif count > 0 then
                if shared.framework == 'esx' then
                    TriggerEvent('esx:addInventoryItem', item.name, item.count)
                end

                if item.client?.add then
                    item.client.add(item.count)
                end
            end
        end
	end

	client.setPlayerData('inventory', PlayerData.inventory)
	TriggerEvent('ox_inventory:updateInventory', changes)
end

RegisterNetEvent('ox_inventory:updateSlots', function(items, weights)
	if source ~= '' and next(items) then updateInventory(items, weights) end
end)

RegisterNetEvent('ox_inventory:inventoryReturned', function(data)
	if source == '' then return end
	if currentWeapon then currentWeapon = Weapon.Disarm(currentWeapon) end

	lib.notify({ description = locale('items_returned') })
	client.closeInventory()

	local num, items = 0, {}

	for _, slotData in pairs(data[1]) do
		num += 1
		items[num] = { item = slotData, inventory = cache.serverId }
	end

	updateInventory(items, data[3])
end)

RegisterNetEvent('ox_inventory:inventoryConfiscated', function(message)
	if source == '' then return end
	if message then lib.notify({ description = locale('items_confiscated') }) end
	if currentWeapon then currentWeapon = Weapon.Disarm(currentWeapon) end

	client.closeInventory()

	local num, items = 0, {}

	for slot in pairs(PlayerData.inventory) do
		num += 1
		items[num] = { item = { slot = slot }, inventory = cache.serverId }
	end

	updateInventory(items, 0)
end)


---@param point CPoint
local function nearbyDrop(point)
	if not point.instance or point.instance == currentInstance then
        DrawMarker(client.dropmarker.type, point.coords.x, point.coords.y, point.coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, client.dropmarker.scale[1], client.dropmarker.scale[2], client.dropmarker.scale[3],
        ---@diagnostic disable-next-line: param-type-mismatch
        client.dropmarker.colour[1], client.dropmarker.colour[2], client.dropmarker.colour[3], 222, false, false, 0, true, false, false, false)
    end
end

---@param point CPoint
local function onEnterDrop(point)
	if not point.instance or point.instance == currentInstance and not point.entity then
		local model = point.model or client.dropmodel

        -- Prevent breaking inventory on invalid point.model instead use default client.dropmodel
        if not IsModelValid(model) and not IsModelInCdimage(model) then
            model = client.dropmodel
        end
		lib.requestModel(model)

		local entity = CreateObject(model, point.coords.x, point.coords.y, point.coords.z, false, true, true)

		SetModelAsNoLongerNeeded(model)
		PlaceObjectOnGroundProperly(entity)
		FreezeEntityPosition(entity, true)
		SetEntityCollision(entity, false, true)

		point.entity = entity
	end
end

local function onExitDrop(point)
	local entity = point.entity

	if entity then
		Utils.DeleteEntity(entity)
		point.entity = nil
	end
end

local function createDrop(dropId, data)
	local point = lib.points.new({
		coords = data.coords,
		distance = 16,
		invId = dropId,
		instance = data.instance,
		model = data.model
	})

	if point.model or client.dropprops then
		point.distance = 30
		point.onEnter = onEnterDrop
		point.onExit = onExitDrop
	else
		point.nearby = nearbyDrop
	end

	client.drops[dropId] = point
end

RegisterNetEvent('ox_inventory:createDrop', function(dropId, data, owner, slot)
	if client.drops then
		createDrop(dropId, data)
	end

	if owner == cache.serverId then
		if currentWeapon?.slot == slot then
			currentWeapon = Weapon.Disarm(currentWeapon)
		end

		if invOpen and not (storageWindow and activeWindow ~= nil) and #(GetEntityCoords(playerPed) - data.coords) <= 1 then
			if not cache.vehicle then
				client.openInventory('drop', dropId)
			else
				SendNUIMessage({
					action = 'setupInventory',
					data = { rightInventory = currentInventory }
				})
			end
		end
	end
end)

RegisterNetEvent('ox_inventory:removeDrop', function(dropId)
	if client.drops then
		local point = client.drops[dropId]

		if point then
			client.drops[dropId] = nil
			point:remove()

			if point.entity then Utils.DeleteEntity(point.entity) end
		end
	end
end)

---@type function?
local function setStateBagHandler(stateId)
	AddStateBagChangeHandler('invOpen', stateId, function(_, _, value)
		invOpen = value
    if not value then
        quickMoveHeld = false
        windowTextFocused = false
    end
	end)

	AddStateBagChangeHandler('invBusy', stateId, function(_, _, value)
		invBusy = value
	end)

    AddStateBagChangeHandler('canUseWeapons', stateId, function(_, _, value)
        if not value and currentWeapon then
            currentWeapon = Weapon.Disarm(currentWeapon)
        end
    end)

	AddStateBagChangeHandler('instance', stateId, function(_, _, value)
		currentInstance = value

		if client.drops then
			-- Iterate over known drops and remove any points in a different instance (ignoring no instance)
			for dropId, point in pairs(client.drops) do
				if point.instance then
					if point.instance ~= value then
						if point.entity then
							Utils.DeleteEntity(point.entity)
							point.entity = nil
						end

						point:remove()
					else
						-- Recreate the drop using data from the old point
						createDrop(dropId, point)
					end
				end
			end
		end
	end)

	AddStateBagChangeHandler('dead', stateId, function(_, _, value)
		Utils.WeaponWheel()
		PlayerData.dead = value
	end)

	AddStateBagChangeHandler('invHotkeys', stateId, function(_, _, value)
		invHotkeys = value
	end)

	setStateBagHandler = nil
end

RegisterNetEvent('txcl:heal', function()
    if source == '' then return end

    PlayerData.dead = false
end)

lib.onCache('seat', function(seat)
	if seat then
		local hasWeapon = GetCurrentPedVehicleWeapon(cache.ped)

		if hasWeapon then
			return Utils.WeaponWheel(true)
		end
	end

	Utils.WeaponWheel(false)
end)

lib.onCache('vehicle', function()
	if storageWindow and activeWindow ~= nil then
		nextWindowScan = 0
		return
	end
	if invOpen and (not currentInventory.entity or currentInventory.entity == cache.vehicle) then
		return client.closeInventory()
	end
end)

RegisterNetEvent('ox_inventory:setPlayerInventory', function(currentDrops, inventory, weight, player)
	if source == '' then return end

    ---@class PlayerData
    ---@field inventory table<number, SlotWithItem?>
    ---@field weight number
    ---@field groups table<string, number>
    windowTabs, nearbyStashes, manualWindows = {}, {}, {}
    activeWindow, lastWindowState = nil, nil
    nextWindowScan, nextStashScan = 0, 0
    rejectedDrop, retryDropAt = nil, 0
    currentInstance = LocalPlayer.state.instance
	PlayerData = player
	PlayerData.id = cache.playerId
	PlayerData.source = cache.serverId
    PlayerData.maxWeight = shared.playerweight

	setmetatable(PlayerData, {
		__index = function(self, key)
			if key == 'ped' then
				return PlayerPedId()
			end
		end
	})

	if setStateBagHandler then setStateBagHandler(('player:%s'):format(cache.serverId)) end

	for _, data in pairs(inventory) do
		local item = Items[data.name]

		if item then
			item.count += data.count
			local add = item.client?.add

			if add then
				add(item.count)
			end
		end
	end

	local phone = Items.phone

	if phone and phone.count < 1 then
		pcall(function()
			return exports.npwd:setPhoneDisabled(true)
		end)
	end

	client.setPlayerData('inventory', inventory)
	client.setPlayerData('weight', weight)
	currentWeapon = nil
	Weapon.ClearAll()

	local uiLocales = {}
	local locales = lib.getLocales()

	for k, v in pairs(locales) do
		if k:find('^ui_')then
			uiLocales[k] = v
		end
	end

	uiLocales['$'] = locales['$']
	uiLocales.ammo_type = locales.ammo_type

	client.drops = currentDrops

	for dropId, data in pairs(currentDrops) do
		createDrop(dropId, data)
	end

	local hasTextUi
	local uiOptions = { icon = 'fa-id-card' }

	---@param point CPoint
	local function nearbyLicense(point)
		---@diagnostic disable-next-line: param-type-mismatch
		DrawMarker(2, point.coords.x, point.coords.y, point.coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.3, 0.2, 0.15, 30, 150, 30, 222, false, false, 0, true, false, false, false)

		if point.isClosest and point.currentDistance < 1.2 then
			if not hasTextUi then
				hasTextUi = point
				lib.showTextUI(point.message, uiOptions)
			end

			if IsControlJustReleased(0, 38) then
				lib.callback('ox_inventory:buyLicense', 1000, function(success, message)
					if success ~= nil then
						lib.notify({
							id = message,
							type = success == false and 'error' or 'success',
							description = locale(message, locale('license', point.type:gsub("^%l", string.upper)))
						})
					end
				end, point.invId)
			end
		elseif hasTextUi == point then
			hasTextUi = false
			lib.hideTextUI()
		end
	end

	for id, data in pairs(lib.load('data.licenses') or {}) do
		lib.points.new({
			coords = data.coords,
			distance = 16,
			inv = 'license',
			type = data.name,
			price = data.price,
			invId = id,
			nearby = nearbyLicense,
			message = ('**%s**  \n%s'):format(locale('purchase_license', data.name), locale('interact_prompt', GetControlInstructionalButton(0, 38, true):sub(3)))
		})
	end

	while not client.uiLoaded do Wait(50) end

  function client.refreshInventoryUi()
    local gridOnly = IsInventoryGridOnlyUi()
    local itemData = {}
    for _, item in pairs(Items) do
      itemData[item.name] = inventoryItemData(item, 0)
    end
    for _, slot in pairs(PlayerData.inventory) do
      local definition = itemData[slot.name]
      if definition then definition.count = definition.count + slot.count end
    end

    local clothingImages = {}
    for kind, filename in pairs({
      inner = 'pokit_clothing_inner.png',
      pants = 'pokit_clothing_pants.png',
    }) do
      local path = 'lib/ox_inventory/web/images/' .. filename
      if LoadResourceFile(shared.resource, path) then
        clothingImages[kind] = ('https://cfx-nui-%s/%s'):format(shared.resource, path)
      end
    end

    SendNUIMessage({
      action = 'init',
      data = {
        locale = uiLocales,
        items = itemData,
        clothingImages = clothingImages,
        leftInventory = {
          id = gridOnly and cache.serverId or cache.playerId,
          type = gridOnly and 'player' or nil,
          slots = shared.playerslots,
          items = PlayerData.inventory,
          maxWeight = shared.playerweight,
        },
        imagepath = client.imagepath,
      },
    })
  end
  client.refreshInventoryUi()

	PlayerData.loaded = true

	if not client.disablesetupnotification then
		lib.notify({ description = locale('inventory_setup') })
	end

	Shops.refreshShops()
	Inventory.Stashes()
	Inventory.Evidence()

	if registerCommands then registerCommands() end

	TriggerEvent('ox_inventory:updateInventory', PlayerData.inventory)

	client.interval = SetInterval(function()
        local canSteal = canOpenTarget(playerPed)

        if canSteal ~= client.player:get('canSteal') then
            client.player:setr('canSteal', canSteal)
        end

		if invOpen == false then
			playerCoords = GetEntityCoords(playerPed)

			if currentWeapon and IsPedUsingActionMode(playerPed) then
				SetPedUsingActionMode(playerPed, false, -1, 'DEFAULT_ACTION')
			end

		elseif invOpen == true then
			if not canOpenInventory() then
				client.closeInventory()
			else
				playerCoords = GetEntityCoords(playerPed)

				if storageWindow and activeWindow ~= nil then
					refreshWindows(playerCoords)
				elseif not currentInventory.ignoreSecurityChecks then
                    local maxDistance = (currentInventory.distance or currentInventory.type == 'stash' and 4.8 or 1.8) + 0.2

					if currentInventory.type == 'otherplayer' then
						local id = GetPlayerFromServerId(currentInventory.id --[[@as number]])
						local ped = GetPlayerPed(id)
						local pedCoords = GetEntityCoords(ped)

						if not id or #(playerCoords - pedCoords) > maxDistance or (not client.hasGroup(shared.police) and not Player(currentInventory.id).state.canSteal) then
							client.closeInventory()
							lib.notify({ id = 'inventory_lost_access', type = 'error', description = locale('inventory_lost_access') })
						else
							TaskTurnPedToFaceCoord(playerPed, pedCoords.x, pedCoords.y, pedCoords.z, 50)
						end

					elseif currentInventory.coords and (#(playerCoords - currentInventory.coords) > maxDistance or canSteal) then
						client.closeInventory()
						lib.notify({ id = 'inventory_lost_access', type = 'error', description = locale('inventory_lost_access') })
					end
				end
			end
		end

		if client.parachute and GetPedParachuteState(playerPed) ~= -1 then
			Utils.DeleteEntity(client.parachute[1])
			client.parachute = false
		end

		if EnableWeaponWheel then return end

		local weaponHash = GetSelectedPedWeapon(playerPed)

		if currentWeapon then
			if weaponHash ~= currentWeapon.hash and currentWeapon.timer then
				local weaponCount = Items[currentWeapon.name]?.count

				if weaponCount > 0 then
					SetCurrentPedWeapon(playerPed, currentWeapon.hash, true)
					if not (Magazines and currentWeapon.metadata.pockitMagazine) then
						SetAmmoInClip(playerPed, currentWeapon.hash, currentWeapon.metadata.ammo)
					end
					SetPedCurrentWeaponVisible(playerPed, true, false, false, false)

					weaponHash = GetSelectedPedWeapon(playerPed)
				end

				if weaponHash ~= currentWeapon.hash then
                    lib.print.info(('%s was forcibly unequipped (caused by game behaviour or another resource)'):format(currentWeapon.name))
					currentWeapon = Weapon.Disarm(currentWeapon, true)
				end
			end
		elseif client.weaponmismatch and not client.ignoreweapons[weaponHash] then
			local weaponType = GetWeapontypeGroup(weaponHash)

			if weaponType ~= 0 and weaponType ~= `GROUP_UNARMED` then
				Weapon.Disarm(currentWeapon, true)
			end
		end
	end, 200)

	local playerId = cache.playerId
	local EnableKeys = client.enablekeys
	local DisablePlayerVehicleRewards = DisablePlayerVehicleRewards
	local DisableAllControlActions = DisableAllControlActions
	local HideHudAndRadarThisFrame = HideHudAndRadarThisFrame
	local EnableControlAction = EnableControlAction
	local DisablePlayerFiring = DisablePlayerFiring
	local HudWeaponWheelIgnoreSelection = HudWeaponWheelIgnoreSelection
	local DisableControlAction = DisableControlAction
	local IsPedShooting = IsPedShooting
	local IsControlJustReleased = IsControlJustReleased

	client.tick = SetInterval(function()
		DisablePlayerVehicleRewards(playerId)

		if invOpen then
			DisableAllControlActions(0)
			HideHudAndRadarThisFrame()

			if not quickMoveHeld and not windowTextFocused then
				for i = 1, #EnableKeys do
					EnableControlAction(0, EnableKeys[i], true)
				end
			end

			if not windowTextFocused and (storageWindow and activeWindow ~= nil or currentInventory.type == 'drop' or currentInventory.type == 'newdrop') then
				EnableControlAction(0, 30, true)
				EnableControlAction(0, 31, true)
				if storageWindow and activeWindow ~= nil and not quickMoveHeld then
					EnableControlAction(0, 22, true) -- INPUT_JUMP
				end
			end
		else
			if invBusy then
				DisableControlAction(0, 23, true)
				DisableControlAction(0, 36, true)
			end

			if usingItem or invOpen or IsPedCuffed(playerPed) then
				DisablePlayerFiring(playerId, true)
			end

			if not EnableWeaponWheel then
				HudWeaponWheelIgnoreSelection()
				DisableControlAction(0, 37, true)
			end

			if currentWeapon and currentWeapon.timer then
				DisableControlAction(0, 80, true)
				DisableControlAction(0, 140, true)
				if Magazines and Magazines.supports(currentWeapon.name) then DisableControlAction(0, 45, true) end

				if currentWeapon.metadata.durability <= 0 or not currentWeapon.timer then
					DisablePlayerFiring(playerId, true)
				elseif client.aimedfiring and not currentWeapon.melee and currentWeapon.group ~= `GROUP_PETROLCAN` and not IsPlayerFreeAiming(playerId) then
					DisablePlayerFiring(playerId, true)
				end

				local weaponAmmo = currentWeapon.metadata.ammo
				local magazine = Magazines and currentWeapon.metadata.pockitMagazine
				local reloading = currentWeapon.pockitReloadPending ~= nil

				if not reloading and not invBusy and currentWeapon.timer ~= 0 and currentWeapon.timer < GetGameTimer() then
					currentWeapon.timer = 0

					if weaponAmmo then
						if magazine then weaponAmmo = Magazines.loadedRounds(currentWeapon) end
						TriggerServerEvent('ox_inventory:updateWeapon', 'ammo', weaponAmmo, false, nil, magazine and magazine.revision)

						if client.autoreload and currentWeapon.ammo and
							(magazine and weaponAmmo or GetAmmoInPedWeapon(playerPed, currentWeapon.hash)) == 0 then
							local weapon = currentWeapon
							CreateThread(function() reloadFromInventory(weapon, true) end)
						end

					elseif currentWeapon.metadata.durability then
						TriggerServerEvent('ox_inventory:updateWeapon', 'melee', currentWeapon.melee)
						currentWeapon.melee = 0
					end
				elseif not reloading and weaponAmmo then
					if IsPedShooting(playerPed) then
						local currentAmmo
						local durabilityDrain = Items[currentWeapon.name].durability

						if currentWeapon.group == `GROUP_PETROLCAN` or currentWeapon.group == `GROUP_FIREEXTINGUISHER` then
							currentAmmo = weaponAmmo - durabilityDrain < 0 and 0 or weaponAmmo - durabilityDrain
							currentWeapon.metadata.durability = currentAmmo
							currentWeapon.metadata.ammo = (weaponAmmo < currentAmmo) and 0 or currentAmmo

							if currentAmmo <= 0 then
								SetPedInfiniteAmmo(playerPed, false, currentWeapon.hash)
							end
						else
							currentAmmo = magazine and Magazines.loadedRounds(currentWeapon) or GetAmmoInPedWeapon(playerPed, currentWeapon.hash)

							if currentAmmo < weaponAmmo then
								currentAmmo = (weaponAmmo < currentAmmo) and 0 or currentAmmo
								currentWeapon.metadata.ammo = currentAmmo
								currentWeapon.metadata.durability = currentWeapon.metadata.durability - (durabilityDrain * math.abs((weaponAmmo or 0.1) - currentAmmo))
							end
						end

						if currentAmmo <= 0 then
							if cache.vehicle then
								TaskSwapWeapon(playerPed, true)
							end

							currentWeapon.timer = GetGameTimer() + 200
						else currentWeapon.timer = GetGameTimer() + (GetWeaponTimeBetweenShots(currentWeapon.hash) * 1000) + 100 end
					end
				elseif currentWeapon.throwable then
					if not invBusy and IsControlPressed(0, 24) then
						invBusy = 1

						CreateThread(function()
							local weapon = currentWeapon

							while currentWeapon and (not IsPedWeaponReadyToShoot(cache.ped) or IsDisabledControlPressed(0, 24)) and GetSelectedPedWeapon(playerPed) == weapon.hash do
								Wait(0)
							end

							if GetSelectedPedWeapon(playerPed) == weapon.hash then Wait(700) end

							while IsPedPlantingBomb(playerPed) do Wait(0) end

							TriggerServerEvent('ox_inventory:updateWeapon', 'throw', nil, weapon.slot)
							client.player:setr('invBusy', false)

							currentWeapon = nil

							RemoveWeaponFromPed(playerPed, weapon.hash)
							TriggerEvent('ox_inventory:currentWeapon')
						end)
					end
				elseif currentWeapon.melee and IsControlJustReleased(0, 24) and IsPedPerformingMeleeAction(playerPed) then
					currentWeapon.melee += 1
					currentWeapon.timer = GetGameTimer() + 200
				end
			end
		end
	end)

	client.player:setr('invBusy', false)
	client.player:set('invOpen', false)
	client.player:set('invHotkeys', true)
	client.player:set('canUseWeapons', true)
	collectgarbage('collect')
end)

AddEventHandler('onResourceStop', function(resourceName)
	if shared.resource == resourceName then
		client.onLogout()
	end
end)

RegisterNetEvent('ox_inventory:viewInventory', function(left, right)
	if source == '' or not waitForInventoryUi() then return end

	client.player:set('invOpen', true)
	SetInterval(client.interval, 100)
	SetNuiFocus(true, true)
	SetNuiFocusKeepInput(not windowTextFocused)
	closeTrunk()

	if client.screenblur then Utils.blurIn() end

	currentInventory = right or defaultInventory
	currentInventory.ignoreSecurityChecks = true
    currentInventory.type = 'inspect'
	activeWindow = nil
	publishWindow()
	left.items = PlayerData.inventory
	left.groups = PlayerData.groups

	SendNUIMessage({
		action = 'setupInventory',
		data = {
			leftInventory = left,
			rightInventory = currentInventory
		}
	})
end)

RegisterNUICallback('getItemData', function(itemName, cb)
	cb(Items[itemName])
end)

RegisterNUICallback('pockitQuickMoveHeld', function(data, cb)
  if invOpen and type(data) == 'table' and type(data.held) == 'boolean' then
    quickMoveHeld = data.held
  end
  cb(1)
end)

do
  RegisterNUICallback('pockitStorageWindowBankBalance', function(_, cb)
    if not storageWindow or invOpen ~= true or shared.framework ~= 'qbx' or GetResourceState('qbx_core') ~= 'started' then
      return cb({})
    end
    local player = exports.qbx_core:GetPlayerData()
    cb({ bank = player and player.money and player.money.bank })
  end)

  RegisterNetEvent('QBCore:Player:SetPlayerData', function(data)
    if source ~= 65535 or shared.framework ~= 'qbx' or not storageWindow or invOpen ~= true then return end
    local balance = data and data.money and data.money.bank
    if type(balance) == 'number' then SendNUIMessage({ action = 'pockitStorageWindow:bankBalance', data = balance }) end
  end)

  RegisterNUICallback('pockitStorageWindowShowcase', function(data, cb)
    if not storageWindow or type(data) ~= 'table' then return cb(false) end
    if not data.slot then
      TriggerEvent('ptech_pokit_window:showcaseSelection')
      return cb(true)
    end
    if invOpen ~= true or type(data.slot) ~= 'number' or data.slot < 1 or data.slot % 1 ~= 0 then return cb(false) end
    local item = PlayerData.inventory[data.slot]
    if not item or item.name ~= data.name then return cb(false) end
    TriggerEvent('ptech_pokit_window:showcaseSelection', data.slot, item.name)
    cb(true)
  end)

  RegisterNUICallback('pockitStorageWindowTextFocus', function(data, cb)
    if storageWindow and invOpen and type(data) == 'table' and type(data.focused) == 'boolean' then
      windowTextFocused = data.focused
      SetNuiFocusKeepInput(not windowTextFocused)
    end
    cb(true)
  end)

  RegisterNUICallback('pockitStorageWindowRenameCatalog', function(data, cb)
    if not storageWindow or not invOpen or type(data) ~= 'table' then return cb(false) end
    cb(lib.callback.await('pockitStorageWindow:renameCatalog', 500, data) or false)
  end)

  RegisterNUICallback('pockitStorageWindowAdminAccess', function(_, cb)
    if not storageWindow then return cb(false) end
    local ok, allowed = pcall(lib.callback.await, 'pockitStorageWindow:adminAccess', false)
    if not ok then return cb({}) end
    cb(allowed == true)
  end)

  RegisterNUICallback('pockitStorageWindowCatalog', function(_, cb)
    if not storageWindow then return cb(false) end
    local catalog = lib.callback.await('pockitStorageWindow:catalog', 500)
    if type(catalog) ~= 'table' then return cb(false) end
    for _, entry in ipairs(catalog) do
      local item = Items(entry.name)
      entry.image = (item and item.client and item.client.image) or ('%s/%s.png'):format(client.imagepath, entry.name)
      entry.originalImage = item and item.client and item.client.originalImage
    end
    cb(catalog)
  end)

  local function mutateLibrary(callback, data, cb)
    if not storageWindow or not invOpen or invBusy or openingWindow or swapActive or usingItem then return cb({ ok = false }) end
    swapActive = true
    local ok, result = pcall(lib.callback.await, callback, false, data)
    swapActive = false
    cb(ok and result or { ok = false })
  end

  RegisterNUICallback('pockitStorageWindowSaveItemDescription', function(data, cb)
    mutateLibrary('pockitStorageWindow:saveItemDescription', data, cb)
  end)

  RegisterNUICallback('pockitStorageWindowGrant', function(data, cb)
    mutateLibrary('pockitStorageWindow:grant', data, cb)
  end)

  RegisterNUICallback('pockitStorageWindowRemove', function(data, cb)
    mutateLibrary('pockitStorageWindow:remove', data, cb)
  end)

  RegisterNUICallback('pockitStorageWindowRecover', function(data, cb)
    mutateLibrary('pockitStorageWindow:recover', data, cb)
  end)

  local regenSession
  RegisterNUICallback('pockitStorageWindowRegenState', function(_, cb)
    cb(regenSession ~= nil)
  end)

  RegisterNetEvent('pockitStorageWindow:regen', function(enabled)
    if source ~= 65535 or type(enabled) ~= 'boolean' or enabled == (regenSession ~= nil) then return end
    local session = enabled and {} or nil
    regenSession = session
    SendNUIMessage({ action = 'pockitStorageWindow:regenState', data = enabled })
    if not session then return end

    while regenSession == session do
      Wait(1000)
      if regenSession ~= session then break end
      local ped = playerPed
      local deathState = LocalPlayer.state['qbx_medical:deathState']
      if storageWindow and PlayerData.loaded and not PlayerData.dead and ped and ped ~= 0 and
          not IsPedFatallyInjured(ped) and (not deathState or deathState == 1) then
        local health, maximum = GetEntityHealth(ped), GetEntityMaxHealth(ped)
        if health > 0 and health < maximum then SetEntityHealth(ped, math.min(health + 10, maximum)) end
      end
    end
  end)

  RegisterNUICallback('pockitStorageWindowMoveAll', function(data, cb)
    if not storageWindow or not invOpen or activeWindow == nil or invBusy or openingWindow or swapActive or usingItem or
        type(data) ~= 'table' or data.windowId ~= (currentInventory.id or cache.serverId) or
        (data.direction ~= 'toLeft' and data.direction ~= 'toRight') then return cb(false) end
    if currentInventory == defaultInventory and
        (data.direction == 'toLeft' or cache.vehicle or IsPedFalling(playerPed) or IsEntityInWater(playerPed)) then return cb(false) end
    swapActive = true
    local ok, result = pcall(lib.callback.await, 'pockitStorageWindow:moveAll', false, data.windowId, data.direction)
    swapActive = false
    cb(ok and result or false)
  end)
end

do
  local settingsKey = 'pockit:grid:itemSettings'
  local function applyGridSettings(settings)
    if not StorageWeaponRules or type(settings) ~= 'table' or type(settings.items) ~= 'table' then return end
    for name, value in pairs(settings.items) do
      local item = Items(name)
      if item then StorageWeaponRules.applySettings(item, value) end
    end
    SendNUIMessage({ action = 'pockitGrid:settingsChanged', data = settings.revision })
  end

  AddStateBagChangeHandler(settingsKey, 'global', function(_, _, settings)
    applyGridSettings(settings)
  end)
  applyGridSettings(GlobalState[settingsKey])
  RegisterNetEvent('pockit:grid:layoutSaved', function(kind, id, owner, layout)
    if not StorageWeaponRules or source ~= 65535 then return end
    SendNUIMessage({ action = 'pockitGrid:layoutSaved', data = { type = kind, id = id, owner = owner, layout = layout } })
  end)
  AddEventHandler('ptech_pokit_core:applyGridSettings', function(items)
    local settings = GlobalState[settingsKey]
    if not StorageWeaponRules or not settings then return end
    for name, item in pairs(items) do
      if settings.items[name] then StorageWeaponRules.applySettings(item, settings.items[name]) end
    end
  end)

  local function callGrid(name, data)
    if not StorageWeaponRules then return false end
    local ok, result = pcall(lib.callback.await, name, false, data)
    return ok and result or false
  end

  RegisterNUICallback('pockitGridItemSettings', function(data, cb)
    if not storageWindow or not invOpen or type(data) ~= 'table' then return cb(false) end
    cb(callGrid('pockit:grid:itemSettings', data.name))
  end)

  RegisterNUICallback('pockitGridSaveItemSettings', function(data, cb)
    if not storageWindow or not invOpen or type(data) ~= 'table' then return cb({ ok = false }) end
    cb(callGrid('pockit:grid:saveItemSettings', data) or { ok = false })
  end)

  RegisterNUICallback('pockitStorageWindowMoveGroup', function(data, cb)
    if not StorageWeaponRules or not storageWindow or not invOpen or invBusy or openingWindow or swapActive or usingItem or currentInventory.ignoreSecurityChecks then
      return cb(false)
    end
    swapActive = true
    local ok, result = pcall(lib.callback.await, 'pockitStorageWindow:moveGroup', false, data)
    swapActive = false
    cb(ok and result == true)
  end)

  RegisterNUICallback('pockitGridLayout', function(data, cb)
    local rules = StorageWeaponRules
    if not rules or type(data) ~= 'table' or type(data.slots) ~= 'number' or data.slots < 1 or data.slots % 1 ~= 0
        or type(data.items) ~= 'table' then return cb(false) end
    local items = {}
    local isPlayer = data.type == 'player' and (data.id == cache.serverId or data.id == cache.playerId)
    local equipmentRules = isPlayer and StorageEquipmentRules
    local ammoRows = equipmentRules and equipmentRules.ammoRows(PlayerData.inventory)
    for _, entry in ipairs(data.items) do
      if type(entry) == 'table' and type(entry.slot) == 'number'
          and entry.slot >= 1 and entry.slot <= data.slots and entry.slot % 1 == 0
          and type(entry.name) == 'string' then
        local actual = equipmentRules and PlayerData.inventory and PlayerData.inventory[entry.slot]
        local mark = actual and actual.name == entry.name and actual.metadata and actual.metadata.pockitEquipment
        items[entry.slot] = { name = entry.name, reserved = type(mark) == 'table' and equipmentRules.reserves(mark.id, ammoRows) }
      end
    end
    local ok, layout = pcall(rules.layout, data.slots, items, Items, function(entry) return entry.reserved end)
    if not ok then return cb(false) end
    if layout then
      layout.settingsVersion = GlobalState[settingsKey]?.revision or 0
      if data.restorePlayerLayout == true and PlayerData.loaded then
        layout.savedPlayerLayout = callGrid('pockit:grid:loadPlayerLayout', { type = data.type, id = data.id })
      end
    end
    cb(rules == StorageWeaponRules and layout or false)
  end)

  RegisterNUICallback('pockitGridUseQuickKey', function(data, cb)
    if not IsInventoryGridOnlyUi() or not client.uiLoaded or not PlayerData.loaded or invOpen or
        EnableWeaponWheel or not invHotkeys or IsNuiFocused() or type(data) ~= 'table' or
        type(data.slot) ~= 'number' then return cb(false) end

    local item = PlayerData.inventory[data.slot]
    if not item or item.name ~= data.name then return cb(false) end
    cb(true)
    useSlot(data.slot)
  end)

  RegisterNUICallback('pockitGridSavePlayerLayout', function(snapshot, cb)
    if not PlayerData.loaded or type(snapshot) ~= 'table' then return cb(false) end
    cb(callGrid('pockit:grid:savePlayerLayout', snapshot))
  end)
end

RegisterNUICallback('removeComponent', function(data, cb)
	cb(1)

	local owner = Magazines and PlayerData.inventory[data.slot]
	if owner and owner.metadata.pockitMagazine and Magazines.isLegacyClip(data.component) then return end

	if not currentWeapon then
		return TriggerServerEvent('ox_inventory:updateWeapon', 'component', data)
	end

	if data.slot ~= currentWeapon.slot then
		return lib.notify({ id = 'weapon_hand_wrong', type = 'error', description = locale('weapon_hand_wrong') })
	end

	local itemSlot = PlayerData.inventory[currentWeapon.slot]

    if not itemSlot then return end

	for _, component in pairs(Items[data.component].client.component) do
		if HasPedGotWeaponComponent(playerPed, currentWeapon.hash, component) then
			for k, v in pairs(itemSlot.metadata.components) do
				if v == data.component then
					local success = lib.callback.await('ox_inventory:updateWeapon', false, 'component', k)

					if success then
						RemoveWeaponComponentFromPed(playerPed, currentWeapon.hash, component)
						TriggerEvent('ox_inventory:updateWeaponComponent', 'removed', component, data.component)
					end

					break
				end
			end
		end
	end
end)

RegisterNUICallback('removeAmmo', function(slot, cb)
	cb(1)
	local slotData = PlayerData.inventory[slot]

	if usingItem or not slotData or not slotData.metadata.ammo or slotData.metadata.ammo == 0 then
		return
	end

	if Magazines and slotData.metadata.pockitMagazine then
		return lib.notify({ type = 'inform', description = '装着中のマガジンはリロードで交換できます' })
	end

	local success = lib.callback.await('ox_inventory:removeAmmoFromWeapon', false, slot)

	if success and slot == currentWeapon?.slot then
		SetPedAmmo(playerPed, currentWeapon.hash, 0)
	end
end)

RegisterNUICallback('useItem', function(slot, cb)
	useSlot(slot --[[@as number]])
	cb(1)
end)

local function giveItemToTarget(serverId, slotId, count)
    if type(slotId) ~= 'number' then return TypeError('slotId', 'number', type(slotId)) end
    if count and type(count) ~= 'number' then return TypeError('count', 'number', type(count)) end

    if slotId == currentWeapon?.slot then
        currentWeapon = Weapon.Disarm(currentWeapon)
    end

    Utils.PlayAnim(0, 'mp_common', 'givetake1_a', 1.0, 1.0, 2000, 50, 0.0, 0, 0, 0)

    local notification = lib.callback.await('ox_inventory:giveItem', false, slotId, serverId, count or 0)

    if notification then
        lib.notify({ type = 'error', description = locale(table.unpack(notification)) })
    end
end

exports('giveItemToTarget', giveItemToTarget)

local function isGiveTargetValid(ped, coords)
    if cache.vehicle and GetVehiclePedIsIn(ped, false) == cache.vehicle then
        return true
    end

    local entity = Utils.Raycast(1|4|8|16, coords + vec3(0, 0, 0.5), 0.2)

    return entity == ped and IsEntityVisible(ped)
end

RegisterNUICallback('giveItem', function(data, cb)
	cb(1)

    if usingItem then return end

	if client.giveplayerlist then
		local coords = cache.vehicle and GetWorldPositionOfEntityBone(playerPed, 0) or GetEntityCoords(playerPed)

		local nearbyPlayers = lib.getNearbyPlayers(coords, 3.0)
        local nearbyCount = #nearbyPlayers

		if nearbyCount == 0 then return end

        if nearbyCount == 1 then
			local option = nearbyPlayers[1]

            if not isGiveTargetValid(option.ped, option.coords) then return end

            return giveItemToTarget(GetPlayerServerId(option.id), data.slot, data.count)
        end

        local giveList, n = {}, 0

		for i = 1, #nearbyPlayers do
			local option = nearbyPlayers[i]

            if isGiveTargetValid(option.ped, option.coords) then
				option.id = GetPlayerServerId(option.id)
				local playerName = Utils.getPlayerName(option.id)
                ---@diagnostic disable-next-line: inject-field
				option.label = playerName
				n += 1
				giveList[n] = option
			end
		end

        if n == 0 then return end

		lib.registerMenu({
			id = 'ox_inventory:givePlayerList',
			title = 'Give item',
			options = giveList,
		}, function(selected)
            giveItemToTarget(giveList[selected].id, data.slot, data.count)
        end)

		return lib.showMenu('ox_inventory:givePlayerList')
	end

    if cache.vehicle then
		local seats = GetVehicleMaxNumberOfPassengers(cache.vehicle) - 1

		if seats >= 0 then
			local passenger = GetPedInVehicleSeat(cache.vehicle, cache.seat - 2 * (cache.seat % 2) + 1)

			if passenger ~= 0 and IsEntityVisible(passenger) then
                return giveItemToTarget(GetPlayerServerId(NetworkGetPlayerIndexFromPed(passenger)), data.slot, data.count)
			end
		end

        return
	end

    local entity = Utils.Raycast(1|2|4|8|16, GetOffsetFromEntityInWorldCoords(cache.ped, 0.0, 3.0, 0.5), 0.2)

    if entity and IsPedAPlayer(entity) and IsEntityVisible(entity) and #(GetEntityCoords(playerPed, true) - GetEntityCoords(entity, true)) < 3.0 then
        return giveItemToTarget(GetPlayerServerId(NetworkGetPlayerIndexFromPed(entity)), data.slot, data.count)
    end
end)

RegisterNUICallback('useButton', function(data, cb)
	useButton(data.id, data.slot)
	cb(1)
end)

RegisterNUICallback('exit', function(_, cb)
	client.closeInventory()
	cb(1)
end)

lib.callback.register('ox_inventory:startCrafting', function(id, recipe)
	recipe = CraftingBenches[id].items[recipe]

	return lib.progressCircle({
		label = locale('crafting_item', recipe.metadata?.label or Items[recipe.name].label),
		duration = recipe.duration or 3000,
		canCancel = true,
		disable = {
			move = true,
			combat = true,
		},
		anim = {
			dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
			clip = 'machinic_loop_mechandplayer',
		}
	})
end)

---Synchronise and validate all item movement between the NUI and server.
RegisterNUICallback('swapItems', function(data, cb)
    if swapActive or switchingWindow or not invOpen or invBusy or usingItem then return cb(false) end

    swapActive = true

	if data.toType == 'newdrop' then
		if cache.vehicle or IsPedFalling(playerPed) then
			swapActive = false
			return cb(false)
		end

		local coords = GetEntityCoords(playerPed)

		if IsEntityInWater(playerPed) then
			local destination = vec3(coords.x, coords.y, -200)
			local handle = StartShapeTestLosProbe(coords.x, coords.y, coords.z, destination.x, destination.y, destination.z, 511, cache.ped, 4)

			while true do
				Wait(0)
				local retval, hit, endCoords = GetShapeTestResult(handle)

				if retval ~= 1 then
					if not hit then return end

					data.coords = vec3(endCoords.x, endCoords.y, endCoords.z + 1.0)

					break
				end
			end
		else
			data.coords = coords
		end
    end

	if currentInstance then
		data.instance = currentInstance
	end

	if currentWeapon and data.fromType ~= data.toType then
		if (data.fromType == 'player' and data.fromSlot == currentWeapon.slot) or (data.toType == 'player' and data.toSlot == currentWeapon.slot) then
			currentWeapon = Weapon.Disarm(currentWeapon, true)
		end
	end

	local success, response, weaponSlot, movedCount = lib.callback.await('ox_inventory:swapItems', false, data)
    swapActive = false

	cb(data.pokitQuick and { moved = movedCount or 0, weight = type(success) == 'number' and success or nil } or success or false)

	if success then
        if weaponSlot and currentWeapon then
            currentWeapon.slot = weaponSlot
        end

		if response then
			updateInventory(response.items, response.weight)
		end
	elseif response then
		if type(response) == 'table' then
			SendNUIMessage({ action = 'refreshSlots', data = { items = response } })
		elseif not data.pokitQuick then
			lib.notify({ type = 'error', description = locale(response) })
		end
	end
end)

RegisterNUICallback('buyItem', function(data, cb)
	---@type boolean, false | { [1]: number, [2]: SlotWithItem, [3]: SlotWithItem | false, [4]: number}, NotifyProps
	local response, data, message = lib.callback.await('ox_inventory:buyItem', 100, data)

	if data then
		updateInventory({
			{
				item = data[2],
				inventory = cache.serverId
			}
		}, data[4])

		if data[3] then
			SendNUIMessage({
				action = 'refreshSlots',
				data = {
					items = {
						{
							item = data[3],
							inventory = 'shop'
						}
					}
				}
			})
		end
	end

	if message then
		lib.notify(message)
	end

	cb(response)
end)

RegisterNUICallback('craftItem', function(data, cb)
	cb(true)

	local id, index = currentInventory.id, currentInventory.index

	for i = 1, data.count do
		local success, response = lib.callback.await('ox_inventory:craftItem', 200, id, index, data.fromSlot, data.toSlot)

		if not success then
			if response then lib.notify({ type = 'error', description = locale(response or 'cannot_perform') }) end
			break
		end
	end

	if currentInventory.type ~= 'crafting' then
		client.openInventory('crafting', { id = id, index = index })
	end
end)

lib.callback.register('ox_inventory:getVehicleData', function(netid)
	local entity = NetworkGetEntityFromNetworkId(netid)

	if entity then
		return GetEntityModel(entity), GetVehicleClass(entity)
	end
end)
