fx_version 'cerulean'
game 'gta5'

description 'HUD for Qbox'
repository 'https://github.com/Qbox-project/qbx_hud'
version '0.1.0'

shared_script '@ptech_nexory_core/compat/forward.lua'

client_scripts {
  '@ox_lib/init.lua',
  '@ptech_nexory_core/compat/client-bridge.lua'
}

ui_page 'html/index.html'
files { 'html/*' }

dependency 'ptech_nexory_core'
