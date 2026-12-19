local prefix = 'pokit_wardrobe:'
local core = exports.ptech_pokit_core
local applying = {}
local order = { 'head', 'torso', 'legs', 'feet' }
local slots = { head = true, torso = true, legs = true, feet = true }
local models = { mp_m_freemode_01 = true, mp_f_freemode_01 = true }
local catalog = exports.ptech_robelle_catalog

local function license(player)
  return GetPlayerIdentifierByType(player, 'license')
end

local function getAccount(identity)
  if not identity or not RobelleClothingSchemaReady then return end
  return MySQL.scalar.await('SELECT id FROM pokit_wardrobe_accounts WHERE game_hash = SHA2(?, 256)', { identity })
end

local function modelFor(player)
  local ped = GetPlayerPed(player)
  if ped == 0 or GetEntityHealth(ped) <= 0 then return end
  local model = GetEntityModel(ped)
  for _, name in ipairs({ 'mp_m_freemode_01', 'mp_f_freemode_01' }) do
    if model == joaat(name) then return name end
  end
end

local function sameVariation(left, right)
  return left.kind == right.kind and left.id == right.id and left.collection == right.collection
    and left.drawable == right.drawable and left.texture == right.texture
end

local function matches(piece, wanted)
  if piece.model ~= wanted.model or piece.slot ~= wanted.slot or #piece.variations < #wanted.variations then
    return false
  end
  for _, expected in ipairs(wanted.variations) do
    local found
    for _, value in ipairs(piece.variations) do
      if sameVariation(expected, value) then found = true break end
    end
    if not found then return false end
  end
  return true
end

