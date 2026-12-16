local stateKey = 'nexory:chatProvider'
local extension = 'ptech_nexory_chat'

local initialState = GetResourceState(extension)
if initialState == 'started' then
  GlobalState[stateKey] = extension
elseif not GlobalState[stateKey] and initialState == 'missing' then
  GlobalState[stateKey] = 'chat'
end

AddEventHandler('ptech_nexory_resource_manager:bootSelection', function(selected)
  if GlobalState[stateKey] then return end

  local state = GetResourceState(extension)
  if state == 'started' or (selected[extension] and state ~= 'missing') then
    GlobalState[stateKey] = extension
  else
    GlobalState[stateKey] = 'chat'
  end
end)

AddEventHandler('onResourceStart', function(name)
  if name == extension and GlobalState[stateKey] ~= extension then
    GlobalState[stateKey] = extension
  end
end)
