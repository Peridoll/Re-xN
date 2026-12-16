local config = RobelleFitting
local tau = 2.0 * math.pi
local panels = 16
local heights = { 0.0, 0.055, 0.58, 1.0 }
local tints = { 1.36, 0.82, 1.0 }

local function smooth(value)
  value = math.max(0.0, math.min(1.0, value))
  return value * value * (3.0 - 2.0 * value)
end

local function drawTriangle(a, b, c, red, green, blue)
  DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, red, green, blue, 255)
  DrawPoly(a.x, a.y, a.z, c.x, c.y, c.z, b.x, b.y, b.z, red, green, blue, 255)
end

function RobelleDrawFittingCloth(ped, origin, elapsed, heading)
  local closing = smooth(elapsed / config.closeMs)
  local opening = smooth((elapsed - config.revealMs) / (config.durationMs - config.revealMs))
  local span = closing * (1.0 - opening)
  if span < 0.01 then return end

  local top = GetPedBoneCoords(ped, 0x796E, 0.0, 0.0, 0.0).z + 0.38
  local center = heading - 1.42 + 2.84 * smooth(elapsed / config.durationMs)
  local height = 0.45 + 1.78 * span
  local motion = 1.0 - span
  local previous = {}

  for panel = 0, panels do
    local fraction = panel / panels
    local angle = center + (fraction - 0.5) * tau * span
    local fold = math.sin(angle * 7.0 - elapsed * 0.012)
    local wave = math.sin(angle * 2.0 + elapsed * 0.009)
    local current = {}

    for band, vertical in ipairs(heights) do
      -- The top moves first. The hem follows with a wider arc and a slight curl.
      local bearing = angle - (0.18 + 0.46 * motion) * (1.0 - vertical)
      local radius = 0.54 + (0.08 + 0.09 * motion) * (1.0 - vertical) + 0.032 * fold
      local hem = (0.04 + 0.11 * motion) * wave * (1.0 - vertical)
      local z = top - 0.27 * motion - height * (1.0 - vertical) + hem
      current[band] = vector3(origin.x + math.cos(bearing) * radius, origin.y + math.sin(bearing) * radius, z)
    end

    if panel > 0 then
      for band, tint in ipairs(tints) do
        local shade = tint * (0.92 + 0.13 * fold + 0.07 * math.sin(angle))
        local red = math.min(255, math.floor(config.cloth.red * shade))
        local green = math.min(255, math.floor(config.cloth.green * shade))
        local blue = math.min(255, math.floor(config.cloth.blue * shade))
        drawTriangle(previous[band], current[band], current[band + 1], red, green, blue)
        drawTriangle(previous[band], current[band + 1], previous[band + 1], red, green, blue)
      end
    end
    previous = current
  end
end
