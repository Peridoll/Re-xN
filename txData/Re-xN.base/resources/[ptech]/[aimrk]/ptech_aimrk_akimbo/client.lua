local Config = require 'aimrk.akimbo.config'
local resource = 'ptech_aimrk_akimbo'
local handBones = { 18905, 57005 }
local gripBones = { 60309, 28422 }
local chestBone = 24818
local blockedControls = { 24, 25, 45, 140, 141, 142, 257 }
local stanceDict = 'weapons@pistol_1h@gang'
local stanceClip = 'aim_med_loop'
local stanceFlags = 1 + 16 + 32 -- Loop on the upper-body secondary task.
local reloadDict = 'weapons@pistol@pistol_str'
local reloadClip = 'reload_aim'
local reloadFailures = {
  no_spare = '交換できるマガジンが装備欄にありません。',
  storage = 'マガジンを戻す空き容量がありません。',
  busy = '装備を操作中です。もう一度リロードしてください。',
  unavailable = 'マガジン機能が利用できません。',
}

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
            local grip = GetPedBoneIndex(ped, gripBones[hand])
            local hasGrip = grip > 0
            if not hasGrip then grip = GetPedBoneIndex(ped, bone) end
            AttachEntityToEntity(object, ped, grip, hasGrip and 0.0 or 0.08, hasGrip and 0.0 or 0.01, 0.0,
              hand == 1 and 180.0 or 0.0, 0.0, 0.0, false, false, false, true, 2, true)
          end
        end
        SetModelAsNoLongerNeeded(model)
      end)
    end
  end

  local function suspendStance(session)
    if session.stance and DoesEntityExist(session.ped) and IsEntityPlayingAnim(session.ped, stanceDict, stanceClip, 3) then
      StopAnimTask(session.ped, stanceDict, stanceClip, 4.0)
    end
    session.nextStanceCheck = 0
  end

  local function maintainStance(session)
    local now = GetGameTimer()
    if not session.stance or now < session.nextStanceCheck then return end
    session.nextStanceCheck = now + 250
    if not IsEntityPlayingAnim(session.ped, stanceDict, stanceClip, 3) then
      TaskPlayAnim(session.ped, stanceDict, stanceClip, 5.0, -4.0, -1, stanceFlags, 0.0, false, false, false)
    end
  end

  local function stop(fromServer)
    drawing = nil
    local session = active
    if not session then return end
    active = nil
    removeVisuals(session.ped)
    suspendStance(session)
    if session.stance then RemoveAnimDict(stanceDict) end
    for hash in pairs(session.assets) do RemoveWeaponAsset(hash) end
    if session.progress and lib.progressActive() then lib.cancelProgress() end
    if session.anim then
      StopAnimTask(session.ped, reloadDict, reloadClip, 2.0)
      RemoveAnimDict(reloadDict)
    end
    if not fromServer then TriggerServerEvent('aimrk:akimbo:stop', session.id) end
  end

  local function canStay(ped)
    local ownReloadProgress = active and active.ped == ped and active.progress == true
    return GetResourceState(resource) == 'started' and context.canStay(ownReloadProgress) and ped == cache.ped and
      not IsPedInAnyVehicle(ped, true) and GetVehiclePedIsEntering(ped) == 0 and
      not IsPedSwimming(ped) and not IsPedClimbing(ped) and not IsPedFalling(ped) and
      not IsPedRagdoll(ped) and not IsPedCuffed(ped)
  end

  local function cameraDirection(rotation)
    local z, x = math.rad(rotation.z), math.rad(rotation.x)
    return vec3(-math.sin(z) * math.cos(x), math.cos(z) * math.cos(x), math.sin(x))
  end

  local function pose(ped, raised, elevation)
    local chest = GetPedBoneCoords(ped, chestBone, 0.0, 0.0, 0.0)
    local root = GetEntityCoords(ped)
    local height = raised and (-0.04 + elevation) or -0.16
    for hand = 1, 2 do
      local side = hand == 1 and -0.25 or 0.25
      local offset = GetOffsetFromEntityInWorldCoords(ped, side, raised and 0.49 or 0.38, 0.0) - root
      SetIkTarget(ped, hand + 2, 0, -1, chest.x + offset.x, chest.y + offset.y, chest.z + height, 16, 0, 100)
    end
  end

  local function aimTarget(session, origin, direction)
    local far = origin + direction * 150.0
    local trace = session.trace
    if trace then
      local status, hit, coords = GetShapeTestResult(trace.handle)
      if status ~= 1 then
        session.trace = nil
        trace.target = status == 2 and hit and coords or nil
        session.lastTrace = trace.target and trace or nil
      end
    end
    if not session.trace then
      session.trace = { origin = origin, direction = direction,
        handle = StartShapeTestLosProbe(origin.x, origin.y, origin.z, far.x, far.y, far.z, 511, session.ped, 7) }
    end
    local hit = session.lastTrace
    if hit and #(hit.origin - origin) < 0.25 and #(hit.direction - direction) < 0.02 and
        #(hit.target - GetEntityCoords(session.ped)) >= 0.75 then return hit.target end
    return far
  end

  local function drawReticle()
    local ratio = GetAspectRatio(false)
    DrawRect(0.5, 0.5, 0.0024 / ratio, 0.0024, 255, 255, 255, 235)
    for side = -1, 1, 2 do
      DrawRect(0.5 + side * 0.006 / ratio, 0.5, 0.004 / ratio, 0.0013, 255, 255, 255, 205)
      DrawRect(0.5, 0.5 + side * 0.006, 0.0013 / ratio, 0.004, 255, 255, 255, 205)
    end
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
    maintainStance(session)

    local braced = IsDisabledControlPressed(0, 25)
    local rotation = braced and GetFinalRenderedCamRot(2) or GetGameplayCamRot(2)
    local direction = cameraDirection(rotation)
    local pressed = IsDisabledControlJustPressed(0, 24) or IsDisabledControlJustPressed(0, 257)
    local held = IsDisabledControlPressed(0, 24) or IsDisabledControlPressed(0, 257)
    local origin = braced and GetFinalRenderedCamCoord() or GetGameplayCamCoord()
    if braced or held then SetPedDesiredHeading(ped, rotation.z) end
    pose(ped, braced or held or pressed, math.max(-0.18, math.min(0.24, direction.z * 0.30)))
    local target = aimTarget(session, origin, direction)
    if braced then drawReticle() end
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
      CreateThread(function()
        if not pcall(lib.requestAnimDict, stanceDict, 1500) then return end
        if active == session and GetAnimDuration(stanceDict, stanceClip) > 0 then
          session.stance = true
          session.nextStanceCheck = 0
        elseif not active or active == session then
          RemoveAnimDict(stanceDict)
        end
      end)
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
    if request.braced then
      local offset = target - origin
      local distance = #offset
      if distance > 0.01 and distance < 150.0 then target = origin + offset * (150.0 / distance) end
    end
    local hash = session.hashes[hand]
    ShootSingleBulletBetweenCoordsIgnoreEntity(origin.x, origin.y, origin.z, target.x, target.y, target.z,
      math.floor(GetWeaponDamage(hash, 0) + 0.5), true, hash, ped, true, false, -1.0, ped)
    ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', request.braced and 0.018 or 0.055)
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
      suspendStance(session)
      local ok, finished = pcall(lib.progressBar, { duration = Config.reloadMs, label = 'マガジンを交換中',
        canCancel = true, anim = anim, disable = { combat = true, sprint = true } })
      Wait(0) -- Let the progress bar's local invBusy restoration reach the inventory handler.
      session.progress, session.anim = false, false
      if active ~= session then return end
      if ok and finished then
        local result
        local deadline = GetGameTimer() + 750
        repeat
          result = requestServer('finishReload', session.id, ticket)
          if not result or not result.wait then break end
          Wait(math.min(result.wait, math.max(0, deadline - GetGameTimer())))
        until active ~= session or GetGameTimer() >= deadline
        if active ~= session then return end
        if result and result.id == session.id then
          session.left, session.right = result.left, result.right
          session.leftCapacity = result.leftCapacity or session.leftCapacity
          session.rightCapacity = result.rightCapacity or session.rightCapacity
        else
          TriggerServerEvent('aimrk:akimbo:cancelReload', session.id, ticket)
          lib.notify({ type = 'inform', description = reloadFailures[result and result.error] or 'リロードを完了できませんでした。' })
        end
      else
        TriggerServerEvent('aimrk:akimbo:cancelReload', session.id, ticket)
        if not ok then lib.print.error(finished) end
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
        if ped ~= cache.ped and DoesEntityExist(ped) and not IsPedRagdoll(ped) and
            not IsEntityPlayingAnim(ped, reloadDict, reloadClip, 3) then
          pose(ped, true, 0.0)
          nearby = true
        end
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
