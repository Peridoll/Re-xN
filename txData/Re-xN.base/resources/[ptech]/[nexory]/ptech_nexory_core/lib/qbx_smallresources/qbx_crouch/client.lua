AddStateBagChangeHandler('crouch', ('player:%s'):format(cache.serverId), function(_, _, value, _, replicated)
  if replicated then return end
  lib.requestAnimSet('move_Ped_crouched')
  if not value then
    ResetPedMovementClipset(cache.ped, 1.0)
    ResetPedWeaponMovementClipset(cache.ped)
    ResetPedStrafeClipset(cache.ped)
    SetPedStealthMovement(cache.ped, false, 'DEFAULT_ACTION')
  else
    SetPedMovementClipset(cache.ped, 'move_Ped_crouched', 1.0)
    SetPedStrafeClipset(cache.ped, 'move_Ped_crouched_strafing')
  end
  RemoveAnimSet('move_Ped_crouched')
end)

local pressedOutsideInventory = false

lib.addKeybind({
  name = 'crouch',
  description = 'Crouch',
  defaultKey = 'K',
  onPressed = function()
    pressedOutsideInventory = not LocalPlayer.state.invOpen
  end,
  onReleased = function()
    local canCrouch = pressedOutsideInventory
    pressedOutsideInventory = false
    if not canCrouch or cache.vehicle or LocalPlayer.state.invOpen then return end
    LocalPlayer.state:set("crouch", not LocalPlayer.state.crouch, false)
  end
})
  
