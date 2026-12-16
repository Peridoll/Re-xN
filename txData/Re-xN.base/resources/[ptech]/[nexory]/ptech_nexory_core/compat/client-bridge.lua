local legacy = GetCurrentResourceName()
local keybinds = {}
local operations = {
  keybind = function(options) keybinds[options.name] = lib.addKeybind(options) end,
  keybindDisable = function(name, disabled)
    local keybind = keybinds[name]
    if keybind then keybind:disable(disabled) end
  end,
  keybindCurrentKey = function(name)
    local keybind = keybinds[name]
    return keybind and keybind.currentKey or ''
  end,
  command = RegisterCommand,
  mapping = RegisterKeyMapping
}

if legacy == 'qbx_hud' then
  operations.message = SendNUIMessage
  operations.focus = SetNuiFocus
  operations.readKvp = GetResourceKvpString
  operations.writeKvp = SetResourceKvp
end

exports('NexoryClientTransport', function(operation, ...)
  if GetInvokingResource() ~= 'ptech_nexory_core' then return end
  local handler = operations[operation]
  if handler then return handler(...) end
end)
