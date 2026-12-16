fx_version 'cerulean'
game 'gta5'

name 'qbx_smallresources'
description 'Collection of small scripts'
repository 'https://github.com/Qbox-project/qbx_smallresources'
version '0.2.0'

shared_script '@ptech_nexory_core/compat/forward.lua'

client_scripts {
  '@ox_lib/init.lua',
  '@ptech_nexory_core/compat/client-bridge.lua'
}

dependency 'ptech_nexory_core'
