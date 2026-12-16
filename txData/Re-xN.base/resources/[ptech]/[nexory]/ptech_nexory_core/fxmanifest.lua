fx_version 'cerulean'
game 'gta5'

description 'Nexory Core - system resource integrations'
version '0.1.0'
nui_callback_strict_mode 'true'
provide 'baseevents'

dependencies { 'ox_lib', 'qbx_core' }

shared_scripts {
  '@ox_lib/init.lua',
  '@qbx_core/modules/lib.lua',
  'lib/chat/exports.lua'
}
client_scripts {
  '@qbx_core/modules/playerdata.lua',
  'lib/chat/cl_chat.lua',
  'lib/baseevents/deathevents.lua',
  'lib/baseevents/vehiclechecker.lua',
  'compat/runtime.lua'
}
server_scripts {
  'lib/chat/ownership.lua',
  'lib/chat/sv_chat.lua',
  'lib/baseevents/server.lua',
  'smallresources/ownership.lua',
  'compat/runtime.lua'
}

ui_page 'lib/chat/dist/ui.html'
files {
  'web/chat-completion.js',
  'web/chat-completion.css',
  'lib/chat/dist/*',
  'lib/chat/html/vendor/*.css',
  'lib/chat/html/vendor/fonts/*.woff2',
  'compat/forward.lua',
  'compat/client-bridge.lua',
  'smallresources/features.lua',
  'lib/qbx_smallresources/locales/*.json',
  'lib/qbx_smallresources/**/client.lua',
  'lib/qbx_smallresources/**/config.json',
  'lib/qbx_smallresources/**/config.lua',
  'lib/qbx_hud/client/*.lua',
  'lib/qbx_hud/config/client.lua',
  'lib/qbx_hud/config/shared.lua',
  'lib/qbx_hud/locales/*.json',
  'lib/qbx_radialmenu/client/*.lua',
  'lib/qbx_radialmenu/config/client.lua',
  'lib/qbx_radialmenu/locales/*.json'
}
