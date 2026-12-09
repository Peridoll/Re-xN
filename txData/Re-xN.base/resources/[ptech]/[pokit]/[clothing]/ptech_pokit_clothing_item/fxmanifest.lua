fx_version 'cerulean'
game 'gta5'
version '0.1.0'
description 'Pokit wearable items and outfit bundles'

dependencies { 'ox_lib', 'ptech_pokit_core' }

shared_scripts { '@ox_lib/init.lua', 'shared.lua' }
ox_lib 'table'
server_script 'server.lua'
client_script 'client.lua'

pockit_items 'items.lua'
