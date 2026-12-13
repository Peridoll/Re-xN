local resource = GetCurrentResourceName()
local allowed = { [0] = true, [25] = true, [50] = true, [75] = true, [100] = true }
local activeScene

local function stopScene()
  if not activeScene then return end
  StopAudioScene(activeScene)
  activeScene = nil
end

RegisterCommand('soundmixer_rain', function(_, args)
  local level = tonumber(args[1])
  if not allowed[level] then
    print('Usage: soundmixer_rain <0|25|50|75|100>')
    return
  end

  stopScene()
  if level == 100 then
    print('[SoundMixer] Rain probe released.')
    return
  end

  local scene = ('ptech_soundmixer_rain_%d'):format(level)
  if not StartAudioScene(scene) then
    print(('[SoundMixer] Audio scene unavailable: %s'):format(scene))
    return
  end
  activeScene = scene
  print(('[SoundMixer] Rain probe: %d%%. Check the rain against other sounds.'):format(level))
end, false)

AddEventHandler('onClientResourceStop', function(name)
  if name == resource then stopScene() end
end)
