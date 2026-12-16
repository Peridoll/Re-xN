local handlers = {}

function PTechChatExport(name, handler)
  handlers[name] = handler
  exports(name, function(...)
    return handler(GetInvokingResource(), ...)
  end)
end

exports('InvokeLegacyChat', function(caller, name, ...)
  if GetInvokingResource() ~= 'chat' then return end
  local handler = handlers[name]
  if handler then return handler(caller, ...) end
end)
