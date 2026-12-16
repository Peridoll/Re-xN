local Overlay = {}
local sequence = 0

local function show(from, target, capacity, duration, confirmed)
  if target <= from or capacity < target then return end
  sequence = sequence + 1
  SendNUIMessage({
    action = 'aimrkMagazine:reloadStart',
    data = {
      id = sequence,
      from = from,
      target = target,
      capacity = capacity,
      duration = duration,
      confirmed = confirmed,
    },
  })
  return sequence
end

function Overlay.begin(reload, from, target, duration)
  reload.overlayId = show(from, target, reload.capacity, duration, false)
end

function Overlay.finish(reload, rounds)
  if not reload or not reload.overlayId then return end
  SendNUIMessage({
    action = 'aimrkMagazine:reloadEnd',
    data = { id = reload.overlayId, rounds = rounds },
  })
  reload.overlayId = nil
end

function Overlay.replay(from, target, capacity)
  show(from, target, capacity, math.max(600, (target - from) * 250), true)
end

return Overlay
