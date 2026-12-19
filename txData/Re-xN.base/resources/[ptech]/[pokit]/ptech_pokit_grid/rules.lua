local config = require 'pockit.grid.config'
local weapons = StorageWeaponConfig or {}
local Grid = {}

local function shape(width, height, mask)
  assert(type(width) == 'number' and width >= 1 and width % 1 == 0 and
    type(height) == 'number' and height >= 1 and height % 1 == 0, 'Invalid grid dimensions')
  local cells = {}
  if mask then assert(type(mask) == 'table' and #mask == height, 'Invalid grid mask height') end
  for y = 1, height do
    local row = mask and mask[y]
    if mask then assert(type(row) == 'string' and #row == width and not row:find('[^#.]'), 'Invalid grid mask row') end
    for x = 1, width do
      if not row or row:sub(x, x) == '#' then cells[#cells + 1] = { x = x - 1, y = y - 1 } end
    end
  end
  assert(#cells > 0, 'A grid shape must occupy at least one cell')
  return { width = width, height = height, area = #cells, cells = cells }
end

local standardShape = shape(config.defaults.width, config.defaults.height)

function Grid.normalizeSettings(input)
  if type(input) ~= 'table' or type(input.shape) ~= 'table' or #input.shape < 1 or #input.shape > 3 then return end
  local mask = input.shape
  local width = type(mask[1]) == 'string' and #mask[1] or 0
  if width < 1 or width > 3 then return end

  local occupied, count, first = {}, 0
  for y, row in ipairs(mask) do
    if type(row) ~= 'string' or #row ~= width or row:find('[^#.]') then return end
    for x = 1, width do
      if row:sub(x, x) == '#' then
        local index = (y - 1) * width + x
        occupied[index], first, count = true, first or index, count + 1
      end
    end
  end
  if not first then return end

  local reached = 0
  local function visit(x, y)
    if x < 1 or x > width or y < 1 or y > #mask then return end
    local index = (y - 1) * width + x
    if not occupied[index] then return end
    occupied[index] = nil
    reached = reached + 1
    visit(x - 1, y)
    visit(x + 1, y)
    visit(x, y - 1)
    visit(x, y + 1)
  end
  visit((first - 1) % width + 1, math.floor((first - 1) / width) + 1)
  if reached ~= count then return end

  local maxStack = input.maxStack
  if maxStack ~= 'unlimited' and (type(maxStack) ~= 'number' or maxStack < 1 or
      maxStack > 9007199254740991 or maxStack % 1 ~= 0) then return end
  return { shape = mask, maxStack = maxStack }
end

function Grid.applySettings(item, settings)
  local storage = shape(#settings.shape[1], #settings.shape, settings.shape)
  storage.unlimitedStack = settings.maxStack == 'unlimited'
  storage.maxStack = storage.unlimitedStack and config.defaults.maxStack or settings.maxStack
  item.storage = storage
end

function Grid.settings(item)
  local layout = item.storage or standardShape
  local rows = {}
  for y = 1, layout.height do rows[y] = ('.'):rep(layout.width) end
  for _, cell in ipairs(layout.cells) do
    local row = rows[cell.y + 1]
    rows[cell.y + 1] = row:sub(1, cell.x) .. '#' .. row:sub(cell.x + 2)
  end
  local limit = Grid.stackLimit(item)
  return { shape = rows, maxStack = limit == math.huge and 'unlimited' or limit }
end

function Grid.apply(item, name, isWeapon)
  local settings, defaults
  if isWeapon == nil then isWeapon = true end
  if isWeapon then
    settings = weapons.weapons and weapons.weapons[name]
    defaults = item.throwable and weapons.throwables or weapons.defaults
  else
    settings = config.items[name] or item.magazine and config.magazine
  end
  if not settings and not defaults and not isWeapon then return end
  settings, defaults = settings or {}, defaults or config.defaults
  local storage = shape(settings.width or defaults.width, settings.height or defaults.height, settings.shape or defaults.shape)
  storage.maxStack = settings.maxStack or defaults.maxStack or 1
  assert(type(storage.maxStack) == 'number' and storage.maxStack >= 1 and storage.maxStack % 1 == 0, 'Invalid grid stack limit')
  storage.unlimitedStack = settings.unlimitedStack == true
  if settings.weight then item.weight = settings.weight end
  if isWeapon then item.stack = item.throwable == true and not item.ammoname and storage.maxStack > 1 end
  item.storage = storage
end

function Grid.stackLimit(item, metadata)
  if not item.stack or metadata and (metadata.serial or metadata.container) then return 1 end
  if item.storage and item.storage.unlimitedStack then return math.huge end
  return item.storage and item.storage.maxStack or config.defaults.maxStack
end

local function pack(slots, contents, getItem, changes, forDisplay, isReserved)
  local slotWidth, slotHeight = config.defaults.width, config.defaults.height
  local perRow = math.min(slots, math.max(1, math.floor(config.columns / slotWidth)))
  local capacity = slots * slotWidth * slotHeight
  if capacity < 1 then return false end
  local columns, rows = perRow * slotWidth, math.ceil(slots / perRow) * slotHeight
  local pending, area, reserved = {}, 0, 0
  local function add(slot, entry)
    if not entry then return end
    local item = getItem(entry.name) or entry
    local dimensions = item.storage or standardShape
    area = area + dimensions.area
    if isReserved and isReserved(entry) then
      reserved = reserved + dimensions.area
    else
      pending[#pending + 1] = { slot = slot, dimensions = dimensions }
    end
  end
  for slot, entry in pairs(contents) do
    if slot > 0 and (not changes or changes[slot] == nil) then add(slot, entry) end
  end
  for slot, entry in pairs(changes or {}) do
    if slot > 0 then add(slot, entry) end
  end
  if area > capacity and not forDisplay then return false end

  table.sort(pending, function(left, right)
    local a, b = left.dimensions, right.dimensions
    if a.width * a.height ~= b.width * b.height then return a.width * a.height > b.width * b.height end
    if a.area ~= b.area then return a.area > b.area end
    if a.width ~= b.width then return a.width > b.width end
    return left.slot < right.slot
  end)
  local occupied, placements = {}, forDisplay and {}
  local function findOpen(dimensions)
    for y = 0, rows - dimensions.height do
      for x = 0, columns - dimensions.width do
        local free = true
        local start = y * columns + x + 1
        for _, cell in ipairs(dimensions.cells) do
          local index = start + cell.y * columns + cell.x
          local logicalSlot = math.floor((y + cell.y) / slotHeight) * perRow + math.floor((x + cell.x) / slotWidth) + 1
          if logicalSlot > slots or occupied[index] then free = false break end
        end
        if free then
          return x, y
        end
      end
    end
  end

  for _, entry in ipairs(pending) do
    local dimensions = entry.dimensions
    local x, y = findOpen(dimensions)
    if x then
      local start = y * columns + x + 1
      for _, cell in ipairs(dimensions.cells) do occupied[start + cell.y * columns + cell.x] = true end
    elseif not placements then
      return false
    end
    if placements then
      placements[#placements + 1] = {
        slot = entry.slot, x = (x or 0) + 1, y = (y or 0) + 1,
        width = dimensions.width, height = dimensions.height, unplaced = x == nil,
        mask = dimensions.area ~= dimensions.width * dimensions.height and dimensions.cells or nil,
      }
    end
  end
  if not placements then return true end

  local emptySlots, vacant = {}, {}
  for slot = 1, slots do
    if not contents[slot] then emptySlots[#emptySlots + 1] = slot end
  end
  for y = 0, rows - 1 do
    for x = 0, columns - 1 do
      local logicalSlot = math.floor(y / slotHeight) * perRow + math.floor(x / slotWidth) + 1
      if logicalSlot <= slots and not occupied[y * columns + x + 1] then
        vacant[#vacant + 1] = { x = x + 1, y = y + 1 }
      end
    end
  end
  local available = math.max(0, #vacant - reserved)
  for index, cell in ipairs(vacant) do
    local locked = index > available
    local emptyIndex = not locked and math.floor((index - 1) * #emptySlots / available) + 1
    placements[#placements + 1] = {
      slot = emptyIndex and emptySlots[emptyIndex] or nil, x = cell.x, y = cell.y,
      width = 1, height = 1, empty = true, reserved = locked,
    }
  end
  return { columns = columns, rows = rows, slots = slots, placements = placements, reserved = reserved }
end

function Grid.validatePositions(slots, contents, getItem, positions, isReserved)
  if type(positions) ~= 'table' or #positions > slots then return false end
  local slotWidth, slotHeight = config.defaults.width, config.defaults.height
  local perRow = math.min(slots, math.max(1, math.floor(config.columns / slotWidth)))
  if perRow < 1 then return false end
  local columns, rows = perRow * slotWidth, math.ceil(slots / perRow) * slotHeight
  local seen, occupied, area = {}, {}, 0

  for _, position in ipairs(positions) do
    if type(position) ~= 'table' then return false end
    local slot, x, y = position.slot, position.x, position.y
    if type(slot) ~= 'number' or slot < 1 or slot > slots or slot % 1 ~= 0 or seen[slot] or
        type(x) ~= 'number' or x < 1 or x % 1 ~= 0 or type(y) ~= 'number' or y < 1 or y % 1 ~= 0 then return false end
    local entry = contents[slot]
    local item = entry and entry.name == position.name and getItem(entry.name)
    if not item or isReserved and isReserved(entry) then return false end
    local dimensions = item.storage or standardShape
    area = area + dimensions.area
    if x + dimensions.width - 1 > columns or y + dimensions.height - 1 > rows then return false end
    for _, cell in ipairs(dimensions.cells) do
      local cx, cy = x + cell.x - 1, y + cell.y - 1
      local logicalSlot = math.floor(cy / slotHeight) * perRow + math.floor(cx / slotWidth) + 1
      local key = cy * columns + cx
      if logicalSlot > slots or occupied[key] then return false end
      occupied[key] = true
    end
    seen[slot] = true
  end

  for slot, entry in pairs(contents) do
    if slot > 0 and not seen[slot] then
      if not isReserved or not isReserved(entry) then return false end
      local item = getItem(entry.name) or entry
      area = area + (item.storage or standardShape).area
    end
  end
  return area <= slots * slotWidth * slotHeight
end

function Grid.canFit(slots, contents, getItem, changes, isReserved)
  return pack(slots, contents, getItem, changes, false, isReserved)
end

function Grid.layout(slots, contents, getItem, isReserved)
  return pack(slots, contents, getItem, nil, true, isReserved)
end

return Grid
