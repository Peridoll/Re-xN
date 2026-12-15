fx_version 'cerulean'
game 'gta5'
version '0.1.2'
description 'Pokit wardrobe shared by FiveM and the wardrobe website'

node_version '22'
dependencies { 'ox_lib', 'oxmysql', 'ptech_pokit_core', 'ptech_pokit_clothing_catalog' }
shared_script '@ox_lib/init.lua'
client_script 'client.lua'
server_scripts {
  '@oxmysql/lib/MySQL.lua',
  '@ptech_pokit_clothing_catalog/schema.lua',
  '@ptech_pokit_clothing_catalog/item/shared.lua',
  'server.lua',
  'web-api.js',
}
