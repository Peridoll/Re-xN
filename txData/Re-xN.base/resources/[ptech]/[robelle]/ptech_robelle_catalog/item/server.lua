local coreName = 'ptech_pokit_core'
local core = exports[coreName]
local fittingName = 'ptech_robelle_fitting'
local clothingItem, outfitItem = 'pokit_clothing', 'pokit_outfit'

local function getEntry(source, slot)
  if type(slot) ~= 'number' or slot < 1 or slot % 1 ~= 0 then return end
  local entry = core:GetSlot(source, slot)
  if entry and entry.count == 1 and type(entry.metadata) == 'table' then return entry end
end

local function makeClothing(piece)
  return {
    name = clothingItem,
    metadata = { label = piece.label, weight = piece.weight, pokitClothing = piece },
  }
end

local function hasInventoryAction(name)
  for _, action in ipairs(core:GetInventoryExports()) do
    if action == name then return true end
  end
  return false
end

local function equip(source, slot, remove)
  if not hasInventoryAction('SetClothingEquipment') then return false, 'clothing_unavailable' end
  local entry = getEntry(source, slot)
  if not entry then return false, 'invalid_clothing' end
  local id, model
  if entry.name == clothingItem and RobelleClothingPiece(entry.metadata.pokitClothing) then
    id = entry.metadata.pokitClothing.slot
    model = entry.metadata.pokitClothing.model
  elseif entry.name == outfitItem and RobelleClothingOutfit(entry.metadata.pokitOutfit) then
    id = 'outfit'
    model = entry.metadata.pokitOutfit[1].model
  end
  if not id then return false, 'invalid_clothing' end
  local ped = GetPlayerPed(source)
  if ped == 0 or GetEntityHealth(ped) <= 0 or GetEntityModel(ped) ~= joaat(model) or Player(source).state.invBusy then
    return false, 'cannot_equip'
  end
  local mark = entry.metadata.pockitEquipment
  local worn = type(mark) == 'table' and mark.id == id
  if remove == true and not worn then return false, 'invalid_clothing' end
  local function apply()
    return core:SetClothingEquipment(source, id, slot, remove == true) == true, 'cannot_equip'
  end
  if (worn and remove ~= true) or GetResourceState(fittingName) ~= 'started' then return apply() end

  local fitting = exports[fittingName]
  local token, waitMs = fitting:Begin(source)
  if not token then
    if waitMs == 'unavailable' then return apply() end
    return false, 'fitting_cancelled'
  end
  Wait(waitMs)

  if GetResourceState(fittingName) ~= 'started' then return false, 'fitting_cancelled' end
  local current = getEntry(source, slot)
  if not fitting:IsReady(source, token) or not current or current.name ~= entry.name or
      not table.matches(current.metadata, entry.metadata) then
    fitting:Finish(source, token)
    return false, 'fitting_cancelled'
  end
  local called, success, reason = pcall(apply)
  local fittingDelay = fitting:Finish(source, token)
  if not called then error(success, 0) end
  return success, reason, fittingDelay
end

local function pack(source, slots)
  if not hasInventoryAction('ReplaceClothingItems') then return false, 'clothing_unavailable' end
  if type(slots) ~= 'table' or #slots < 2 or #slots > 4 then return false, 'invalid_outfit' end
  local inputs, pieces = {}, {}
  local weight = 0
  for i = 1, #slots do
    local entry = getEntry(source, slots[i])
    local piece = entry and entry.metadata.pokitClothing
    if not entry or entry.name ~= clothingItem or not RobelleClothingPiece(piece) then return false, 'invalid_clothing' end
    inputs[i], pieces[i] = entry, piece
    weight = weight + entry.weight
  end
  if not RobelleClothingOutfit(pieces) then return false, 'invalid_outfit' end
  return core:ReplaceClothingItems(source, inputs, {
    { name = outfitItem, metadata = { weight = weight, pokitOutfit = pieces } },
  })
end

local function unpackOutfit(source, slot)
  if not hasInventoryAction('ReplaceClothingItems') then return false, 'clothing_unavailable' end
  local entry = getEntry(source, slot)
  local pieces = entry and entry.metadata.pokitOutfit
  if not entry or entry.name ~= outfitItem or not RobelleClothingOutfit(pieces) then return false, 'invalid_outfit' end
  local outputs = {}
  for i = 1, #pieces do outputs[i] = makeClothing(pieces[i]) end
  return core:ReplaceClothingItems(source, { entry }, outputs)
end

local function give(source, piece)
  if not hasInventoryAction('AddItem') then return false, 'clothing_unavailable' end
  if not RobelleClothingPiece(piece) then return false, 'invalid_clothing' end
  local item = makeClothing(piece)
  return core:AddItem(source, item.name, 1, item.metadata)
end

for name, handler in pairs({
  EquipClothing = equip, PackClothing = pack, UnpackClothing = unpackOutfit, GiveClothing = give,
}) do
  exports(name, function(...)
    if GetInvokingResource() ~= coreName then return false end
    return handler(...)
  end)
end

local starter = {
  torso = { label = '上着', weight = 400, ids = { 3, 8, 11 } },
  legs = { label = 'ズボン', weight = 500, ids = { 4 } },
  feet = { label = '靴', weight = 600, ids = { 6 } },
}

lib.addCommand('pokitgiveclothing', {
  help = '動作確認用の服を自分の荷物欄に追加します',
  restricted = 'group.admin',
  params = { { name = 'slot', type = 'string', help = 'torso / legs / feet' } },
}, function(source, args)
  if source == 0 then return end
  local template, ped = starter[args.slot], GetPlayerPed(source)
  local model = ped ~= 0 and GetEntityModel(ped)
  model = model == joaat('mp_m_freemode_01') and 'mp_m_freemode_01' or
    model == joaat('mp_f_freemode_01') and 'mp_f_freemode_01' or nil
  local ok
  if template and model then
    local variations = {}
    for i, id in ipairs(template.ids) do
      variations[i] = { kind = 'component', id = id, collection = '', drawable = 0, texture = 0 }
    end
    ok = core:GiveClothing(source, {
      slot = args.slot, model = model, label = template.label, weight = template.weight,
      variations = variations,
    })
  end
  TriggerClientEvent('ox_lib:notify', source, {
    type = ok and 'success' or 'error',
    description = ok and '服を追加しました。' or '服を追加できません。空き枠と部位を確認してください。',
  })
end)
