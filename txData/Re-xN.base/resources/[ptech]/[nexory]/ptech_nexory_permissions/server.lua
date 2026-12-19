local resource = GetCurrentResourceName()
local policyFile = 'roles.json'
local roles = {}

local function matches(value, pattern)
  return type(value) == 'string' and value:match(pattern) ~= nil
end

local function array(value, label)
  assert(type(value) == 'table', label .. ' must be an array')
  local count = 0
  for key in pairs(value) do
    assert(type(key) == 'number' and key % 1 == 0 and key >= 1 and key <= #value, label .. ' must be an array')
    count = count + 1
  end
  assert(count == #value, label .. ' must be an array')
  return ipairs(value)
end

local function loadRoles()
  local raw = assert(LoadResourceFile(resource, policyFile), 'Missing ' .. policyFile)
  local policy = json.decode(raw)
  assert(type(policy) == 'table' and policy.version == 1 and type(policy.roles) == 'table', 'Invalid policy version or roles')
  local loaded = {}
  for name, role in pairs(policy.roles) do
    assert(matches(name, '^[%w_%-]+$') and type(role) == 'table', 'Invalid role name or definition')
    assert(role.ace == nil or matches(role.ace, '^[%w_.%-]+$'), 'Invalid ACE in ' .. name)
    assert(role.ace or role.members, 'Missing ACE or members in ' .. name)
    local grants, members = {}, {}
    for _, grant in array(role.grants, name .. '.grants') do
      assert(type(grant) == 'table' and matches(grant.action, '^[%w_.%-]+$'), 'Invalid action in ' .. name)
      assert(grant.resource == nil or matches(grant.resource, '^[%w_.%-]+$'), 'Invalid resource in ' .. name)
      assert(not (grant.resource and grant.folder), 'Use one scope per grant in ' .. name)
      if grant.folder ~= nil then
        local groups = {}
        assert(type(grant.folder) == 'string', 'Invalid folder in ' .. name)
        for group in grant.folder:gmatch('%[[%w_.%-]+%]') do groups[#groups + 1] = group end
        assert(#groups > 0 and table.concat(groups, '/') == grant.folder, 'Invalid folder in ' .. name)
      end
      local action = grants[grant.action] or {}
      action[#action + 1] = grant
      grants[grant.action] = action
    end
    if role.members ~= nil then
      for _, member in array(role.members, name .. '.members') do
        assert(type(member) == 'table' and matches(member.identifier, '^[%w_]+:[%w_%-]+$'),
          'Invalid player identifier in ' .. name)
        local expiresAt = member.expiresAt
        assert(expiresAt == nil or (type(expiresAt) == 'number' and expiresAt % 1 == 0 and expiresAt > 0),
          'Invalid expiration in ' .. name)
        local identifier = member.identifier:lower()
        assert(members[identifier] == nil, 'Duplicate member in ' .. name)
        members[identifier] = expiresAt or false
      end
    end
    loaded[#loaded + 1] = { ace = role.ace, members = members, grants = grants }
  end
  return loaded
end

local function reload()
  local ok, loaded = pcall(loadRoles)
  if not ok then
    print(('[Nexory Permissions] %s: %s'):format(policyFile, loaded))
    return
  end
  roles = loaded
  print(('[Nexory Permissions] Loaded %d roles'):format(#roles))
end

local function activeGrants(player)
  local grants = {}
  if type(player) ~= 'number' or player <= 0 or player % 1 ~= 0 then return grants end
  local identifiers, now = nil, os.time()
  for _, role in ipairs(roles) do
    local active = role.ace and IsPlayerAceAllowed(player, role.ace)
    if not active and next(role.members) then
      identifiers = identifiers or GetPlayerIdentifiers(player)
      for _, identifier in ipairs(identifiers) do
        local expiry = role.members[identifier:lower()]
        if expiry == false or (expiry and expiry > now) then
          active = true
          break
        end
      end
    end
    if active then grants[#grants + 1] = role.grants end
  end
  return grants
end

local function allows(grants, action, target, folder)
  for _, role in ipairs(grants) do
    for _, grant in ipairs(role[action] or {}) do
      if grant.resource then
        if grant.resource == target then return true end
      elseif grant.folder then
        if folder:sub(1, #grant.folder + 1) == grant.folder .. '/' then return true end
      else
        return true
      end
    end
  end
  return false
end

local function resourceFolder(target)
  if not target then return '' end
  local path = (GetResourcePath(target) or ''):gsub('\\', '/')
  return path:match('/resources/(.+)/[^/]+$') or ''
end

exports('IsAllowed', function(player, action, target)
  if type(action) ~= 'string' or (target ~= nil and not matches(target, '^[%w_.%-]+$')) then return false end
  local grants = activeGrants(player)
  return allows(grants, action, target, resourceFolder(target) .. '/')
end)

exports('GetAccess', function(player, actions, targets)
  local grants = activeGrants(player)
  local function access(target)
    local folder, result = resourceFolder(target) .. '/', {}
    for _, action in ipairs(actions) do
      result[action] = allows(grants, action, target, folder)
    end
    return result
  end
  local resources = {}
  for _, target in ipairs(targets) do
    resources[target] = access(target)
  end
  return { global = access(), resources = resources }
end)

RegisterCommand('ptech_permissions_reload', function(player)
  if player == 0 then reload() end
end, true)

reload()
