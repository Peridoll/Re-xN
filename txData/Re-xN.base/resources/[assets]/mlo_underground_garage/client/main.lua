-- Underground Mechanic (Rex Studio) - native vanilla garage doors (v1.4.3)
-- Registers both prop_gar_door_01 bay doors in GTA V's native door system so they behave
-- like standard vanilla garage doors: closed at rest, auto-opening smoothly when any player
-- or vehicle approaches (no forced VehicleOnly lock, no OpenRatio pin).
local registered = {}

local function applyDoorConfig(hash)
    DoorSystemSetAutomaticRate(hash, (Config.AutoOpenRate or 1.0) + 0.0, false, false)
    DoorSystemSetAutomaticDistance(hash, (Config.AutoOpenDistance or 8.0) + 0.0, false, false)
    DoorSystemSetDoorState(hash, Config.Locked and 1 or 0, false, true)
end

CreateThread(function()
    if not Config.ManageDoors then return end
    for _, d in ipairs(Config.Doors) do
        local hash = joaat(d.id)
        if not IsDoorRegisteredWithSystem(hash) then
            AddDoorToSystem(hash, d.model, d.coords.x, d.coords.y, d.coords.z, false, false, false)
        end
        applyDoorConfig(hash)
        registered[#registered + 1] = { hash = hash, coords = d.coords, ready = false }
    end

    -- Wait for door physics to stream in when player enters Cypress Flats, then ensure state is applied
    while true do
        local p = GetEntityCoords(PlayerPedId())
        local near = false
        for _, d in ipairs(registered) do
            if #(p - d.coords) < 60.0 then
                near = true
                if DoorSystemGetIsPhysicsLoaded(d.hash) then
                    if not d.ready then
                        applyDoorConfig(d.hash)
                        d.ready = true
                    end
                else
                    d.ready = false
                end
            else
                d.ready = false
            end
        end
        Wait(near and 500 or 2000)
    end
end)

RegisterNetEvent('rx_ug:setLocked', function(locked)
    Config.Locked = locked and true or false
    for _, d in ipairs(registered) do
        DoorSystemSetDoorState(d.hash, Config.Locked and 1 or 0, false, true)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() or not Config.ManageDoors then return end
    for _, d in ipairs(registered) do
        if IsDoorRegisteredWithSystem(d.hash) then RemoveDoorFromSystem(d.hash) end
    end
end)
