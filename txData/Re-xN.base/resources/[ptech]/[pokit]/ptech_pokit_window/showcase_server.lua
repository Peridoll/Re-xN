local stateKey = 'pokit:window:showcases'
local sessions = {}
local lastStart = {}

local function publish()
  local displayed = {}
  for id, session in pairs(sessions) do displayed[tostring(id)] = session.name end
  GlobalState[stateKey] = displayed
end

local function canShow(id, slot, name)
  if GetResourceState('ptech_pokit_core') ~= 'started' then return false end
  local core = exports.ptech_pokit_core
  local inventory = core:GetInventory(id)
  if not inventory or not inventory.player or not inventory.open or inventory.inspecting then return false end
  local item = core:GetSlot(id, slot)
  if not item or item.name ~= name or item.count < 1 then return false end

  local ped = GetPlayerPed(id)
  local deathState = Player(id).state['qbx_medical:deathState']
  return ped ~= 0 and GetEntityHealth(ped) > 0 and GetVehiclePedIsIn(ped, false) == 0 and
    (not deathState or deathState == 1)
end

local function stop(id)
  if not sessions[id] then return end
  sessions[id] = nil
  publish()
end

RegisterNetEvent('ptech_pokit_window:showcase', function(slot, name)
  local id = source
  if slot == nil then return stop(id) end
  if type(slot) ~= 'number' or slot < 1 or slot % 1 ~= 0 or type(name) ~= 'string' or #name > 100 then return end
  local now = GetGameTimer()
  if lastStart[id] and now - lastStart[id] < 180 then return end
  lastStart[id] = now
  if not canShow(id, slot, name) then return stop(id) end
  local previous = sessions[id]
  sessions[id] = { slot = slot, name = name }
  if not previous or previous.name ~= name then publish() end
end)

AddEventHandler('playerDropped', function()
  lastStart[source] = nil
  stop(source)
end)

AddEventHandler('onResourceStop', function(resource)
  if resource == GetCurrentResourceName() then GlobalState[stateKey] = nil end
end)

CreateThread(function()
  while true do
    Wait(500)
    local changed = false
    for id, session in pairs(sessions) do
      if not canShow(id, session.slot, session.name) then
        sessions[id] = nil
        changed = true
      end
    end
    if changed then publish() end
  end
end)
