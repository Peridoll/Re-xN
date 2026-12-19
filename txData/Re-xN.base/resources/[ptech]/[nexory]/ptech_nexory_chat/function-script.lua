NexoryFunctionScript = {}

local valueTypes = { bool = 'boolean', string = 'string' }
local predicates = { isAdmin = true, isRideTheCar = true }

local function fail(line, message)
  error(('%d行目: %s'):format(line, message), 0)
end

local function tokenize(source)
  local tokens, pos, line = {}, 1, 1
  while pos <= #source do
    local char = source:sub(pos, pos)
    local value, kind
    if char == "\n" then
      line, pos = line + 1, pos + 1
    elseif char:match('%s') then
      pos = pos + 1
    elseif source:sub(pos, pos + 1) == '//' then
      pos = source:find("\n", pos + 2, true) or #source + 1
    elseif char == '"' or char == "'" then
      local quote, parts = char, {}
      pos = pos + 1
      while pos <= #source and source:sub(pos, pos) ~= quote do
        char = source:sub(pos, pos)
        if char == "\n" or char == "\r" then fail(line, '文字列を閉じてください。') end
        if char == '\\' then
          pos = pos + 1
          char = source:sub(pos, pos)
          if char ~= quote and char ~= '\\' then fail(line, 'このエスケープは使えません。') end
        end
        parts[#parts + 1] = char
        pos = pos + 1
      end
      if pos > #source then fail(line, '文字列を閉じてください。') end
      pos, value, kind = pos + 1, table.concat(parts), 'string'
    elseif char:match('[%a_]') then
      local _, last = source:find('^[%a_][%w_]*', pos)
      value, kind, pos = source:sub(pos, last), 'name', last + 1
    else
      local pair = source:sub(pos, pos + 1)
      if pair == '==' or pair == '!=' then
        value, pos = pair, pos + 2
      elseif char:match('[.={}();!]') then
        value, pos = char, pos + 1
      else
        fail(line, '使えない文字です。')
      end
      kind = 'symbol'
    end
    if kind then tokens[#tokens + 1] = { kind = kind, value = value, line = line } end
  end
  tokens[#tokens + 1] = { kind = 'end', line = line }
  return tokens
end

local function parse(source)
  local tokens, index = tokenize(source), 1
  local program = {}
  local function current() return tokens[index] end
  local function take()
    local token = current()
    index = index + 1
    return token
  end
  local function accept(value)
    if current().kind ~= 'string' and current().value == value then return take() end
  end
  local function expect(value)
    return accept(value) or fail(current().line, '「' .. value .. '」が必要です。')
  end
  local function identifier()
    if current().kind ~= 'name' then fail(current().line, '変数名が必要です。') end
    return take()
  end

  local expression
  local function operand(depth)
    local token = take()
    if depth > 20 then fail(token.line, '式の入れ子が深すぎます。') end
    if token.kind == 'string' then return { literal = token.value, line = token.line } end
    if token.kind == 'name' then
      if token.value == 'true' or token.value == 'false' then
        return { literal = token.value == 'true', line = token.line }
      end
      if accept('(') then
        if not predicates[token.value] then fail(token.line, '使えない関数です。') end
        expect(')')
        if token.value == 'isAdmin' then program.usesAdmin = true end
        return { predicate = token.value, line = token.line }
      end
      return { variable = token.value, line = token.line }
    end
    if token.value == '!' then return { negate = operand(depth + 1), line = token.line } end
    if token.value == '(' then
      local nested = expression(depth + 1)
      expect(')')
      return nested
    end
    fail(token.line, '値が必要です。')
  end

  expression = function(depth)
    local left = operand(depth)
    local operator = accept('==') or accept('!=')
    if not operator then return left end
    return { left = left, right = operand(depth), operator = operator.value, line = operator.line }
  end

  local function block(depth)
    if depth > 12 then fail(current().line, 'if の入れ子が深すぎます。') end
    local statements = {}
    while current().kind ~= 'end' and current().value ~= '}' do
      local token = take()
      if token.kind ~= 'name' then fail(token.line, '命令が必要です。') end
      local statement = { kind = token.value, line = token.line }
      if valueTypes[token.value] then
        local name = identifier()
        if name.value == 'true' or name.value == 'false' then fail(name.line, 'この名前は使えません。') end
        statement.name = name.value
        expect('=')
        statement.expression = expression(0)
      elseif token.value == 'runCommand' then
        expect('(')
        statement.expression = expression(0)
        expect(')')
      elseif token.value == 'if' then
        expect('(')
        statement.expression = expression(0)
        expect(')')
        expect('{')
        statement.yes = block(depth + 1)
        expect('}')
        if accept('else') then
          expect('{')
          statement.no = block(depth + 1)
          expect('}')
        end
      else
        fail(token.line, '知らない命令「' .. token.value .. '」です。')
      end
      accept(';')
      statements[#statements + 1] = statement
    end
    return statements
  end

  if accept('input') then
    expect('nexory_chat')
    accept(';')
    expect('nexory_chat')
    expect('.')
    expect('keybind')
    expect('=')
    local key = take()
    if key.kind ~= 'string' or not key.value:match('^[A-Za-z0-9]$') then
      fail(key.line, 'キーは英数字1文字で指定してください。')
    end
    program.key = key.value:upper()
    accept(';')
  end
  program.statements = block(0)
  if current().kind ~= 'end' then fail(current().line, '余分な「}」があります。') end
  return program
end

local function boolean(value, line)
  if type(value) ~= 'boolean' then fail(line, 'true または false が必要です。') end
  return value
end

local function evaluate(expr, scope, context)
  if expr.literal ~= nil then return expr.literal end
  if expr.predicate then return context[expr.predicate] == true end
  if expr.variable then
    local value = scope[expr.variable]
    if value == nil then fail(expr.line, '変数「' .. expr.variable .. '」が定義されていません。') end
    return value
  end
  if expr.negate then return not boolean(evaluate(expr.negate, scope, context), expr.line) end

  local left, right = evaluate(expr.left, scope, context), evaluate(expr.right, scope, context)
  if expr.operator == '==' then return left == right end
  return left ~= right
end

local function collect(statements, scope, context, commands)
  for _, statement in ipairs(statements) do
    local value = evaluate(statement.expression, scope, context)
    if statement.kind == 'if' then
      local branch = boolean(value, statement.line) and statement.yes or statement.no
      if branch then collect(branch, setmetatable({}, { __index = scope }), context, commands) end
    elseif statement.kind == 'runCommand' then
      local command = type(value) == 'string' and value:gsub('^%s*/?', ''):gsub('%s+$', '')
      if not command or command:find('[%c;]') or not command:match('^[%w_][%w_.+%-]*%f[%s%z]') then
        fail(statement.line, 'runCommand にコマンドを1つだけ文字列で指定してください。')
      end
      if #commands >= 16 then fail(statement.line, '1回に実行できるコマンドは16個までです。') end
      commands[#commands + 1] = command
    else
      if type(value) ~= valueTypes[statement.kind] then fail(statement.line, statement.kind .. ' 型の値が必要です。') end
      if rawget(scope, statement.name) ~= nil then fail(statement.line, '同じ変数名が既に使われています。') end
      scope[statement.name] = value
    end
  end
end

function NexoryFunctionScript.commands(program, context)
  local commands = {}
  local ok, reason = pcall(collect, program.statements, {}, context, commands)
  if not ok then return nil, reason end
  return commands
end

function NexoryFunctionScript.compile(source)
  if type(source) ~= 'string' or #source > 8192 then return nil, 'メモは8 KBまでです。' end
  local ok, program = pcall(parse, source)
  if not ok then return nil, program end

  for _, admin in ipairs({ false, true }) do
    for _, inVehicle in ipairs({ false, true }) do
      local _, reason = NexoryFunctionScript.commands(program, { isAdmin = admin, isRideTheCar = inVehicle })
      if reason then return nil, reason end
    end
  end
  return program
end
