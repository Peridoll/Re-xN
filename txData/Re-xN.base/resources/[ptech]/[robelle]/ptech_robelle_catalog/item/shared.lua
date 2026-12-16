local slots = {
  head = { prop = { [0] = true } },
  torso = { component = { [3] = true, [8] = true, [10] = true, [11] = true } },
  legs = { component = { [4] = true } },
  feet = { component = { [6] = true } },
}

local function isIndex(value)
  return type(value) == 'number' and value >= 0 and value <= 10000 and value % 1 == 0
end

function RobelleClothingPiece(piece)
  if type(piece) ~= 'table' then return false end
  local slot = slots[piece.slot]
  if not slot or type(piece.variations) ~= 'table' then return false end
  if type(piece.label) ~= 'string' or #piece.label < 1 or #piece.label > 80 or
      type(piece.weight) ~= 'number' or piece.weight < 0 or piece.weight > 20000 or piece.weight % 1 ~= 0 then return false end
  if piece.model ~= 'mp_m_freemode_01' and piece.model ~= 'mp_f_freemode_01' then return false end
  if #piece.variations < 1 or #piece.variations > 4 then return false end
  local seen = {}
  for i = 1, #piece.variations do
    local value = piece.variations[i]
    local allowed = type(value) == 'table' and slot[value.kind]
    if not allowed or not allowed[value.id] or seen[value.id] or
        type(value.collection) ~= 'string' or #value.collection > 128 or
        not isIndex(value.drawable) or not isIndex(value.texture) then
      return false
    end
    seen[value.id] = true
  end
  return true
end

function RobelleClothingOutfit(pieces)
  if type(pieces) ~= 'table' or #pieces < 2 or #pieces > 4 then return false end
  local used, model = {}, nil
  for i = 1, #pieces do
    local piece = pieces[i]
    if not RobelleClothingPiece(piece) or used[piece.slot] or (model and model ~= piece.model) then return false end
    used[piece.slot] = true
    model = piece.model
  end
  return model
end
