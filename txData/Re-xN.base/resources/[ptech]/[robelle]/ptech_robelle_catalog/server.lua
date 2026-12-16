local prefix = 'pokit_clothing_catalog:'
local ace = 'command.pokitclothingscan'
local browseAce = 'command.robellecatalog'
local browsePageSize = 30
local timeout = 600
local nextRunId, nextScanId = 0, 0
local runner
local slots, models = {}, {}
for _, slot in ipairs(RobelleCatalogSlots) do slots[slot.slot] = slot end
for _, model in ipairs(RobelleCatalogModels) do models[model] = true end

local function integer(value, min, max)
  return type(value) == 'number' and value % 1 == 0 and value >= min and value <= max
end

local function authorized(player)
  return player > 0 and IsPlayerAceAllowed(player, ace)
end

local function current(player, scanId)
  local run = runner
  if not authorized(player) or not run or run.player ~= player
    or run.cancelled or os.time() > run.expires then return end

  local scan = run.scan
  if scan and scan.id == scanId and not scan.busy then return run, scan end
end

local function release(run)
  if runner ~= run then return end
  if run.scan and run.scan.busy then
    run.cancelled = true
    return
  end

  runner = nil
  MySQL.update('DELETE FROM pokit_clothing_scan_stage WHERE scan_id = ?', { run.stage })
end

lib.callback.register(prefix .. 'claim', function(player, manual)
  if manual ~= true or not authorized(player) then return 'skip' end
  if not RobelleClothingSchemaReady or runner then return 'wait' end

  nextRunId = nextRunId + 1
  runner = {
    id = nextRunId,
    player = player,
    stage = ('%d-%d-%d-%d'):format(os.time(), GetGameTimer(), player, nextRunId),
    expires = os.time() + timeout,
    done = {},
  }
  return 'scan', runner.id
end)

RegisterCommand('pokitclothingscan', function(player)
  if authorized(player) then TriggerClientEvent(prefix .. 'scan', player) end
end, true)

lib.callback.register(prefix .. 'start', function(player, model, runId)
  local run = runner
  if not authorized(player) or not models[model] or not run or run.player ~= player
    or run.id ~= runId or run.cancelled or run.scan or run.done[model] or os.time() > run.expires then
    return false, 'スキャンを開始できませんでした。'
  end

  nextScanId = nextScanId + 1
  run.scan = { id = nextScanId, model = model, offset = 0 }
  run.expires = os.time() + timeout
  return run.scan.id
end)

