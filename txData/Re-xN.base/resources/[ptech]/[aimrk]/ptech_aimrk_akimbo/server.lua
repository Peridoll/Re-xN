local Config = require 'aimrk.akimbo.config'
local resource = 'ptech_aimrk_akimbo'

return function(Inventory, Items, GetLocks)
  local sessions, nextId = {}, 0

  local function stop(source, id)
    local session = sessions[source]
    if not session or id and id ~= session.id then return end
    sessions[source] = nil
    if DoesEntityExist(session.ped) then Entity(session.ped).state:set(Config.stateKey, nil, true) end
    TriggerClientEvent('aimrk:akimbo:stopped', source, session.id)
  end

  local function playable(source, inv, ped)
    if GetResourceState(resource) ~= 'started' or not inv or not inv.player or
        not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0 or GetVehiclePedIsIn(ped, false) ~= 0 then return false end
    local state = Player(source).state
    if state.isDead or state.inLaststand or state.canUseWeapons == false then return false end
    if inv.weapon or inv.open or state.invBusy or state.invOpen then return false, 'transition' end
    return true
  end

  local function equippedPair(inv)
    local equipment = StorageEquipmentRules
    if not equipment then return end
    local left = equipment.find(inv.owner, inv.items, 'leftHand')
    local right = equipment.find(inv.owner, inv.items, 'rightHand')
    if not left or not right or left == right or left.count ~= 1 or right.count ~= 1 then return end
    local hands = {}
    for _, entry in ipairs({ left, right }) do
      local item = Items(entry.name)
      local profile = Config.profile(item)
      if not profile or equipment.hands(item) ~= 1 or entry.metadata.specialAmmo then return end
      hands[#hands + 1] = { entry = entry, item = item, profile = profile }
    end
    return hands
  end

  local function rounds(entry)
    return math.max(0, math.tointeger(entry.metadata.ammo or 0) or 0)
  end

  local function condition(entry)
    return (entry.metadata.durability or 0) > 0
  end

  local function capacity(hand)
    local entry, profile = hand.entry, hand.profile
    if profile.rechargeable then return 0 end
    if PockitMagazines and PockitMagazines.supports(entry.name) then
      local variant = PockitMagazines.installedVariant(entry.name, entry.metadata)
      local size = PockitMagazines.capacity(entry.name, variant)
      if size then return size end
    end
    local size = profile.standard
    for _, component in ipairs(entry.metadata.components or {}) do
      if component:find('at_clip_drum_', 1, true) == 1 then
        return profile.drum or size
      elseif component:find('at_clip_extended_', 1, true) == 1 then
        size = profile.extended or size
      end
    end
    return size
  end

  local function availableRounds(hand)
    return condition(hand.entry) and (hand.profile.rechargeable and 1 or rounds(hand.entry)) or 0
  end

  local function counts(session)
    return availableRounds(session.hands[1]), availableRounds(session.hands[2])
  end

  local function snapshot(session)
    local left, right = counts(session)
    return { id = session.id, left = left, right = right,
      leftCapacity = capacity(session.hands[1]), rightCapacity = capacity(session.hands[2]) }
  end

  local function validate(source, id)
    local session = sessions[source]
    if not session or session.id ~= id then return end
    local inv = Inventory(source)
    if session.inv == inv and session.ped == GetPlayerPed(source) and playable(source, inv, session.ped) then
      local hands = equippedPair(inv)
      if hands and hands[1].entry == session.hands[1].entry and hands[2].entry == session.hands[2].entry then return session end
    end
    stop(source, id)
  end

  local function slotLock(inv, slot)
    return ('inventory-%s:slot-%s'):format(inv.id, slot)
  end

  local function recordShot(session, hand)
    local inv = session.inv
    local entry = hand.entry
    local oldWeight = entry.weight
    Items.RecordWeaponShots(hand.item, entry.metadata, 1)
    if not hand.profile.rechargeable then entry.metadata.ammo = rounds(entry) - 1 end
    entry.weight = Inventory.SlotWeight(hand.item, entry)
    inv.weight = inv.weight + entry.weight - oldWeight
    inv.changed = true
  end

  local function sync(session, changes)
    if server.syncInventory then server.syncInventory(session.inv) end
    session.inv:syncSlotsWithPlayer(changes, session.inv.weight)
  end

  lib.callback.register('aimrk:akimbo:start', function(source, expectedLeft, expectedRight)
    local inv, ped = Inventory(source), GetPlayerPed(source)
    local ready, reason = playable(source, inv, ped)
    if reason == 'transition' or sessions[source] then return { wait = true } end
    if not ready then return end
    local hands = equippedPair(inv)
    if not hands or hands[1].item.name ~= expectedLeft or hands[2].item.name ~= expectedRight or
        not (condition(hands[1].entry) or condition(hands[2].entry)) then return end
    nextId = nextId + 1
    local session = { id = nextId, inv = inv, ped = ped, hands = hands,
      nextHand = 1, readyAt = 0, handReady = { 0, 0 }, lastSequence = 0, reloadId = 0 }
    sessions[source] = session
    Entity(ped).state:set(Config.stateKey, { expectedLeft, expectedRight }, true)
    return snapshot(session)
  end)

  RegisterNetEvent('aimrk:akimbo:stop', function(id)
    if type(id) == 'number' then stop(source, id) end
  end)

  RegisterNetEvent('aimrk:akimbo:fire', function(id, sequence, heldOnly)
    local source = source
    local session = validate(source, id)
    if not session or type(sequence) ~= 'number' or math.tointeger(sequence) ~= sequence or
        sequence <= session.lastSequence or session.reloadAt then return end
    session.lastSequence = sequence
    local now = GetGameTimer()
    if now + 7 < session.readyAt then return end
    local left, right = counts(session)
    local leftProfile, rightProfile = session.hands[1].profile, session.hands[2].profile
    local available = { left > 0 and (not heldOnly or leftProfile.automatic), right > 0 and (not heldOnly or rightProfile.automatic) }
    local index = session.nextHand
    if not available[index] or now + 7 < session.handReady[index] then index = 3 - index end
    if not available[index] or now + 7 < session.handReady[index] then return end
    local hand = session.hands[index]
    local lock <close> = GetLocks({ slotLock(session.inv, hand.entry.slot) })
    if not lock then return end

    local spacing = Config.shotSpacing(leftProfile, rightProfile, available[1], available[2])
    session.readyAt = math.max(now, session.readyAt) + spacing
    session.handReady[index] = math.max(now, session.handReady[index]) + hand.profile.interval
    session.nextHand = 3 - index
    recordShot(session, hand)
    sync(session, { { item = hand.entry } })
    left, right = counts(session)
    TriggerClientEvent('aimrk:akimbo:shot', source, id, sequence, index, left, right)
  end)

  lib.callback.register('aimrk:akimbo:beginReload', function(source, id)
    local session = validate(source, id)
    if not session or session.reloadAt then return end
    session.reloadId = session.reloadId + 1
    session.reloadAt = GetGameTimer() + Config.reloadMs
    return session.reloadId
  end)

  RegisterNetEvent('aimrk:akimbo:cancelReload', function(id, reloadId)
    local session = validate(source, id)
    if session and session.reloadId == reloadId then session.reloadAt = nil end
  end)

  lib.callback.register('aimrk:akimbo:finishReload', function(source, id, reloadId)
    local session = validate(source, id)
    if not session or session.reloadId ~= reloadId or not session.reloadAt then return end
    local remaining = session.reloadAt - GetGameTimer()
    if remaining > 0 then return { wait = remaining } end
    session.reloadAt = nil
    if not PockitMagazines then return { error = 'unavailable' } end
    local left, right, failure = PockitMagazines.swapAkimbo(session.inv, session.hands)
    if not left then return { error = failure or 'no_spare' } end
    session.hands[1].entry, session.hands[2].entry = left, right
    return snapshot(session)
  end)

  AddEventHandler('playerDropped', function() stop(source) end)
  AddEventHandler('onResourceStop', function(name)
    if name ~= resource and name ~= GetCurrentResourceName() then return end
    for source in pairs(sessions) do stop(source) end
  end)

  CreateThread(function()
    while true do
      Wait(500)
      for source, session in pairs(sessions) do
        if validate(source, session.id) and session.reloadAt and GetGameTimer() - session.reloadAt > 5000 then
          session.reloadAt = nil
        end
      end
    end
  end)
end
