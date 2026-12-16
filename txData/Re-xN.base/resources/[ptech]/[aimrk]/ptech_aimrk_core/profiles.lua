local config = AimrkConfig

Aimrk = {
  prefix = 'ptech_aimrk_core:',
  adminCommand = 'weaponstatusadmin',
  profiles = {},
}

for _, group in ipairs(config.groups) do
  for name, values in pairs(group.weapons) do
    assert(not Aimrk.profiles[name], ('Duplicate weapon profile %s'):format(name))
    Aimrk.profiles[name] = { group = group, defaults = values }
  end
end

function Aimrk.normalize(field, value)
  if type(value) ~= 'number' or value ~= value or value < field.min or value > field.max then return end

  local scale = 10 ^ field.decimals
  return math.floor(value * scale + 0.5) / scale
end

function Aimrk.resolve(profile, override)
  local values = {}
  for key, value in pairs(profile.defaults) do
    values[key] = override and override[key] or value
  end
  return values
end

function Aimrk.isLive(profile, key)
  return profile.group.tuneLive == true and (key == 'damage' or key == 'recoil')
end

function Aimrk.usage(shotsFired)
  local shots = math.max(0, math.tointeger(shotsFired) or 0)
  return math.min(100, math.floor(shots * 100.0 / config.shotsForFullUsage)), shots
end

function Aimrk.getWeaponProfile(name, overrides)
  local profile = Aimrk.profiles[name]
  if not profile then return end

  return {
    group = profile.group.label,
    stats = Aimrk.resolve(profile, overrides[name]),
  }
end
