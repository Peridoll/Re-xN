fx_version 'cerulean'
game 'gta5'

description 'P-Tech ResourceManager'
version '0.2.0'

server_scripts {
  'server/startup.lua',
  'server/config.lua',
  'server/graph.lua',
  'server/descriptions.lua',
  'server/main.lua'
}
client_script 'client.lua'

ui_page 'web/index.html'
files {
  'web/index.html',
  'web/style.css',
  'web/graph.js',
  'web/app.js'
}
