fx_version 'cerulean'
game 'gta5'

description 'P-Tech Chat - standard chat, command completion and inventory picker'
version '0.2.0'
nui_callback_strict_mode 'true'
provide 'chat'

shared_script 'lib/chat/exports.lua'
client_scripts { 'client.lua', 'lib/chat/cl_chat.lua' }
server_scripts { 'lib/chat/sv_chat.lua', 'server.lua' }

ui_page 'web/index.html'
files {
  'web/index.html',
  'web/app.js',
  'web/style.css',
  'web/chat-frame.js',
  'web/chat-completion.js',
  'web/chat-completion.css',
  'lib/chat/dist/*',
  'lib/chat/html/vendor/*.css',
  'lib/chat/html/vendor/fonts/*.woff2'
}
