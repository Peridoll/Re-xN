fx_version 'cerulean'
game 'gta5'
description 'Pokit weapon performance profiles and tuning'

dependencies { 'ox_lib', 'ptech_pokit_core' }
shared_scripts { '@ox_lib/init.lua', 'config.lua', 'profiles.lua' }
server_script 'server.lua'
client_script 'client.lua'
