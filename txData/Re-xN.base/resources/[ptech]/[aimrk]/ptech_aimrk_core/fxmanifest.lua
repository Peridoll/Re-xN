fx_version 'cerulean'
game 'gta5'
version '0.1.0'
description 'Aimrk weapon catalogue, performance tuning and usage statistics'

dependencies { 'ox_lib', 'ptech_pokit_core' }
shared_scripts { '@ox_lib/init.lua', 'config.lua', 'profiles.lua' }
server_script 'server.lua'
client_script 'client.lua'
