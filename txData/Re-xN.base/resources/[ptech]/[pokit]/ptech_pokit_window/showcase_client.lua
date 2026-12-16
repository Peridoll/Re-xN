local stateKey = 'pokit:window:showcases'
local coreResource = 'ptech_pokit_core'
local animDict, animClip = 'anim@heists@box_carry@', 'idle'
local leftHand, rightHand = 18905, 57005
local visibleDistance = 12.0
local showcases = GlobalState[stateKey] or {}
local icons = {}
local posingPed
local displayVisible = false
local selection

AddStateBagChangeHandler(stateKey, 'global', function(_, _, value)
  showcases = value or {}
end)

local function stopPose()
  if not posingPed then return end
  if DoesEntityExist(posingPed) then StopAnimTask(posingPed, animDict, animClip, 2.0) end
  posingPed = nil
end

local function canPresent(ped)
  return ped and ped ~= 0 and not IsPedFatallyInjured(ped) and not IsPedRagdoll(ped) and
    not IsPedSwimming(ped) and not IsPedInAnyVehicle(ped, false)
end

AddEventHandler('ptech_pokit_window:showcaseSelection', function(slot, name)
  if GetInvokingResource() ~= coreResource then return end
  if not slot or not canPresent(cache.ped) then
    selection = nil
    stopPose()
    TriggerServerEvent('ptech_pokit_window:showcase')
    return
  end
  selection = name
  TriggerServerEvent('ptech_pokit_window:showcase', slot, name)
end)

local function updatePose(ped, playerId)
  if not selection or not LocalPlayer.state.invOpen or not canPresent(ped) then
    stopPose()
    if selection then
      selection = nil
      TriggerServerEvent('ptech_pokit_window:showcase')
    end
    return
  end
  if showcases[playerId] ~= selection then return stopPose() end
  if posingPed == ped and IsEntityPlayingAnim(ped, animDict, animClip, 3) then return end
  stopPose()
  if not pcall(lib.requestAnimDict, animDict, 500) then
    selection = nil
    TriggerServerEvent('ptech_pokit_window:showcase')
    return
  end
  if cache.ped == ped and selection and showcases[playerId] == selection and LocalPlayer.state.invOpen and canPresent(ped) then
    TaskPlayAnim(ped, animDict, animClip, 4.0, -2.0, -1, 49, 0.0, false, false, false)
    posingPed = ped
  end
  RemoveAnimDict(animDict)
end

local function itemImage(name)
  if icons[name] then return icons[name] end
  local ok, item = pcall(function() return exports[coreResource]:Items(name) end)
  if not ok or not item then return end
  local image = item.client and item.client.image or
    GetConvar('inventory:imagepath', 'nui://ox_inventory/web/images') .. '/' .. name .. '.png'
  image = image:gsub('^nui://', 'https://cfx-nui-')
  if not image:match('^https://cfx%-nui%-[%w_%-]+/') then return end
  icons[name] = image
  return image
end

local function getDisplay(ped, id, name, position)
  local player = GetPlayerFromServerId(tonumber(id))
  if player == -1 then return end
  local target = GetPlayerPed(player)
  if target == 0 or not IsEntityPlayingAnim(target, animDict, animClip, 3) then return end
  local distance = #(GetEntityCoords(target) - position)
  if distance > visibleDistance or (target ~= ped and not HasEntityClearLosToEntity(ped, target, 17)) then return end

  local left = GetPedBoneCoords(target, leftHand, 0.0, 0.0, 0.0)
  local right = GetPedBoneCoords(target, rightHand, 0.0, 0.0, 0.0)
  local onScreen, x, y = GetScreenCoordFromWorldCoord((left.x + right.x) / 2, (left.y + right.y) / 2, (left.z + right.z) / 2 + 0.14)
  if not onScreen then return end
  local image = itemImage(name)
  if not image then return end
  return { id = id, image = image, x = x, y = y, size = math.max(24, 80 / (1.0 + distance * 0.28)) }
end

CreateThread(function()
  while true do
    local ped = cache.ped
    updatePose(ped, tostring(cache.serverId))
    local displays = {}
    if ped and ped ~= 0 and next(showcases) then
      local position = GetEntityCoords(ped)
      for id, name in pairs(showcases) do
        local display = getDisplay(ped, id, name, position)
        if display then displays[#displays + 1] = display end
      end
    end
    if #displays > 0 or displayVisible then SendNUIMessage({ action = 'showcases', items = displays }) end
    displayVisible = #displays > 0
    Wait(displayVisible and 33 or 100)
  end
end)

AddEventHandler('onClientResourceStop', function(resource)
  if resource == GetCurrentResourceName() then stopPose() end
end)
