ResourceManagerCommands = {}

function ResourceManagerCommands.validName(name)
  return type(name) == 'string' and #name <= 80 and name:match('^[%w_.+%-]+$') ~= nil
end

local function registered(owner)
  local entries
  if owner and type(GetResourceCommands) == 'function' then
    local ok, scoped = pcall(GetResourceCommands, owner)
    if ok and type(scoped) == 'table' and next(scoped) then entries = scoped end
  end
  if type(entries) ~= 'table' then entries = GetRegisteredCommands() end

  local commands = {}
  for _, command in pairs(entries or {}) do
    if type(command) == 'table' and (not owner or command.resource == owner)
      and ResourceManagerCommands.validName(command.name) then
      commands[#commands + 1] = command
    end
  end
  return commands
end

function ResourceManagerCommands.listed(owner)
  local commands = {}
  for _, command in ipairs(registered(owner)) do
    if not command.name:match('^[+%-]') then commands[#commands + 1] = command end
  end
  return commands
end

function ResourceManagerCommands.find(name, owner)
  for _, command in ipairs(registered(owner)) do
    if command.name:lower() == name:lower() then return command end
  end
end
