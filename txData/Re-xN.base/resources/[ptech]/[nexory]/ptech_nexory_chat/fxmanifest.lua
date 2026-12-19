fx_version 'cerulean'
game 'gta5'

description 'Nexory Chat - command-only chat and tab completion'
version '0.2.0'
dependencies { 'ptech_nexory_core', 'chat' }
nui_callback_strict_mode 'true'

ui_page 'web/index.html'
files {
  'web/index.html', 'web/chat-completion.css', 'web/chat-completion.js',
  'web/function-notes.css', 'web/function-notes.js'
}

client_scripts { 'function-script.lua', 'function-notes.lua', 'client.lua' }
server_script 'server.lua'
