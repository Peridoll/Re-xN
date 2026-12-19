local startup = OmniteStartup
local graph = {}
ResourceGraph = graph

function graph.scan()
  local names, providers = startup.catalog()
  local nodes = {}
  for _, name in ipairs(names) do
    local deps, problem = startup.dependencies(name, providers)
    nodes[name] = {
      name = name, dependencies = deps, dependents = {}, problem = problem,
      state = GetResourceState(name), fixed = startup.isProtected(name), locked = startup.isLocked(name)
    }
  end
  for _, name in ipairs(names) do
    local node = nodes[name]
    for _, dep in ipairs(node.dependencies) do
      if nodes[dep] then
        table.insert(nodes[dep].dependents, name)
      else
        node.problem = node.problem or ('依存先 %s がありません。'):format(dep)
      end
    end
  end
  return nodes, names
end

local function targets(nodes, names)
  if type(names) ~= 'table' or #names == 0 or #names > GetNumResources() then
    return nil, '対象を選択してください。'
  end
  local seen, result = {}, {}
  for i = 1, #names do
    local name = names[i]
    if not nodes[name] or seen[name] then return nil, '対象が変わりました。一覧を更新してください。' end
    seen[name] = true
    result[#result + 1] = name
  end
  table.sort(result)
  return result
end

-- Postorder gives prerequisites first for start, consumers first for stop.
local function walk(nodes, roots, direction, visit)
  local done, visiting = {}, {}
  local function traverse(name)
    if done[name] then return end
    if visiting[name] then return '循環依存を検出しました：' .. name end
    local node = nodes[name]
    if not node then return '依存先がありません：' .. name end
    if node.state ~= 'started' and node.state ~= 'stopped' and node.state ~= 'uninitialized' then
      return '状態を確認してください：' .. name
    end
    if direction == 'dependencies' and node.problem then return name .. '：' .. node.problem end
    visiting[name] = true
    for _, other in ipairs(node[direction]) do
      local err = traverse(other)
      if err then return err end
    end
    visiting[name], done[name] = nil, true
    return visit(node)
  end
  for _, name in ipairs(roots) do
    local err = traverse(name)
    if err then return err end
  end
end

function graph.plan(operation, names, authorize)
  local loaded, reason = startup.reload()
  if not loaded then return nil, reason end
  local nodes = graph.scan()
  local roots, err = targets(nodes, names)
  if not roots then return nil, err end
  for _, name in ipairs(roots) do
    if not authorize(name) then return nil, '操作権限がありません：' .. name end
  end
  local plan = { stop = {}, start = {} }
  local function add(step, node)
    if not authorize(node.name) then return '操作権限がありません：' .. node.name end
    if node.locked then return 'ロックされているため全操作を中止しました：' .. node.name end
    table.insert(plan[step], node.name)
  end
  if operation == 'start' then
    err = walk(nodes, roots, 'dependencies', function(node)
      if node.state ~= 'started' then return add('start', node) end
    end)
  elseif operation == 'stop' or operation == 'restart' then
    local active, stopping = {}, {}
    for _, name in ipairs(roots) do
      if nodes[name].state == 'started' then active[#active + 1] = name end
    end
    err = walk(nodes, active, 'dependents', function(node)
      if node.state == 'started' then
        stopping[node.name] = true
        return add('stop', node)
      end
    end)
    if not err and operation == 'restart' then
      err = walk(nodes, plan.stop, 'dependencies', function(node)
        if node.state ~= 'started' then return '復帰に必要な依存先が停止中です：' .. node.name end
        if stopping[node.name] then return add('start', node) end
      end)
    end
  else
    return nil, '操作が無効です。'
  end
  if err then return nil, err end
  if #plan.start + #plan.stop == 0 then return nil, '変更対象がありません。一覧を更新してください。' end
  return plan
end

function graph.execute(plan, report)
  for _, step in ipairs({ 'stop', 'start' }) do
    for _, name in ipairs(plan[step]) do
      local starting = step == 'start'
      local expected = starting and 'started' or 'stopped'
      if GetResourceState(name) ~= expected then
        local fn = starting and StartResource or StopResource
        local ok, success = pcall(fn, name)
        if not ok or not success or GetResourceState(name) ~= expected then
          report(name, step, false)
          return nil, ('%s の%sに失敗しました。以降の処理を中止しました。'):format(name, starting and '起動' or '停止')
        end
      end
      report(name, step, true)
    end
  end
  return true
end

local flags = {
  lock = { locked = true }, unlock = { locked = false },
  enable = { autoStart = true, skipNext = false },
  disable = { autoStart = false, skipNext = false },
  require = { required = true, autoStart = true, skipNext = false },
  optional = { required = false }, skip = { skipNext = true }, resume = { skipNext = false }
}

-- Build one validated patch before writing startup.json. Never touch server.cfg.
function graph.settings(action, names, expectedRevision, authorize)
  local patch = flags[action]
  if not patch then return nil, '設定が無効です。' end
  local loaded, reason = startup.reload()
  if expectedRevision ~= startup.revision() then return startup.conflict() end
  if not loaded then return nil, reason end
  local nodes = graph.scan()
  local roots, err = targets(nodes, names)
  if not roots then return nil, err end
  local changes = {}
  local changesLock = action == 'lock' or action == 'unlock'
  local function change(node, values)
    if changesLock and node.fixed then return '固定リソースは変更できません：' .. node.name end
    if not changesLock and startup.isFixedStartup(node.name) then
      return '起動が固定されているため変更できません：' .. node.name
    end
    local row = startup.get(node.name) or {}
    if row.locked and not changesLock then
      return 'ロック中のため設定を変更できません：' .. node.name
    end
    for k, value in pairs(values) do
      if (row[k] == true) ~= value then changes[node.name] = values end
    end
  end
  for _, name in ipairs(roots) do
    if not authorize(name) then return nil, '起動設定の変更権限がありません：' .. name end
    err = change(nodes[name], patch)
    if err then return nil, err end
  end
  if patch.autoStart or action == 'resume' then
    err = walk(nodes, roots, 'dependencies', function(node)
      if startup.isFixedStartup(node.name) or changes[node.name] then return end
      local row = startup.get(node.name)
      if row and row.autoStart and not row.skipNext then return end
      return change(node, flags.enable)
    end)
  elseif action == 'disable' or action == 'skip' then
    err = walk(nodes, roots, 'dependents', function(node)
      local row = startup.get(node.name)
      if row and row.autoStart and not changes[node.name] and (action == 'disable' or not row.skipNext) then
        return '先に依存元の次回起動を解除してください：' .. node.name
      end
    end)
  end
  if err then return nil, err end
  for name in pairs(changes) do
    if not authorize(name) then return nil, '起動設定の変更権限がありません：' .. name end
  end
  if next(changes) then
    local saved, reason, code = startup.saveChanges(changes)
    if not saved then return nil, reason, code end
  end
  return changes
end
