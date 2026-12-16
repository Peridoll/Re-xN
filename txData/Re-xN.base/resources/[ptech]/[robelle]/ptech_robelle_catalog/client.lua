local prefix = 'pokit_clothing_catalog:'
local running = false

local function upload(ped, scanId)
  local batch, processed, report = {}, 0, {}

  local function sendBatch()
    if #batch == 0 then return end

    local ok, reason = lib.callback.await(prefix .. 'batch', false, scanId, processed, batch)
    assert(ok, reason or '一覧を送信できませんでした。')
    processed = processed + #batch
    batch = {}
  end

  for index = 0, GetPedCollectionsCount(ped) - 1 do
    local collection = GetPedCollectionName(ped, index)
    assert(type(collection) == 'string', 'コレクション名を取得できませんでした。')
    local counts = {}

    for _, slot in ipairs(RobelleCatalogSlots) do
      local getDrawables = GetNumberOfPedCollectionDrawableVariations
      local getTextures = GetNumberOfPedCollectionTextureVariations
      if slot.kind == 'prop' then
        getDrawables = GetNumberOfPedCollectionPropDrawableVariations
        getTextures = GetNumberOfPedCollectionPropTextureVariations
      end

      local count = 0
      local drawableCount = getDrawables(ped, slot.component, collection)
      assert(type(drawableCount) == 'number' and drawableCount >= 0, '部位のモデル数を取得できませんでした。')

      for drawable = 0, drawableCount - 1 do
        local textures = getTextures(ped, slot.component, collection, drawable)
        assert(type(textures) == 'number' and textures >= 0, '色柄の数を取得できませんでした。')

        if textures > 0 then
          batch[#batch + 1] = { slot.slot, collection, drawable, textures }
          count = count + 1
          if #batch >= 120 then sendBatch() end
        end

        if drawable % 50 == 0 then Wait(0) end
      end

      if count > 0 then counts[#counts + 1] = ('%s=%d'):format(slot.slot, count) end
    end

    if #counts > 0 then
      report[#report + 1] = ('%s: %s'):format(collection == '' and 'base' or collection, table.concat(counts, ', '))
    end
    Wait(0)
  end

  sendBatch()
  local ok, reason = lib.callback.await(prefix .. 'commit', false, scanId, processed)
  assert(ok, reason or 'スキャン結果を確認できませんでした。')
  return processed, report
end

local function scan(modelName, runId)
  local scanId, reason = lib.callback.await(prefix .. 'start', false, modelName, runId)
  assert(scanId, reason or 'スキャンを開始できませんでした。')

  local model = joaat(modelName)
  local probe = 0
  local ok, count, report = pcall(function()
    lib.requestModel(model, 15000)
    local pos = GetEntityCoords(PlayerPedId())
    probe = CreatePed(4, model, pos.x, pos.y, pos.z - 30.0, 0.0, false, false)
    assert(probe ~= 0 and DoesEntityExist(probe), 'スキャン用モデルを生成できませんでした。')
    FreezeEntityPosition(probe, true)
    SetEntityCollision(probe, false, false)
    SetEntityVisible(probe, false, false)
    SetPedDefaultComponentVariation(probe)
    Wait(0)
    return upload(probe, scanId)
  end)

  if probe ~= 0 and DoesEntityExist(probe) then DeleteEntity(probe) end
  SetModelAsNoLongerNeeded(model)
  if not ok then error(count, 0) end
  return count, report
end

local function run()
  if running then return end
  running = true

  local runId
  local ok, result = pcall(function()
    local status, claimedRun = lib.callback.await(prefix .. 'claim', false, true)
    if status ~= 'scan' then return status end

    runId = claimedRun
    local total, reports = 0, {}
    for _, model in ipairs(RobelleCatalogModels) do
      local count, report = scan(model, runId)
      total = total + count
      reports[#reports + 1] = { model = model, count = count, collections = report }
    end

    for _, report in ipairs(reports) do
      print(('[Robelle Clothing Catalog] %s: %d drawables'):format(report.model, report.count))
      for _, collection in ipairs(report.collections) do
        print(('[Robelle Clothing Catalog] %s / %s'):format(report.model, collection))
      end
    end

    lib.notify({ type = 'success', description = ('衣装を%d件登録・更新しました。'):format(total) })
    return 'done'
  end)

  running = false
  if not ok then
    if runId then TriggerServerEvent(prefix .. 'abort', runId) end
    lib.notify({ type = 'error', description = tostring(result) })
  elseif result == 'wait' then
    lib.notify({ type = 'inform', description = '他のスキャン、再起動、またはDBの準備が終わるまでお待ちください。' })
  end
end

RegisterNetEvent(prefix .. 'scan', function()
  if source == 65535 then CreateThread(run) end
end)
