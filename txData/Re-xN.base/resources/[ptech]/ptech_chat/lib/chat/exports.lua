function PTechChatExport(name, handler)
  exports(name, handler)
  AddEventHandler('__cfx_export_chat_' .. name, function(resolve)
    resolve(handler)
  end)
end
