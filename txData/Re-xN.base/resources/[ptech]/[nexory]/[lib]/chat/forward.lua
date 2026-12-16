local core = exports.ptech_nexory_core
local names = IsDuplicityVersion()
  and { 'addMessage', 'registerMessageHook', 'registerMode' }
  or { 'addMessage', 'addSuggestion' }

for _, name in ipairs(names) do
  exports(name, function(...)
    return core:InvokeLegacyChat(GetInvokingResource(), name, ...)
  end)
end
