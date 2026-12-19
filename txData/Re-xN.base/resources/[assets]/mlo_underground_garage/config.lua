Config = {}

-- true  : this resource registers both prop_gar_door_01 bay doors in the native GTA V door system
--         (vanilla garage behaviour: closed at rest, auto-opens when any player or vehicle approaches)
-- false : you manage the doors yourself with ox_doorlock / qb-doorlock (coords + hash + heading in README.md)
Config.ManageDoors = true

-- Distance (m) at which the unlocked garage doors open automatically (vanilla behaviour)
Config.AutoOpenDistance = 8.0

-- Opening speed multiplier (1.0 = standard vanilla speed)
Config.AutoOpenRate = 1.0

-- false = unlocked by default (vanilla garage doors open automatically for peds & vehicles)
-- true  = locked closed (can also be toggled at runtime via TriggerEvent('rx_ug:setLocked', true/false))
Config.Locked = false

Config.Doors = {
    { id = 'rx_ug_bay1', model = `prop_gar_door_01`, coords = vector3(1115.6870, -2273.0493, 30.4421) },
    { id = 'rx_ug_bay2', model = `prop_gar_door_01`, coords = vector3(1112.0011, -2272.7269, 30.5062) },
}
