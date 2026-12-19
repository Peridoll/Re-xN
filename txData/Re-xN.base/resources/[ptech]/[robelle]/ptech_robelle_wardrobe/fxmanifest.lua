fx_version 'cerulean'
game 'gta5'
version '0.2.0'
description 'Robelle fashion app for FiveM and the web'

node_version '22'
dependencies { 'ox_lib', 'oxmysql', 'ptech_pokit_core', 'ptech_robelle_catalog' }
shared_script '@ox_lib/init.lua'
ui_page 'web/index.html'
files {
  'web/index.html',
  'web/style.css',
  'web/app.js',
}
client_script 'client.lua'
server_scripts {
  '@oxmysql/lib/MySQL.lua',
  '@ptech_robelle_catalog/schema.lua',
  '@ptech_robelle_catalog/item/shared.lua',
  'server.lua',
  'web-api.js',
}
