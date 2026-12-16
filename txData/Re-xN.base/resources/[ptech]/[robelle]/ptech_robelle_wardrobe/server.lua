local prefix = 'pokit_wardrobe:'
local core = exports.ptech_pokit_core
local applying = {}
local order = { 'head', 'torso', 'legs', 'feet' }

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

lib.callback.register(prefix .. 'save', function(player, label)
  local identity = license(player)
  local account = getAccount(identity)
  if not account or identity ~= license(player) then return false, '先にWebアカウントを連携してください。' end
  label = type(label) == 'string' and label:match('^%s*(.-)%s*$') or ''
  local size = utf8.len(label)
  if not size or size < 1 or size > 80 or label:find('%c') then return false, 'コーデ名は1〜80文字で入力してください。' end
  local model = modelFor(player)
  if not model then return false, '対応キャラクターで実行してください。' end
  local _, current = inventory(player, model)
  local pieces = {}
  for _, slot in ipairs(order) do
    if current and current[slot] then pieces[#pieces + 1] = current[slot] end
  end
  if #pieces == 0 then return false, '装備中のRobelle衣装がありません。' end
  local changed = MySQL.update.await([[
    INSERT IGNORE INTO pokit_wardrobe_outfits (account_id, label, model, pieces_json)
    SELECT a.id, ?, ?, ? FROM pokit_wardrobe_accounts a
      LEFT JOIN pokit_wardrobe_outfits o ON o.account_id = a.id
     WHERE a.id = ? GROUP BY a.id HAVING COUNT(o.id) < 200
  ]], { label, model, json.encode(pieces), account })
  if changed ~= 1 then return false, 'コーデ名が重複しているか、200件に達しています。' end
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