local function inventory(player, model)
  local inventoryData = core:GetInventory(player)
  local items = inventoryData and inventoryData.items
  if type(items) ~= 'table' then return end
  local entries, current = {}, {}
  for slot, entry in pairs(items) do
    local metadata = entry.metadata
    if entry.count == 1 and type(metadata) == 'table' then
      local mark = metadata.pockitEquipment
      local worn = type(mark) == 'table' and mark.owner == inventoryData.owner
      if entry.name == 'pokit_clothing' then
        local piece = metadata.pokitClothing
        if RobelleClothingPiece(piece) and piece.model == model then
          worn = worn and mark.id == piece.slot
          entries[#entries + 1] = { slot = slot, pieces = { piece }, worn = worn }
          if worn then current[piece.slot] = piece end
        end
      elseif entry.name == 'pokit_outfit' and RobelleClothingOutfit(metadata.pokitOutfit) == model then
        worn = worn and mark.id == 'outfit'
        entries[#entries + 1] = { slot = slot, pieces = metadata.pokitOutfit, worn = worn, bundle = true }
      end
    end
  end
  table.sort(entries, function(left, right) return left.slot < right.slot end)
  for _, entry in ipairs(entries) do
    if entry.worn and entry.bundle then
      for _, piece in ipairs(entry.pieces) do
        current[piece.slot] = current[piece.slot] or piece
      end
    end
  end
  return entries, current
end

lib.callback.register(prefix .. 'link', function(player, code)
  if not RobelleClothingSchemaReady then return false, 'データベースを準備中です。' end
  local identity = license(player)
  if not identity or type(code) ~= 'string' or #code ~= 24 or not code:match('^[a-fA-F0-9]+$') then
    return false, 'Webで発行した連携コードを入力してください。'
  end
  local ok, affected = pcall(MySQL.update.await, [[
    UPDATE IGNORE pokit_wardrobe_accounts
       SET game_hash = SHA2(?, 256), link_hash = NULL, link_expires_at = NULL
     WHERE link_hash = SHA2(LOWER(?), 256) AND link_expires_at > CURRENT_TIMESTAMP
       AND game_hash IS NULL
  ]], { identity, code })
  if not ok or affected ~= 1 then return false, 'コードの有効期限と、既存の連携を確認してください。' end
  return true, 'ワードローブのWebアカウントを連携しました。'
end)

lib.callback.register(prefix .. 'list', function(player)
  local account = getAccount(license(player))
  if not account then return false end
  local rows = MySQL.query.await([[
    SELECT id, label, model FROM pokit_wardrobe_outfits WHERE account_id = ? ORDER BY id DESC LIMIT 200
  ]], { account })
  return true, rows or {}
end)

local function validLabel(label)
  label = type(label) == 'string' and label:match('^%s*(.-)%s*$') or ''
  local size = utf8.len(label)
  if size and size >= 1 and size <= 80 and not label:find('%c') then return label end
end

local function insertOutfit(account, label, model, piecesJson)
  local changed = MySQL.update.await([[
    INSERT IGNORE INTO pokit_wardrobe_outfits (account_id, label, model, pieces_json)
    SELECT a.id, ?, ?, ? FROM pokit_wardrobe_accounts a
      LEFT JOIN pokit_wardrobe_outfits o ON o.account_id = a.id
     WHERE a.id = ? GROUP BY a.id HAVING COUNT(o.id) < 200
  ]], { label, model, piecesJson, account })
  if changed ~= 1 then return false, 'コーデ名が重複しているか、200件に達しています。' end
  return true
end

lib.callback.register(prefix .. 'save', function(player, label)
  local identity = license(player)
  local account = getAccount(identity)
  if not account or identity ~= license(player) then return false, '先にWebアカウントを連携してください。' end
  label = validLabel(label)
  if not label then return false, 'コーデ名は1〜80文字で入力してください。' end
  local model = modelFor(player)
  if not model then return false, '対応キャラクターで実行してください。' end
  local _, current = inventory(player, model)
  local pieces = {}
  for _, slot in ipairs(order) do
    if current and current[slot] then pieces[#pieces + 1] = current[slot] end
  end
  if #pieces == 0 then return false, '装備中のRobelle衣装がありません。' end
  local ok, message = insertOutfit(account, label, model, json.encode(pieces))
  if not ok then return false, message end
  return true, '着用中のRobelle衣装を保存しました。'
end)

local function plan(entries, pieces)
  local wanted, selected, satisfied = {}, {}, {}
  for _, piece in ipairs(pieces) do
    if not RobelleClothingPiece(piece) or wanted[piece.slot] then return end
    wanted[piece.slot] = piece
  end

  -- Prefer one exact bundle when the player already owns the whole outfit.
  for _, entry in ipairs(entries) do
    if entry.bundle and #entry.pieces == #pieces then
      local exact = true
      for _, piece in ipairs(entry.pieces) do
        local expected = wanted[piece.slot]
        if not expected or not matches(piece, expected) then exact = false break end
      end
      if exact then
        local result = { entry }
        if entry.worn then
          for _, loose in ipairs(entries) do
            local piece = loose.pieces[1]
            local expected = wanted[piece.slot]
            if loose.worn and not loose.bundle and expected and not matches(piece, expected) then
              result[#result + 1] = { slot = loose.slot, pieces = loose.pieces, remove = true }
            end
          end
        end
        return result
      end
    end
  end

  for _, piece in ipairs(pieces) do
    for _, entry in ipairs(entries) do
      if not entry.bundle and matches(entry.pieces[1], piece) then
        selected[#selected + 1] = entry
        satisfied[piece.slot] = true
        break
      end
    end
    if not satisfied[piece.slot] then return end
  end
  return selected
end

local function apply(player, id, identity)
  local account = getAccount(identity)
  if not account then return false, '先にWebアカウントを連携してください。' end
  local outfit = MySQL.single.await([[
    SELECT model, pieces_json FROM pokit_wardrobe_outfits WHERE id = ? AND account_id = ?
  ]], { id, account })
  if not outfit or identity ~= license(player) then return false, 'コーデが見つかりません。' end
  if modelFor(player) ~= outfit.model then return false, '対応キャラクターモデルが異なります。' end
  local pieces = json.decode(outfit.pieces_json)
  local entries = inventory(player, outfit.model)
  local selected = entries and type(pieces) == 'table' and plan(entries, pieces)
  if not selected or #selected < 1 then
    return false, '必要な衣装を持ち物に揃えてください。対応する一式か、部位ごとのアイテムが必要です。'
  end

  for index, entry in ipairs(selected) do
    -- Recheck each slot as the normal clothing flow may yield during fitting.
    local success, fittingDelay = false, nil
    if identity == license(player) and modelFor(player) == outfit.model then
      local actual = core:GetSlot(player, entry.slot)
      local metadata = actual and actual.metadata
      local current = metadata and (entry.bundle and metadata.pokitOutfit or { metadata.pokitClothing })
      if type(current) == 'table' and #current == #entry.pieces then
        success = true
        for i, piece in ipairs(current) do
          if not RobelleClothingPiece(piece) or not matches(piece, entry.pieces[i])
            or not matches(entry.pieces[i], piece) then success = false break end
        end
      end
      if success then
        local equipped, _, delay = core:EquipClothing(player, entry.slot, entry.remove == true)
        success, fittingDelay = equipped == true, delay
      end
    end
    if not success then
      return false, ('着替えが中断されました。%d/%d 件まで反映しました。'):format(index - 1, #selected)
    end
    if index < #selected and fittingDelay and fittingDelay > 0 then
      Wait(fittingDelay)
    end
  end
  return true, 'ワードローブのコーデを反映しました。'
end

lib.callback.register(prefix .. 'apply', function(player, id)
  local identity = license(player)
  if not identity or type(id) ~= 'number' or id % 1 ~= 0 or id < 1 or id > 4294967295 then
    return false, 'コーデが無効です。'
  end
  if applying[identity] then return false, '着替え中です。' end
  applying[identity] = true
  local called, result, message = pcall(apply, player, id, identity)
  applying[identity] = nil
  if not called then
    print(('[Robelle Wardrobe] apply failed: %s'):format(result))
    return false, '着替え中にエラーが発生しました。持ち物と装備欄を確認してください。'
  end
  return result, message
end)

local function integer(value, min, max)
  return type(value) == 'number' and value >= min and value <= max and value % 1 == 0
end

local function decodePieces(value)
  local ok, decoded = pcall(json.decode, value)
  return ok and type(decoded) == 'table' and decoded or nil
end

local function registerApp(name, handler, requiresAccount)
  lib.callback.register(prefix .. name, function(player, payload)
    if not RobelleClothingSchemaReady then return false, 'ワードローブの準備中です。' end
    local identity = license(player)
    if not identity then return false, 'キャラクターの読み込みをお待ちください。' end
    local called, result, message = pcall(function()
      local account = requiresAccount and getAccount(identity)
      if requiresAccount and (not account or identity ~= license(player)) then
        return false, '先にWebアカウントと連携してください。'
      end
      return handler(player, payload, account, identity)
    end)
    if called then return result, message end
    print(('[Robelle Wardrobe] %s: %s'):format(name, result))
    return false, '処理できませんでした。もう一度お試しください。'
  end)
end

registerApp('appState', function(player, _, _, identity)
  local account = getAccount(identity)
  if identity ~= license(player) then return false, 'キャラクターの読み込みをお待ちください。' end
  local result = { linked = account and true or false, model = modelFor(player), outfits = {} }
  if not account then return result end
  result.outfits = MySQL.query.await([[
    SELECT id, label, model, pieces_json FROM pokit_wardrobe_outfits WHERE account_id = ? ORDER BY id DESC LIMIT 200
  ]], { account }) or {}
  if identity ~= license(player) then return false, 'キャラクターの読み込みをお待ちください。' end
  for _, outfit in ipairs(result.outfits) do
    outfit.pieces = decodePieces(outfit.pieces_json) or {}
    outfit.pieces_json = nil
  end
  return result
end)

local function catalogLabel(entry)
  if entry.label and entry.label ~= '' then return entry.label end
  return ('%s #%d'):format(entry.collection ~= '' and entry.collection or 'GTA標準', entry.drawable)
end

registerApp('appCatalog', function(_, payload)
  if type(payload) ~= 'table' or not models[payload.model] or not slots[payload.slot]
    or not integer(payload.after, 0, 4294967295) then return false, 'カタログの絞り込み条件が無効です。' end
  local word = type(payload.q) == 'string' and payload.q:match('^%s*(.-)%s*$') or ''
  if #word > 320 or (utf8.len(word) or 81) > 80 then return false, '検索語は80文字以内で入力してください。' end
  local rows = MySQL.query.await([[
    SELECT id, model, slot, component, collection, drawable, textures, label, category, image_url
    FROM pokit_clothing_catalog WHERE active = 1 AND model = ? AND slot = ? AND id > ?
      AND (? = '' OR LOCATE(?, CONCAT_WS(' ', label, category, collection, drawable)) > 0)
    ORDER BY id LIMIT 51
  ]], { payload.model, payload.slot, payload.after, word, word }) or {}
  local nextId
  if #rows > 50 then
    rows[51] = nil
    nextId = rows[50].id
  end
  for _, entry in ipairs(rows) do entry.label = catalogLabel(entry) end
  return { items = rows, next = nextId }
end)

registerApp('appSave', function(player, payload, account, identity)
  if type(payload) ~= 'table' then return false, 'コーデの入力内容を確認してください。' end
  local label = validLabel(payload.label)
  if not label then return false, 'コーデ名は1〜80文字で入力してください。' end
  local model, picks = payload.model, payload.picks
  if not models[model] or type(picks) ~= 'table' or #picks < 1 or #picks > 4 then
    return false, '対応モデルの衣装を1〜4点選択してください。'
  end
  local pieces, used = {}, {}
  for i = 1, #picks do
    local pick = picks[i]
    if type(pick) ~= 'table' or not integer(pick.id, 1, 4294967295) or not integer(pick.texture, 0, 10000) then
      return false, '衣装と色柄を確認してください。'
    end
    local entry = catalog:GetCatalogEntry(pick.id)
    if not entry or entry.model ~= model or used[entry.slot] or pick.texture >= entry.textures then
      return false, '同じ部位の重複や、利用できない衣装・色柄があります。'
    end
    local name = catalogLabel(entry)
    while #name > 80 do name = name:sub(1, utf8.offset(name, -1) - 1) end
    local piece = {
      catalogId = entry.id, model = model, slot = entry.slot, label = name, weight = 0,
      variations = { {
        kind = entry.kind, id = entry.component, collection = entry.collection,
        drawable = entry.drawable, texture = pick.texture,
      } },
    }
    if not RobelleClothingPiece(piece) then return false, '利用できない衣装が含まれています。' end
    used[entry.slot], pieces[i] = true, piece
  end
  if identity ~= license(player) then return false, 'キャラクターの読み込みをお待ちください。' end
  return insertOutfit(account, label, model, json.encode(pieces))
end, true)

registerApp('appImport', function(player, payload, account, identity)
  if type(payload) ~= 'table' then return false, 'コーデコードを確認してください。' end
  local code = type(payload.code) == 'string' and payload.code:match('^%s*(.-)%s*$'):lower() or ''
  if #code ~= 27 or not code:match('^rw%-[a-f0-9]+$') then return false, 'コーデコードの形式を確認してください。' end
  local label = validLabel(payload.label)
  if not label then return false, 'コーデ名は1〜80文字で入力してください。' end
  local outfit = MySQL.single.await([[
    SELECT o.model, o.pieces_json FROM pokit_wardrobe_codes c
    JOIN pokit_wardrobe_outfits o ON o.id = c.outfit_id
    WHERE c.code_hash = SHA2(?, 256) AND c.expires_at > CURRENT_TIMESTAMP
  ]], { code })
  if not outfit or identity ~= license(player) then return false, 'コーデコードが無効か、期限が切れています。' end
  return insertOutfit(account, label, outfit.model, outfit.pieces_json)
end, true)

registerApp('appDelete', function(_, id, account)
  if not integer(id, 1, 4294967295) then return false, 'コーデIDが無効です。' end
  if MySQL.update.await('DELETE FROM pokit_wardrobe_outfits WHERE id = ? AND account_id = ?', { id, account }) ~= 1 then
    return false, 'コーデが見つかりません。'
  end
  return true
end, true)

registerApp('appPack', function(player, id, account, identity)
  if not integer(id, 1, 4294967295) then return false, 'コーデIDが無効です。' end
  local outfit = MySQL.single.await([[
    SELECT model, pieces_json FROM pokit_wardrobe_outfits WHERE id = ? AND account_id = ?
  ]], { id, account })
  if not outfit or identity ~= license(player) then return false, 'コーデが見つかりません。' end
  if applying[identity] then return false, '着替えが終わってからお試しください。' end
  if modelFor(player) ~= outfit.model then return false, '対応キャラクターモデルが異なります。' end
  local pieces = decodePieces(outfit.pieces_json)
  if not pieces or RobelleClothingOutfit(pieces) ~= outfit.model then
    return false, '着替えキットには同じモデルの衣装が2点以上必要です。'
  end
  local entries = inventory(player, outfit.model)
  local selected = entries and plan(entries, pieces)
  if not selected then return false, 'コーデと同じ色柄の服を所持品に揃えてください。' end
  if selected[1].bundle then return false, 'このコーデの着替えキットをすでに所持しています。' end
  local chosen = {}
  for i, entry in ipairs(selected) do
    if entry.worn then return false, '選んだ服を装備欄から外してからお試しください。' end
    chosen[i] = entry.slot
  end
  if not core:PackClothing(player, chosen) then return false, '服をまとめられませんでした。所持品を確認してください。' end
  return true, '服を着替えキットにまとめました。'
end, true)
