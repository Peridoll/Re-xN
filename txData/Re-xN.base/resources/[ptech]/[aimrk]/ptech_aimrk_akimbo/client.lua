local Config = require 'aimrk.akimbo.config'
local resource = 'ptech_aimrk_akimbo'
local handBones = { 18905, 57005 }
local blockedControls = { 24, 25, 45, 140, 141, 142, 257 }
local reloadDict = 'weapons@pistol@pistol_str'
local reloadClip = 'reload_aim'

return function(context)
  local active, drawing
  local visuals = {}

  local function requestServer(action, ...)
    local ok, result = pcall(lib.callback.await, 'aimrk:akimbo:' .. action, false, ...)
    if ok then return result end
    lib.print.error(result)
  end

  local function removeVisuals(ped)
    local visual = visuals[ped]
    if not visual then return end
    visuals[ped] = nil
    for _, object in pairs(visual.objects) do DeleteEntity(object) end
  end

  local function show(ped, names)
    local existing = visuals[ped]
    if existing and existing.names[1] == names[1] and existing.names[2] == names[2] then return end
    removeVisuals(ped)
    local visual = { names = names, objects = {} }
    visuals[ped] = visual

    for hand, bone in ipairs(handBones) do
      CreateThread(function()
        local model = GetWeapontypeModel(joaat(names[hand]))
        if model == 0 or not pcall(lib.requestModel, model, 1500) then return end
        if visuals[ped] == visual and DoesEntityExist(ped) then
          local coords = GetEntityCoords(ped)
          local object = CreateObjectNoOffset(model, coords.x, coords.y, coords.z, false, false, false)
          if object ~= 0 then
            visual.objects[hand] = object
            SetEntityCollision(object, false, false)
            AttachEntityToEntity(object, ped, GetPedBoneIndex(ped, bone), 0.08, 0.01, 0.0,
              hand == 1 and 180.0 or 0.0, 0.0, 0.0, false, false, false, true, 2, true)
          end
        end
        SetModelAsNoLongerNeeded(model)
      end)
    end
  end

  local function stop(fromServer)
    drawing = nil
    local session = active
    if not session then return end
    active = nil
    removeVisuals(session.ped)
    for hash in pairs(session.assets) do RemoveWeaponAsset(hash) end
    if session.progress and lib.progressActive() then lib.cancelProgress() end
    if session.anim then
      StopAnimTask(session.ped, reloadDict, reloadClip, 2.0)
      RemoveAnimDict(reloadDict)
    end
    if not fromServer then TriggerServerEvent('aimrk:akimbo:stop', session.id) end
  end

  local function canStay(ped)
    return GetResourceState(resource) == 'started' and context.canStay() and ped == cache.ped and
      not IsPedInAnyVehicle(ped, true) and GetVehiclePedIsEntering(ped) == 0 and
      not IsPedSwimming(ped) and not IsPedClimbing(ped) and not IsPedFalling(ped) and
      not IsPedRagdoll(ped) and not IsPedCuffed(ped)
  end

  local function cameraDirection(rotation)
    local z, x = math.rad(rotation.z), math.rad(rotation.x)
    return vec3(-math.sin(z) * math.cos(x), math.cos(z) * math.cos(x), math.sin(x))
  end

  local function pose(ped, elevation)
    for hand = 1, 2 do
      local target = GetOffsetFromEntityInWorldCoords(ped, hand == 1 and -0.30 or 0.30, 0.42, 0.05 + elevation)
      SetIkTarget(ped, hand + 2, 0, 0, target.x, target.y, target.z, 0, -1, -1)
    end
  end

  local function startTrace(session, origin, target)
    if session.trace then
      local status, hit, coords = GetShapeTestResult(session.trace)
      if status == 1 then return end
      session.target = status == 2 and hit and coords or nil
    end
    session.trace = StartShapeTestLosProbe(origin.x, origin.y, origin.z, target.x, target.y, target.z,
      511, session.ped, 7)
  end

  local function controls(session)
    local ped = session.ped
    DisablePlayerFiring(cache.playerId, true)
    for _, control in ipairs(blockedControls) do DisableControlAction(0, control, true) end
    SetTextFont(4)
    SetTextScale(0.38, 0.38)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    local left = session.profiles[1].rechargeable and '充電式' or ('%d/%d'):format(session.left, session.leftCapacity)
    local right = session.profiles[2].rechargeable and '充電式' or ('%d/%d'):format(session.right, session.rightCapacity)
    AddTextComponentSubstringPlayerName(('L  %s     R  %s'):format(left, right))
    EndTextCommandDisplayText(0.85, 0.075)
    if session.reloading then return end

    local rotation = GetGameplayCamRot(2)
    local direction = cameraDirection(rotation)
    local braced = IsDisabledControlPressed(0, 25)
    local pressed = IsDisabledControlJustPressed(0, 24) or IsDisabledControlJustPressed(0, 257)
    local held = IsDisabledControlPressed(0, 24) or IsDisabledControlPressed(0, 257)
    local origin = GetGameplayCamCoord()
    local far = origin + direction * 150.0
    pose(ped, math.max(-0.18, math.min(0.28, direction.z * 0.36)))
    startTrace(session, origin, far)
    if braced or held then SetPedDesiredHeading(ped, rotation.z) end
    if braced then DrawRect(0.5, 0.5, 0.0016, 0.0028, 255, 255, 255, 200) end
    if not pressed and not held then return end
    local leftProfile, rightProfile = session.profiles[1], session.profiles[2]
    local allowLeft = session.left > 0 and (pressed or leftProfile.automatic)
    local allowRight = session.right > 0 and (pressed or rightProfile.automatic)
    if not allowLeft and not allowRight then return end

    local now = GetGameTimer()
    if now < session.nextRequest then return end
    local spacing = Config.shotSpacing(leftProfile, rightProfile, allowLeft, allowRight)
    session.nextRequest = now + spacing
    session.sequence = session.sequence + 1
    local target = session.target or far
    if #(target - GetEntityCoords(ped)) < 0.75 then target = far end
    session.requests[session.sequence] = { target = target, braced = braced }
    session.requests[session.sequence - 32] = nil
    TriggerServerEvent('aimrk:akimbo:fire', session.id, session.sequence, not pressed)
  end

  local function pairProfile(left, right)
    if not left or not right or GetResourceState(resource) ~= 'started' then return end
    local first, second = Config.profile(context.getItem(left.name)), Config.profile(context.getItem(right.name))
    if first and second then return { first, second } end
  end

  local function trigger(left, right)
    if drawing or active then stop() return true end
    local profiles = pairProfile(left, right)
    if not profiles then return false end
    if left.metadata.specialAmmo or right.metadata.specialAmmo then
      lib.notify({ type = 'error', description = 'アキンボは通常弾で使用できます。' })
      return true
    end
    local ped = cache.ped
    if not canStay(ped) or not context.canDraw() then
      lib.notify({ type = 'error', description = '今はアキンボに切り替えられません。' })
      return true
    end
    local request = {}
    drawing = request
    local names = { left.name, right.name }
    local hashes = { joaat(left.name), joaat(right.name) }
    local assets = { [hashes[1]] = true, [hashes[2]] = true }
    CreateThread(function()
      for hash in pairs(assets) do RequestWeaponAsset(hash, 31, 0) end
      local function loaded()
        return HasWeaponAssetLoaded(hashes[1]) and HasWeaponAssetLoaded(hashes[2])
      end
      local function abandon()
        if drawing == request then drawing = nil end
        if not active and not drawing then
          for hash in pairs(assets) do RemoveWeaponAsset(hash) end
        end
      end
      local deadline = GetGameTimer() + 1500
      while drawing == request and not loaded() and GetGameTimer() < deadline do Wait(0) end
      if drawing ~= request or not canStay(ped) or not context.canDraw() or not loaded() then
        abandon()
        return
      end
      context.holster()
      local result
      local startDeadline = GetGameTimer() + 750
      repeat
        result = requestServer('start', names[1], names[2])
        if not result or not result.wait then break end
        Wait(50)
      until drawing ~= request or not canStay(ped) or GetGameTimer() >= startDeadline
      if drawing ~= request or not canStay(ped) then
        abandon()
        if result and result.id then TriggerServerEvent('aimrk:akimbo:stop', result.id) end
        return
      end
      drawing = nil
      if not result or not result.id then
        abandon()
        lib.notify({ type = 'error', description = 'アキンボを使用できません。左右の装備と武器の状態を確認してください。' })
        return
      end
      local session = { id = result.id, ped = ped, hashes = hashes, assets = assets, profiles = profiles, left = result.left,
        right = result.right, leftCapacity = result.leftCapacity or math.max(result.left, GetWeaponClipSize(hashes[1])),
        rightCapacity = result.rightCapacity or math.max(result.right, GetWeaponClipSize(hashes[2])),
        sequence = 0, nextRequest = 0, requests = {} }
      active = session
      show(ped, names)
      local ok, error = pcall(function()
        while active == session and canStay(ped) do
          controls(session)
          Wait(0)
        end
      end)
      if active == session then stop() end
      if not ok then lib.print.error(error) end
    end)
    return true
  end

  RegisterNetEvent('aimrk:akimbo:shot', function(id, sequence, hand, left, right)
    local session = active
    if source ~= 65535 or not session or session.id ~= id or not canStay(session.ped) then return end
    local request = session.requests[sequence]
    if not request then return end
    session.requests[sequence] = nil
    session.left, session.right = left, right
    local ped = session.ped
    local visual = visuals[ped]
    local object = visual and visual.objects[hand]
    local muzzle = object and GetEntityBoneIndexByName(object, 'gun_muzzle') or -1
    local origin = muzzle ~= -1 and GetWorldPositionOfEntityBone(object, muzzle) or
      GetPedBoneCoords(ped, handBones[hand], 0.08, 0.0, 0.0)
    local range = #(request.target - origin)
    local spread = (request.braced and Config.bracedSpread or Config.spread) * range
    local target = request.target + vec3((math.random() - 0.5) * spread, (math.random() - 0.5) * spread,
      (math.random() - 0.5) * spread)
    local hash = session.hashes[hand]
    ShootSingleBulletBetweenCoordsIgnoreEntity(origin.x, origin.y, origin.z, target.x, target.y, target.z,
      math.floor(GetWeaponDamage(hash, 0) + 0.5), true, hash, ped, true, false, -1.0, ped)
    ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', request.braced and 0.035 or 0.055)
  end)

  RegisterNetEvent('aimrk:akimbo:stopped', function(id)
    if source == 65535 and active and active.id == id then stop(true) end
  end)

  local function reload()
    local session = active
    if not session then return drawing ~= nil end
    if session.reloading then return true end
    session.reloading = true
    CreateThread(function()
      local ticket = requestServer('beginReload', session.id)
      if active ~= session or not ticket then session.reloading = false return end
      local anim
      if pcall(lib.requestAnimDict, reloadDict, 750) then
        if GetAnimDuration(reloadDict, reloadClip) > 0 then
          anim = { dict = reloadDict, clip = reloadClip, flag = 49 }
        else
          RemoveAnimDict(reloadDict)
        end
      end
      if active ~= session or lib.progressActive() then
        if anim then RemoveAnimDict(reloadDict) end
        TriggerServerEvent('aimrk:akimbo:cancelReload', session.id, ticket)
        session.reloading = false
        return
      end
      session.progress, session.anim = true, anim ~= nil
      local finished = lib.progressBar({ duration = Config.reloadMs, label = 'マガジンを交換中',
        canCancel = true, anim = anim, disable = { combat = true, sprint = true } })
      session.progress, session.anim = false, false
      if active ~= session then return end
      if finished then
        local result = requestServer('finishReload', session.id, ticket)
        if result then
          session.left, session.right = result.left, result.right
          session.leftCapacity = result.leftCapacity or session.leftCapacity
          session.rightCapacity = result.rightCapacity or session.rightCapacity
        elseif active == session then
          lib.notify({ type = 'inform', description = '交換できるマガジンが装備欄にありません。' })
        end
      else
        TriggerServerEvent('aimrk:akimbo:cancelReload', session.id, ticket)
      end
      session.reloading = false
    end)
    return true
  end

  CreateThread(function()
    while true do
      local keep = {}
      if active then keep[active.ped] = true end
      if GetResourceState(resource) == 'started' then
        for _, player in ipairs(GetActivePlayers()) do
          if player ~= cache.playerId then
            local ped = GetPlayerPed(player)
            if DoesEntityExist(ped) and not IsPedInAnyVehicle(ped, true) then
              local names = Entity(ped).state[Config.stateKey]
              if type(names) == 'string' then names = { names, names } end
              if type(names) == 'table' and type(names[1]) == 'string' and type(names[2]) == 'string' then
                keep[ped] = true
                show(ped, names)
              end
            end
          end
        end
      end
      for ped in pairs(visuals) do if not keep[ped] then removeVisuals(ped) end end
      Wait(250)
    end
  end)

  CreateThread(function()
    while true do
      local nearby
      for ped in pairs(visuals) do
        if ped ~= cache.ped and DoesEntityExist(ped) and not IsPedRagdoll(ped) then pose(ped, 0.0) nearby = true end
      end
      Wait(nearby and 0 or 250)
    end
  end)

  AddEventHandler('onClientResourceStop', function(name)
    if name ~= resource and name ~= GetCurrentResourceName() then return end
    stop()
    for ped in pairs(visuals) do removeVisuals(ped) end
  end)

  return { trigger = trigger, canPair = pairProfile, stop = stop, reload = reload, interruptible = function() return active and active.progress end }
end
