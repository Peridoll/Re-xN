local config = RobelleFitting
local catalogResource = 'ptech_robelle_catalog'
local showEvent = 'ptech_robelle_fitting:show'
local fittings = {}
local nextToken = 0

local function canAnimate(ped)
  return ped ~= 0 and DoesEntityExist(ped) and GetEntityHealth(ped) > 0
    and GetVehiclePedIsIn(ped, false) == 0
end

local function timeLeft(fitting)
  return math.max(0, config.durationMs - (GetGameTimer() - fitting.startedAt))
end

exports('Begin', function(player)
  if GetInvokingResource() ~= catalogResource then return nil, 'unavailable' end
  local current = fittings[player]
  if current and timeLeft(current) > 0 then return nil, 'busy' end

  local ped = GetPlayerPed(player)
  if not canAnimate(ped) then return nil, 'unavailable' end

  local netId = NetworkGetNetworkIdFromEntity(ped)
  if netId == 0 then return nil, 'unavailable' end

  nextToken = nextToken + 1
  local fitting = {
    token = nextToken,
    ped = ped,
    bucket = GetPlayerRoutingBucket(player),
    startedAt = GetGameTimer(),
  }
  fittings[player] = fitting

  local origin = GetEntityCoords(ped)
  local function show(target)
    TriggerClientEvent(showEvent, target, player, netId)
  end

  show(player)
  for _, id in ipairs(GetPlayers()) do
    local target = tonumber(id)
    if target ~= player and GetPlayerRoutingBucket(target) == fitting.bucket then
      local observer = GetPlayerPed(target)
      if observer ~= 0 and DoesEntityExist(observer) and #(GetEntityCoords(observer) - origin) <= config.viewDistance then
        show(target)
      end
    end
  end

  SetTimeout(config.durationMs + 150, function()
    if fittings[player] == fitting then fittings[player] = nil end
  end)
  return fitting.token, config.changeMs
end)

exports('IsReady', function(player, token)
  if GetInvokingResource() ~= catalogResource then return false end
  local fitting = fittings[player]
  if not fitting or fitting.token ~= token or fitting.finished then return false end

  local age = GetGameTimer() - fitting.startedAt
  local ped = GetPlayerPed(player)
  return age >= config.closeMs and age < config.durationMs
    and ped == fitting.ped and canAnimate(ped) and GetPlayerRoutingBucket(player) == fitting.bucket
    and not Player(player).state.invBusy
end)

exports('Finish', function(player, token)
  if GetInvokingResource() ~= catalogResource then return end
  local fitting = fittings[player]
  if fitting and fitting.token == token then
    -- Let the cloth finish its sweep while keeping another change from overlapping it.
    fitting.finished = true
    return timeLeft(fitting)
  end
end)

AddEventHandler('playerDropped', function()
  fittings[source] = nil
end)
