local config = PokitFitting
local showEvent = 'ptech_pokit_clothing_fitting:show'
local animDict = 'gestures@f@standing@casual'
local animName = 'gesture_hand_down'
local effects = {}
local drawing = false

local function stopEffect(effect)
  if not effect.ownEffect then return end
  if effect.animPed and DoesEntityExist(effect.animPed) then
    StopAnimTask(effect.animPed, animDict, animName, 4.0)
  end
  RemoveAnimDict(animDict)
end

local function playerPed(player)
  local index = GetPlayerFromServerId(player)
  return index ~= -1 and GetPlayerPed(index) or 0
end

local function render()
  while next(effects) do
    local now = GetGameTimer()
    local localPed = PlayerPedId()
    local viewer = GetEntityCoords(localPed)

    for player, effect in pairs(effects) do
      local elapsed = now - effect.startedAt
      local ped = playerPed(player)
      local matches = ped ~= 0 and NetworkGetNetworkIdFromEntity(ped) == effect.netId
      local interrupted = matches and (IsEntityDead(ped) or IsPedInAnyVehicle(ped, false))

      if elapsed >= config.durationMs or interrupted or (effect.heading and not matches) then
        stopEffect(effect)
        effects[player] = nil
      elseif matches then
        local origin = GetEntityCoords(ped)
        if #(origin - viewer) <= config.viewDistance then
          if not effect.heading then
            local forward = GetEntityForwardVector(ped)
            effect.heading = math.atan(forward.y, forward.x)
          end
          if ped == localPed and not effect.animPed and elapsed < 260 and HasAnimDictLoaded(animDict) then
            -- Upper body, secondary task. The player keeps control of movement.
            TaskPlayAnim(ped, animDict, animName, 8.0, -4.0, config.durationMs - elapsed, 48, 1.0, false, false, false)
            effect.animPed = ped
          end
          PokitDrawFittingCloth(ped, origin, elapsed, effect.heading)
        end
      end
    end

    if next(effects) then Wait(0) end
  end
  drawing = false
end

RegisterNetEvent(showEvent, function(player, netId)
  if source ~= 65535 then return end
  local existing = effects[player]
  if existing then stopEffect(existing) end
  local ownEffect = player == GetPlayerServerId(PlayerId())
  if ownEffect then RequestAnimDict(animDict) end
  effects[player] = { netId = netId, startedAt = GetGameTimer(), ownEffect = ownEffect }
  if not drawing then
    drawing = true
    CreateThread(render)
  end
end)

exports('TimeUntilClosed', function()
  local effect = effects[GetPlayerServerId(PlayerId())]
  if not effect then return 0 end
  return math.max(0, config.closeMs - (GetGameTimer() - effect.startedAt))
end)

AddEventHandler('onClientResourceStop', function(resource)
  if resource ~= GetCurrentResourceName() then return end
  for _, effect in pairs(effects) do stopEffect(effect) end
end)
