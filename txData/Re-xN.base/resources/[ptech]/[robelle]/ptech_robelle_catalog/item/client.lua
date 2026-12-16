local coreName = 'ptech_pokit_core'
local core = exports[coreName]
local appearanceName = 'ptech_robelle_core'
local appearance = exports[appearanceName]
local fittingName = 'ptech_robelle_fitting'
local baseline, lastPed, editing = {}, nil, false
local refreshPending = false

local function getItems()
  if GetResourceState(coreName) ~= 'started' then return end
  local ok, items = pcall(function() return core:GetPlayerItems() end)
  if ok then return items end
end

local function setVariation(ped, value)
  if value.component_id then
    appearance:setPedComponent(ped, value)
  else
    appearance:setPedProp(ped, value)
  end
end

local function restore()
  if lastPed == PlayerPedId() and GetResourceState(appearanceName) == 'started' then
    for _, value in pairs(baseline) do setVariation(lastPed, value) end
  end
  baseline, lastPed = {}, nil
end

local function resolveVariations(ped, piece)
  if GetEntityModel(ped) ~= joaat(piece.model) then return end
  local values = {}
  for i, value in ipairs(piece.variations) do
    local id, collection = value.id, value.collection
    if value.kind == 'component' then
      local drawable = GetPedDrawableGlobalIndexFromCollection(ped, id, collection, value.drawable)
      if drawable < 0 or not IsPedComponentVariationValid(ped, id, drawable, value.texture) then return end
      values[i] = { component_id = id, drawable = drawable, texture = value.texture }
    else
      local drawable = GetPedPropGlobalIndexFromCollection(ped, id, collection, value.drawable)
      if drawable < 0 or value.texture >= GetNumberOfPedPropTextureVariations(ped, id, drawable) then return end
      values[i] = { prop_id = id, drawable = drawable, texture = value.texture }
    end
  end
  return values
end

local function refresh()
  if editing or GetResourceState(appearanceName) ~= 'started' then return end
  if GetResourceState(fittingName) == 'started' then
    local delay = exports[fittingName]:TimeUntilClosed()
    if delay > 0 then
      if not refreshPending then
        refreshPending = true
        SetTimeout(delay, function()
          refreshPending = false
          refresh()
        end)
      end
      return
    end
  end
  local items = getItems()
  if not items then return end
  local ped = PlayerPedId()
  if ped == 0 then return end
  local pieces, overrides = {}, {}
  for _, entry in pairs(items) do
    local meta = entry.metadata
    local mark = meta and meta.pockitEquipment
    if type(mark) == 'table' then
      if entry.name == 'pokit_outfit' and mark.id == 'outfit' and RobelleClothingOutfit(meta.pokitOutfit) then
        for _, piece in ipairs(meta.pokitOutfit) do pieces[piece.slot] = piece end
      elseif entry.name == 'pokit_clothing' and RobelleClothingPiece(meta.pokitClothing) and mark.id == meta.pokitClothing.slot then
        overrides[mark.id] = meta.pokitClothing
      end
    end
  end
  for id, piece in pairs(overrides) do pieces[id] = piece end

  if lastPed ~= ped then baseline = {} end
  lastPed = ped
  local nextBaseline, nextVariations = {}, {}
  for _, piece in pairs(pieces) do
    local values = resolveVariations(ped, piece)
    for _, value in ipairs(values or {}) do
      local id = value.component_id or value.prop_id
      local key = value.component_id and id or id + 100
      local original = baseline[key]
      if not original then
        if value.component_id then
          original = { component_id = id, drawable = GetPedDrawableVariation(ped, id), texture = GetPedTextureVariation(ped, id) }
        else
          original = { prop_id = id, drawable = GetPedPropIndex(ped, id), texture = GetPedPropTextureIndex(ped, id) }
        end
      end
      nextBaseline[key], nextVariations[key] = original, value
    end
  end
  for key, old in pairs(baseline) do
    if not nextBaseline[key] then setVariation(ped, old) end
  end
  for _, value in pairs(nextVariations) do setVariation(ped, value) end
  baseline = nextBaseline
end

AddEventHandler('ox_inventory:updateInventory', refresh)
AddEventHandler('ptech_robelle_core:appearanceChanging', restore)
AddEventHandler('ptech_robelle_core:appearanceUpdated', function()
  baseline, lastPed = {}, nil
  refresh()
end)
AddEventHandler('ptech_robelle_core:customizationStart', function()
  editing = true
  restore()
end)
AddEventHandler('ptech_robelle_core:customizationEnd', function()
  editing = false
  refresh()
end)
AddEventHandler('QBCore:Client:OnPlayerUnload', function()
  restore()
  editing = false
end)
lib.onCache('ped', function() SetTimeout(0, refresh) end)
AddEventHandler('onClientResourceStart', function(name)
  if name == GetCurrentResourceName() or name == coreName or name == appearanceName then SetTimeout(0, refresh) end
end)
AddEventHandler('onResourceStop', function(name)
  if name == GetCurrentResourceName() then restore() end
end)

local errors = {
  clothing_unavailable = '服装システムを利用できません。',
  inventory_full = '荷物欄に空きがありません。',
  inventory_busy = '荷物欄を操作中です。もう一度試してください。',
  invalid_clothing = '服を確認できません。装備中の服は先に外してください。',
  invalid_outfit = '同じ体型で部位が異なる服を選んでください。',
  cannot_equip = 'この服を装備できません。体型と装備欄を確認してください。',
  fitting_cancelled = '着替えを中断しました。',
}

local function perform(action, ...)
  if editing or IsEntityDead(PlayerPedId()) then return false end
  local ok, reason = lib.callback.await('ptech_pokit_clothing:' .. action, 350, ...)
  if ok == false then
    lib.notify({ type = 'error', description = errors[reason] or '服装を変更できませんでした。' })
  end
  return ok == true
end

exports('UseClothing', function(slot)
  local items = getItems()
  local entry = items and items[slot]
  return perform('EquipClothing', slot, entry and type(entry.metadata.pockitEquipment) == 'table' or false)
end)

local function selectItems(name, title, multiple)
  local options = {}
  for _, entry in pairs(getItems() or {}) do
    if entry.name == name and not entry.metadata.pockitEquipment then
      options[#options + 1] = {
        value = tostring(entry.slot), label = ('%s（枠 %d）'):format(entry.metadata.label or entry.label, entry.slot),
      }
    end
  end
  table.sort(options, function(a, b) return tonumber(a.value) < tonumber(b.value) end)
  if #options < (multiple and 2 or 1) then
    lib.notify({ type = 'error', description = '操作できるアイテムが足りません。' })
    return
  end
  local result = lib.inputDialog(title, {
    { type = multiple and 'multi-select' or 'select', label = '荷物欄', options = options,
      required = true, maxSelectedValues = multiple and 4 or nil },
  })
  return result and result[1]
end

RegisterCommand('pokitpack', function()
  local selected = selectItems('pokit_clothing', 'コーデにまとめる', true)
  if not selected then return end
  local slots = {}
  for i, slot in ipairs(selected) do slots[i] = tonumber(slot) end
  perform('PackClothing', slots)
end, false)

RegisterCommand('pokitunpack', function()
  local selected = selectItems('pokit_outfit', 'コーデから服を取り出す', false)
  if selected then perform('UnpackClothing', tonumber(selected)) end
end, false)
