return {
  { 'qbx_hud', legacy = 'qbx_hud', client = {
    'AddCustomIndicator', 'UpdateCustomIndicator', 'RemoveCustomIndicator', 'GetCustomIndicators'
  }, server = {} },
  { 'qbx_radialmenu', legacy = 'qbx_radialmenu', client = { 'AddOption', 'RemoveOption' }, server = {} },
  { 'qbx_afk', server = {} },
  { 'qbx_consumables',
    client = {
      'TrevorEffect', 'MethBagEffect', 'EcstasyEffect', 'AlienEffect', 'CrackBaggyEffect', 'CokeBaggyEffect'
    },
    server = {
      'setHunger', 'addHunger', 'setThirst', 'addThirst', 'SetHunger', 'AddHunger', 'SetThirst', 'AddThirst'
    }
  },
  { 'qbx_crouch', client = {} },
  { 'qbx_cruise', client = {} },
  { 'qbx_disableservices', client = {} },
  { 'qbx_editor', client = {} },
  { 'qbx_entitiesblacklist', server = {} },
  { 'qbx_flipvehicle', client = { 'flipVehicle', 'FlipVehicle' } },
  { 'qbx_hudcomponents', client = {
    'addDisableHudComponents', 'AddDisableHudComponents', 'removeDisableHudComponents', 'RemoveDisableHudComponents',
    'getDisableHudComponents', 'GetDisableHudComponents', 'addDisableControls', 'AddDisableControls',
    'removeDisableControls', 'RemoveDisableControls', 'getDisableControls', 'GetDisableControls',
    'setDisplayAmmo', 'SetDisplayAmmo', 'getDisplayAmmo', 'GetDisplayAmmo'
  } },
  { 'qbx_ignore', client = {} },
  { 'qbx_itempickup', client = {} },
  { 'qbx_noshuff', client = {} },
  { 'qbx_recoils', client = {} },
  { 'qbx_removeentities', client = {} },
  { 'qbx_staticemitters', client = {}, server = {} },
  { 'qbx_stun', client = {} },
  { 'qbx_tackle', client = {}, server = {} },
  { 'qbx_teleports', client = {} },
  { 'qbx_vehiclepush', client = {}, server = {} },
  { 'qbx_vehicleradio', client = {} }
}
