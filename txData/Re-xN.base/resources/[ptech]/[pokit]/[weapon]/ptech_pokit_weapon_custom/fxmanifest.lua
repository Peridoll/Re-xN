fx_version 'cerulean'
game 'gta5'

name 'ptech_pokit_weapon_custom'
description 'Pokit Weapon Custom - carbine flashlight prototype'
version '0.1.0-alpha.1'

dependencies { 'ox_lib', 'ptech_pokit_core', 'ptech_pokit_weapon_status' }

shared_scripts {
  '@ox_lib/init.lua',
  'config.lua',
}

client_script 'client.lua'
server_script 'server.lua'

ui_page 'web/index.html'

files {
  'web/index.html',
}
