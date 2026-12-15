local clothing = 'ptech_pokit_clothing_catalog'

local function forward(name, ...)
  if GetResourceState(clothing) ~= 'started' then return false, 'clothing_unavailable' end
  return exports[clothing][name](nil, ...)
end

if IsDuplicityVersion() then
  for _, name in ipairs({ 'EquipClothing', 'PackClothing', 'UnpackClothing', 'GiveClothing' }) do
    exports(name, function(...) return forward(name, ...) end)
  end
  for _, name in ipairs({ 'EquipClothing', 'PackClothing', 'UnpackClothing' }) do
    lib.callback.register('ptech_pokit_clothing:' .. name, function(source, ...)
      return forward(name, source, ...)
    end)
  end
else
  exports('UseClothing', function(_, item)
    if type(item) ~= 'table' then return false end
    return forward('UseClothing', item.slot)
  end)
end
