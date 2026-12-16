fx_version 'cerulean'
game 'gta5'

version '0.1.0'
description 'Robelle roadside clothing change animation'

dependency '/onesync'

shared_script 'config.lua'
client_scripts { 'cloth.lua', 'client.lua' }
server_script 'server.lua'
