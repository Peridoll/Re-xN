fx_version 'cerulean'
game 'gta5'
version '0.1.2'
description 'Robelle clothing catalog, collection scanner and wearable items'

dependencies { 'ox_lib', 'oxmysql', 'ptech_pokit_core', 'ptech_robelle_core' }
shared_scripts { '@ox_lib/init.lua', 'shared.lua', 'item/shared.lua' }
ox_lib 'table'
client_scripts { 'client.lua', 'browse.lua', 'item/client.lua' }
server_scripts { '@oxmysql/lib/MySQL.lua', 'schema.lua', 'server.lua', 'item/server.lua' }

pockit_items 'item/items.lua'
pockit_catalog 'item/catalog.lua'
