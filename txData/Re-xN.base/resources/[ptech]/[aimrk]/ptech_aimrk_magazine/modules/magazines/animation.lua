local dictionaries = {
  [`GROUP_PISTOL`] = 'weapons@pistol@pistol_str',
  [`GROUP_SMG`] = 'weapons@rifle@lo@smg_str',
  [`GROUP_RIFLE`] = 'weapons@rifle@lo@carbine_str',
  [`GROUP_SHOTGUN`] = 'weapons@rifle@lo@shotgun_assault_str',
  [`GROUP_SNIPER`] = 'weapons@rifle@hi@sniper_rifle_str',
}

local function playReload(weapon, empty, canContinue, onStart)
  if cache.vehicle or GetFollowPedCamViewMode() == 4 then return end

  local dict = weapon.name == 'WEAPON_APPISTOL' and 'weapons@pistol@ap_pistol_str' or dictionaries[weapon.group]
  if not dict or not pcall(lib.requestAnimDict, dict, 750) then return end

  local clip = empty and weapon.group == `GROUP_PISTOL` and 'reload_aim_empty' or 'reload_aim'
  local seconds = GetAnimDuration(dict, clip)
  if seconds <= 0 and clip ~= 'reload_aim' then
    clip = 'reload_aim'
    seconds = GetAnimDuration(dict, clip)
  end
  if seconds <= 0 then
    RemoveAnimDict(dict)
    return
  end
  if not canContinue() or lib.progressActive() or cache.vehicle then
    RemoveAnimDict(dict)
    return false
  end

  local running = true
  CreateThread(function()
    while running do
      if (not canContinue() or cache.vehicle) and lib.progressActive() then
        lib.cancelProgress()
        break
      end
      Wait(0)
    end
  end)

  local duration = math.ceil(seconds * 1000)
  onStart(duration)
  local ok, finished = pcall(lib.progressBar, {
    duration = duration,
    label = '弾を込めています',
    canCancel = true,
    disable = { combat = true, sprint = true },
    anim = { dict = dict, clip = clip, flag = 48 },
  })
  running = false
  if not ok or finished == nil then RemoveAnimDict(dict) end
  return ok and finished == true and canContinue() and not cache.vehicle
end

return playReload
