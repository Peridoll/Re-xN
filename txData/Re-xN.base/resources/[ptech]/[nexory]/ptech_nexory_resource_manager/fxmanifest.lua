fx_version 'cerulean'
game 'gta5'

description 'Nexory ResourceManager'
version '0.3.0'

-- Nexory Permissions is server-only. server.cfg starts it before this resource,
-- and server/main.lua checks its availability before authorizing any request.

shared_script 'commands.lua'

server_scripts {
  'server/map-locations.js',
  'server/startup.lua',
  'server/config.lua',
  'server/graph.lua',
  'server/descriptions.lua',
  'server/maps.lua',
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
