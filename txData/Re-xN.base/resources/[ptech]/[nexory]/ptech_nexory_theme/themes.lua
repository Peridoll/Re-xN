local colorKeys = { 'background', 'surface', 'text', 'muted', 'border', 'accent' }

PtechThemes = {}
local themes = PtechThemes

themes.presets = {
  { id = 'ocean', name = 'オーシャン', values = {
    background = '#13212c', surface = '#223745', text = '#f0f7fb', muted = '#aac0cc',
    border = '#446174', accent = '#76d8ef', opacity = 94, radius = 10,
  } },
  { id = 'ember', name = 'アンバー', values = {
    background = '#221c18', surface = '#392d25', text = '#f9eee2', muted = '#c9af9a',
    border = '#6a5140', accent = '#f3b979', opacity = 96, radius = 6,
  } },
  { id = 'linen', name = 'リネン', values = {
    background = '#f2ede3', surface = '#e0d9cb', text = '#262622', muted = '#56544b',
    border = '#a39b8d', accent = '#075e6f', opacity = 97, radius = 14,
  } },
}

local function integer(value, minimum, maximum)
  if type(value) ~= 'number' or value < minimum or value > maximum then return end
  return math.tointeger(value)
end

function themes.validateValues(input)
  if type(input) ~= 'table' then return end
  local values = {}
  for _, key in ipairs(colorKeys) do
    local color = input[key]
    if type(color) ~= 'string' or not color:match('^#%x%x%x%x%x%x$') then return end
    values[key] = color:lower()
  end
  values.opacity = integer(input.opacity, 55, 100)
  values.radius = integer(input.radius, 0, 24)
  if values.opacity and values.radius then return values end
end

function themes.validateName(input)
  if type(input) ~= 'string' or #input > 128 or input:find('%c') then return end
  local name = input:match('^%s*(.-)%s*$')
  local length = utf8.len(name)
  if length and length > 0 and length <= 32 then return name end
end

function themes.getValues(state)
  local custom = state.profiles[state.active]
  if custom then return custom.values end
  for _, preset in ipairs(themes.presets) do
    if preset.id == state.active then return preset.values end
  end
end

function themes.getVariables(state)
  local values = themes.getValues(state)
  if not values then return false end
  local variables = {}
  for _, key in ipairs(colorKeys) do
    variables['--ptech-theme-' .. key] = values[key]
  end
  local color = values.background
  variables['--ptech-theme-panel'] = ('rgba(%d, %d, %d, %.2f)'):format(
    tonumber(color:sub(2, 3), 16), tonumber(color:sub(4, 5), 16),
    tonumber(color:sub(6, 7), 16), values.opacity / 100
  )
  variables['--ptech-theme-radius'] = values.radius .. 'px'
  return variables
end

function themes.restore(saved)
  local state = { active = 'default', profiles = {} }
  if type(saved) ~= 'table' then return state end
  if type(saved.profiles) == 'table' then
    for index = 1, 16 do
      local id = 'custom-' .. index
      local profile = saved.profiles[id]
      if type(profile) == 'table' then
        local name = themes.validateName(profile.name)
        local values = themes.validateValues(profile.values)
        if name and values then state.profiles[id] = { name = name, values = values } end
      end
    end
  end
  if type(saved.active) == 'string' then
    state.active = saved.active
    if not themes.getValues(state) then state.active = 'default' end
  end
  return state
end

function themes.apply(state, request)
  local id = request.id
  if request.action == 'select' and type(id) == 'string' then
    local nextState = { active = id, profiles = state.profiles }
    if id == 'default' or themes.getValues(nextState) then return nextState end
  elseif request.action == 'save' then
    local name = themes.validateName(request.name)
    local values = themes.validateValues(request.values)
    if not name then return nil, 'テーマ名を1〜32文字で入力してください。' end
    if not values then return nil, 'テーマの設定値を確認してください。' end
    if id == nil then
      for index = 1, 16 do
        local candidate = 'custom-' .. index
        if not state.profiles[candidate] then
          id = candidate
          break
        end
      end
      if not id then return nil, '保存できるテーマは16件までです。' end
    elseif type(id) ~= 'string' or not state.profiles[id] then
      return nil, '保存先のテーマが見つかりません。'
    end
    local profiles = {}
    for key, profile in pairs(state.profiles) do profiles[key] = profile end
    profiles[id] = { name = name, values = values }
    return { active = id, profiles = profiles }
  elseif request.action == 'delete' and type(id) == 'string' and state.profiles[id] then
    local profiles = {}
    for key, profile in pairs(state.profiles) do
      if key ~= id then profiles[key] = profile end
    end
    return { active = state.active == id and 'default' or state.active, profiles = profiles }
  end
  return nil, 'テーマが見つかりません。'
end