lib.callback.register(prefix .. 'batch', function(player, scanId, offset, batch)
  local run, scan = current(player, scanId)
  if not scan or offset ~= scan.offset or type(batch) ~= 'table' or #batch < 1 or #batch > 120 then
    return false, 'スキャンの送信順または件数が不正です。'
  end

  local marks, parameters = {}, {}
  for index = 1, #batch do
    local entry = batch[index]
    if type(entry) ~= 'table' then return false end
    local slot, collection, drawable, textures = table.unpack(entry)
    local definition = slots[slot]
    if not definition or type(collection) ~= 'string' or #collection > 128
      or collection:find('[^ -~]') or not integer(drawable, 0, 65535)
      or not integer(textures, 1, 65535) then
      return false, '衣装データの形式が不正です。'
    end

    marks[#marks + 1] = '(?, ?, ?, ?, ?, ?, ?, ?)'
    for _, value in ipairs({ run.stage, scan.model, slot, definition.kind, definition.component, collection, drawable, textures }) do
      parameters[#parameters + 1] = value
    end
  end

  scan.busy = true
  local ok, inserted = pcall(MySQL.update.await, [[
    INSERT INTO pokit_clothing_scan_stage
      (scan_id, model, slot, kind, component, collection, drawable, textures)
    VALUES ]] .. table.concat(marks, ', '), parameters)
  scan.busy = false

  if run.cancelled then release(run) return false end
  if not ok or inserted ~= #batch then return false, 'スキャン結果をDBに保存できませんでした。' end

  scan.offset = offset + #batch
  run.expires = os.time() + timeout
  return true
end)

local function publish(run)
  return MySQL.transaction.await({
    { query = [[
      UPDATE pokit_clothing_catalog c JOIN pokit_clothing_scan_stage s
        ON s.scan_id = ? AND s.model = c.model AND s.kind = c.kind AND s.component = c.component
        AND s.collection = c.collection AND s.drawable = c.drawable
      SET c.textures = s.textures WHERE c.textures <> s.textures
    ]], values = { run.stage } },
    { query = [[
      INSERT INTO pokit_clothing_catalog (model, slot, kind, component, collection, drawable, textures, active)
      SELECT s.model, s.slot, s.kind, s.component, s.collection, s.drawable, s.textures, 1
      FROM pokit_clothing_scan_stage s LEFT JOIN pokit_clothing_catalog c
        ON c.model = s.model AND c.kind = s.kind AND c.component = s.component
        AND c.collection = s.collection AND c.drawable = s.drawable
      WHERE s.scan_id = ? AND c.id IS NULL
      ON DUPLICATE KEY UPDATE textures = VALUES(textures)
    ]], values = { run.stage } },
    { query = 'DELETE FROM pokit_clothing_scan_stage WHERE scan_id = ?', values = { run.stage } },
  })
end

lib.callback.register(prefix .. 'commit', function(player, scanId, count)
  local run, scan = current(player, scanId)
  if not scan or count ~= scan.offset or count == 0 then return false, 'スキャン結果が不足しています。' end

  scan.busy = true
  local ok, committed = pcall(function()
    if scan.model == 'mp_m_freemode_01' or scan.model == 'mp_f_freemode_01' then
      local coverage = MySQL.scalar.await([[
        SELECT COUNT(DISTINCT slot) FROM pokit_clothing_scan_stage
        WHERE scan_id = ? AND model = ? AND slot IN ('head', 'torso', 'legs', 'feet')
      ]], { run.stage, scan.model })
      if coverage ~= 4 or run.cancelled then return false end
    end

    run.done[scan.model] = true
    for _, model in ipairs(RobelleCatalogModels) do
      if not run.done[model] then return true end
    end

    return publish(run)
  end)
  scan.busy = false

  if not ok or not committed or run.cancelled then
    release(run)
    return false, 'スキャン結果の確定に失敗しました。'
  end

  run.scan = nil
  run.expires = os.time() + timeout
  for _, model in ipairs(RobelleCatalogModels) do
    if not run.done[model] then return true end
  end

  runner = nil
  print('[Robelle Clothing Catalog] Clothing scan completed.')
  return true
end)

RegisterNetEvent(prefix .. 'abort', function(runId)
  if runner and runner.id == runId and runner.player == source then release(runner) end
end)

AddEventHandler('playerDropped', function()
  if runner and runner.player == source then release(runner) end
end)

AddEventHandler(GetCurrentResourceName() .. ':schemaReady', function()
  if not RobelleClothingSchemaReady then return end
  MySQL.update('DELETE FROM pokit_clothing_scan_stage WHERE created_at < DATE_SUB(CURRENT_TIMESTAMP, INTERVAL 1 HOUR)')
end)

CreateThread(function()
  while true do
    Wait(30000)
    if runner and os.time() > runner.expires then release(runner) end
  end
end)

exports('GetCatalogEntry', function(id)
  if not integer(id, 1, 4294967295) then return end
  return MySQL.single.await('SELECT * FROM pokit_clothing_catalog WHERE id = ? AND active = 1', { id })
end)

local function getCatalogPage(model, slot, after, limit)
  return MySQL.query.await([[
    SELECT * FROM pokit_clothing_catalog
    WHERE model = ? AND slot = ? AND active = 1 AND id > ? ORDER BY id LIMIT ?
  ]], { model, slot, after, limit })
end

local function validCatalogPage(model, slot, after)
  return models[model] and slots[slot] and integer(after, 0, 4294967295)
end

exports('GetCatalogPage', function(model, slot, after)
  if not validCatalogPage(model, slot, after) then return {} end
  return getCatalogPage(model, slot, after, 50)
end)

local function canBrowse(player)
  return player > 0 and IsPlayerAceAllowed(player, browseAce)
end

lib.addCommand('robellecatalog', {
  help = 'スキャン済みの服カタログを開きます',
  restricted = true,
}, function(player)
  if canBrowse(player) then TriggerClientEvent(prefix .. 'browse', player) end
end)

local function registerCatalogReader(name, read)
  lib.callback.register(prefix .. name, function(player, ...)
    if not canBrowse(player) then return false, 'カタログの閲覧権限がありません。' end
    if not RobelleClothingSchemaReady then return false, 'カタログの準備中です。' end

    local ok, result, reason = pcall(read, ...)
    if not ok then
      print(('[Robelle Clothing Catalog] %s: %s'):format(name, result))
      return false, 'カタログを読み込めませんでした。'
    end
    return result, reason
  end)
end

registerCatalogReader('browseCounts', function()
  return MySQL.query.await([[
    SELECT model, slot, COUNT(*) AS count
    FROM pokit_clothing_catalog WHERE active = 1 GROUP BY model, slot
  ]])
end)

registerCatalogReader('browsePage', function(model, slot, after)
  if not validCatalogPage(model, slot, after) then return false, '絞り込み条件が無効です。' end

  local rows = getCatalogPage(model, slot, after, browsePageSize + 1)
  local nextCursor
  if #rows > browsePageSize then
    rows[browsePageSize + 1] = nil
    nextCursor = rows[browsePageSize].id
  end
  return { entries = rows, nextCursor = nextCursor }
end)
