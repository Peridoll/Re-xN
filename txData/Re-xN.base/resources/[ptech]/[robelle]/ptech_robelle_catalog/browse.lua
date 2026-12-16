local prefix = 'pokit_clothing_catalog:'
local rootMenu = 'robelle_catalog'
local listMenu = 'robelle_catalog_list'
local loading = false
local modelLabels = {
  mp_m_freemode_01 = '男性モデル',
  mp_f_freemode_01 = '女性モデル',
}
local slotLabels = {
  face = '顔', mask = 'マスク', hair = '髪型', arms = '腕・手袋', legs = 'パンツ',
  bags = 'バッグ', feet = '靴', neck = '首飾り', inner = 'インナー', armor = '防具',
  decals = 'デカール', torso = '上着', head = '帽子・頭装備', eyes = '眼鏡',
  ears = '耳飾り', mouth = '口元の装飾', lhand = '左手の装飾', rhand = '右手の装飾',
  lwrist = '左手首の装飾', rwrist = '右手首の装飾', hip = '腰の装飾',
  lfoot = '左足の装飾', rfoot = '右足の装飾', phlhand = '左手の小物', phrhand = '右手の小物',
}

local function readCatalog(action, ...)
  if loading then return end
  loading = true
  local ok, data, reason = pcall(lib.callback.await, prefix .. action, false, ...)
  loading = false
  if ok and type(data) == 'table' then return data end
  lib.notify({ type = 'error', description = reason or 'カタログを読み込めませんでした。' })
end

local function showPage(model, slot, parentMenu, cursors, page)
  local result = readCatalog('browsePage', model, slot, cursors[page])
  if not result then
    if not lib.getOpenContextMenu() then lib.showContext(parentMenu) end
    return
  end

  local options = {}
  if page > 1 then
    options[#options + 1] = {
      title = '前のページ',
      icon = 'chevron-left',
      onSelect = function() showPage(model, slot, parentMenu, cursors, page - 1) end,
    }
  end
  if result.nextCursor then
    cursors[page + 1] = result.nextCursor
    options[#options + 1] = {
      title = '次のページ',
      icon = 'chevron-right',
      onSelect = function() showPage(model, slot, parentMenu, cursors, page + 1) end,
    }
  end
  if #result.entries == 0 then
    options[#options + 1] = { title = '登録済みの服がありません。', readOnly = true }
  end
  for _, entry in ipairs(result.entries) do
    local number = ('服番号 %d'):format(entry.drawable)
    local collection = entry.collection == '' and 'GTA標準' or entry.collection
    options[#options + 1] = {
      title = entry.label and entry.label ~= '' and (entry.label .. ' / ' .. number) or number,
      description = ('%s · 色柄 %d種 · ID %d'):format(collection, entry.textures, entry.id),
      readOnly = true,
    }
  end

  lib.registerContext({
    id = listMenu,
    menu = parentMenu,
    title = ('%s / %s / %dページ'):format(modelLabels[model], slotLabels[slot], page),
    options = options,
  })
  lib.showContext(listMenu)
end

local function openCatalog()
  local rows = readCatalog('browseCounts')
  if not rows then return end

  local counts = {}
  for _, entry in ipairs(rows) do
    counts[entry.model] = counts[entry.model] or {}
    counts[entry.model][entry.slot] = tonumber(entry.count)
  end

  local models = {}
  for _, model in ipairs(RobelleCatalogModels) do
    local menu = rootMenu .. '_' .. model
    local options, total = {}, 0
    local modelCounts = counts[model] or {}
    for _, definition in ipairs(RobelleCatalogSlots) do
      local slot = definition.slot
      local count = modelCounts[slot] or 0
      if count > 0 then
        options[#options + 1] = {
          title = slotLabels[slot],
          description = ('%d件'):format(count),
          arrow = true,
          onSelect = function() showPage(model, slot, menu, { 0 }, 1) end,
        }
        total = total + count
      end
    end
    if total == 0 then
      options[1] = { title = '登録済みの服がありません。', readOnly = true }
    end
    lib.registerContext({ id = menu, menu = rootMenu, title = modelLabels[model], options = options })
    models[#models + 1] = { title = modelLabels[model], description = ('%d件'):format(total), menu = menu }
  end

  lib.registerContext({ id = rootMenu, title = 'Robelle 服カタログ', options = models })
  lib.showContext(rootMenu)
end

RegisterNetEvent(prefix .. 'browse', function()
  if source == 65535 then openCatalog() end
end)
