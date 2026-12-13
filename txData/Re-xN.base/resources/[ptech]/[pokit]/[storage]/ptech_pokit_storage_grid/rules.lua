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

function Grid.apply(item, name, isWeapon)
  local settings, defaults
  if isWeapon == nil then isWeapon = true end
  if isWeapon then
    settings = weapons.weapons and weapons.weapons[name]
    defaults = item.throwable and weapons.throwables or weapons.defaults
  else
    settings = config.items[name]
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

local function pack(slots, contents, getItem, changes, forDisplay)
  local slotWidth, slotHeight = config.defaults.width, config.defaults.height
  local perRow = math.min(slots, math.max(1, math.floor(config.columns / slotWidth)))
  local capacity = slots * slotWidth * slotHeight
  if capacity < 1 then return false end
  local columns, rows = perRow * slotWidth, math.ceil(slots / perRow) * slotHeight
  local pending, area = {}, 0
  local function add(slot, entry)
    if not entry then return end
    local item = getItem(entry.name) or entry
    local dimensions = item.storage or standardShape
    pending[#pending + 1] = { slot = slot, dimensions = dimensions }
    area = area + dimensions.area
  end
  for slot, entry in pairs(contents) do
    if slot > 0 and (not changes or changes[slot] == nil) then add(slot, entry) end
  end
  for slot, entry in pairs(changes or {}) do
    if slot > 0 then add(slot, entry) end
  end
  if area > capacity then return false end

  table.sort(pending, function(left, right)
    local a, b = left.dimensions, right.dimensions
    if a.width * a.height ~= b.width * b.height then return a.width * a.height > b.width * b.height end
    if a.area ~= b.area then return a.area > b.area end
    if a.width ~= b.width then return a.width > b.width end
    return left.slot < right.slot
  end)
  local occupied, placements = {}, forDisplay and {}
  for _, entry in ipairs(pending) do
    local dimensions = entry.dimensions
    local placed = false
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
          for _, cell in ipairs(dimensions.cells) do occupied[start + cell.y * columns + cell.x] = true end
          if placements then
            placements[#placements + 1] = {
              slot = entry.slot, x = x + 1, y = y + 1, width = dimensions.width, height = dimensions.height,
              mask = dimensions.area ~= dimensions.width * dimensions.height and dimensions.cells or nil,
            }
          end
          placed = true
          break
        end
      end
      if placed then break end
    end
    if not placed then return false end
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
  for index, cell in ipairs(vacant) do
    local emptyIndex = math.floor((index - 1) * #emptySlots / #vacant) + 1
    placements[#placements + 1] = {
      slot = emptySlots[emptyIndex], x = cell.x, y = cell.y, width = 1, height = 1, empty = true,
    }
  end
  return { columns = columns, rows = rows, placements = placements }
end

function Grid.canFit(slots, contents, getItem, changes)
  return pack(slots, contents, getItem, changes, false)
end

function Grid.layout(slots, contents, getItem)
  return pack(slots, contents, getItem, nil, true)
end

return Grid
