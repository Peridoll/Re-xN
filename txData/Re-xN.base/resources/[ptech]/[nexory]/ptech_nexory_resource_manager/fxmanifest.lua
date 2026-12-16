fx_version 'cerulean'
game 'gta5'

description 'Nexory ResourceManager'
version '0.3.0'

shared_script 'commands.lua'

server_scripts {
  'server/startup.lua',
  'server/config.lua',
  'server/graph.lua',
  'server/descriptions.lua',
  'server/commands.lua',
  'server/main.lua'
}
client_scripts { 'client.lua', 'ptech_theme.lua' }

ui_page 'web/index.html'
files {
  'web/index.html',
  'web/style.css',
  'web/ptech-ui.css',
  'web/ptech-theme.js',
  'web/app.js',
  'web/assets/*.webp'
}
