fx_version 'cerulean'
game 'gta5'

description 'Omnite ResourceManager'
version '0.1.0'

server_scripts {
  'server/startup.lua',
  'server/config.lua',
  'server/main.lua'
}
client_script 'client.lua'

ui_page 'web/index.html'
files {
  'web/index.html',
  'web/style.css',
  'web/app.js'
}
